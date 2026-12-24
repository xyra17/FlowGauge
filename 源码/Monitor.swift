import Cocoa
import Network
import SwiftUI
@_silgen_name("terminalpair") func terminalpair(_ master:UnsafeMutablePointer<Int32>, _ slave:UnsafeMutablePointer<Int32>)->Int32

final class Monitor:ObservableObject {
    @Published var ledger=Ledger()
    @Published var live:Scope?=nil
    @Published var speed=Bytes()
    @Published var problem=""
    @Published var currentDate=Date()
    @Published var samples=[Double]()
    var statusChanged:()->Void={}
    var alert:([String])->Void={_ in}
    // Keep the ledger next to the app, outside its signed bundle.
    static func ledgerURL(beside app:URL)->URL {
        app.deletingLastPathComponent().appendingPathComponent("数据",isDirectory:true).appendingPathComponent("session.json")
    }
    var file=Monitor.ledgerURL(beside:Bundle.main.bundleURL)
    var previous:Link?
    var reconciliation=AttributionWindow()
    var expensive=false, paused=false, failedLoad=false
    var parser=Parser(), cache=[String:IDInfo]()
    var buffer=Data()
    var proc:Process?
    var timer:Timer?
    var flush:DispatchWorkItem?
    var lastTick=Date(),lastSave=Date()
    let pathMonitor=NWPathMonitor(requiredInterfaceType:.wifi)
    func start(){
        do {
            ledger=try JSONDecoder().decode(Ledger.self,from:Data(contentsOf:file))
            // Migrate older preferences so quota alerts stay limited to mobile hotspot data.
            var migrated=false
            if ledger.prefs.scope != .hot { ledger.prefs.scope = .hot; migrated=true }
            func renameComet(in map:inout [String:Bucket]) {
                for key in map.keys {
                    guard var bucket=map[key],let old=bucket.apps.removeValue(forKey:"CometUpdater") else {continue}
                    bucket.apps["Comet 后台更新器",default:Bytes()] += old
                    map[key]=bucket
                    migrated=true
                }
            }
            renameComet(in:&ledger.hot);renameComet(in:&ledger.other)
            if let oldPath=ledger.paths.removeValue(forKey:"CometUpdater") { ledger.paths["Comet 后台更新器"]=oldPath;migrated=true }
            if migrated { save() }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // First run in a fresh directory.
        } catch {
            failedLoad=true;problem="无法读取数据文件，请检查文件夹权限。已保留原文件，当前统计仅暂存。"
        }
        pathMonitor.pathUpdateHandler={ [weak self] p in
            DispatchQueue.main.async {self?.expensive=p.isExpensive && p.status == .satisfied}
        }
        pathMonitor.start(queue:DispatchQueue(label:"FlowGauge.wifi"))
        lastTick=Date()
        tick([:])
        startReader()
        timer=Timer.scheduledTimer(withTimeInterval:3,repeats:true){ [weak self] _ in
            guard let self else{return}
            if self.proc?.isRunning != true && !self.paused { self.startReader() }
            if Date().timeIntervalSince(self.lastTick)>5 {self.tick([:])}
        }
    }
    func startReader() {
        guard !paused, proc?.isRunning != true else{return}
        parser=Parser();parser.adapter=previous?.name ?? "en0";buffer.removeAll()
        var master:Int32=0,slave:Int32=0
        guard terminalpair(&master,&slave)==0 else {problem="应用统计暂不可用，网卡总量仍在记录";return}
        let reader=FileHandle(fileDescriptor:master,closeOnDealloc:true)
        let out=FileHandle(fileDescriptor:slave,closeOnDealloc:true)
        let p=Process()
        p.executableURL=URL(fileURLWithPath:"/usr/bin/nettop")
        p.arguments=["-n","-x","-d","-L","0","-s","2","-J","interface,bytes_in,bytes_out"]
        p.standardOutput=out;p.standardError=FileHandle.nullDevice;p.standardInput=out // A closed stdin makes nettop spin while polling for keys.
        do {try p.run()} catch {problem="无法启动应用统计，网卡总量仍在记录";return}
        try? out.close()
        proc=p
        DispatchQueue.global(qos:.utility).async { [weak self] in
            var buf=[UInt8](repeating:0,count:32768)
            while true {
                let count=Darwin.read(reader.fileDescriptor,&buf,32768)
                if count<0 && errno==EINTR {continue}
                guard count>0 else {break}
                let chunk=Data(buf.prefix(count))
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.proc===p else{return}
                    self.read(chunk)
                }
            }
            try? reader.close()
        }
    }
    func read(_ d:Data) {
        buffer.append(d)
        while let k=buffer.firstIndex(of:10) {
            let line=String(decoding:buffer[..<k],as:UTF8.self).trimmingCharacters(in:.newlines)
            buffer.removeSubrange(...k)
            _=parser.line(line)
        }
        flush?.cancel()
        let item=DispatchWorkItem { [weak self] in
            guard let self, self.parser.header else{return}
            if !self.parser.first {
                self.tick(self.parser.entries)
                self.parser.entries.removeAll(keepingCapacity:true)
            }
        }
        flush=item;DispatchQueue.main.asyncAfter(deadline:.now()+0.16,execute:item)
    }
    func tick(_ entries:[String:Bytes]) {
        let now=Date(),duration=now.timeIntervalSince(lastTick)
        lastTick=now;currentDate=now
        let current=link(ledger.prefs.trackMode,expensive)
        defer {previous=current;parser.adapter=current?.name ?? "en0";statusChanged()}
        live=current.map{$0.hot ? .hot:.other}
        guard let current else {
            speed=Bytes();samples=[];reconciliation=AttributionWindow();return
        }
        let prior=ledger.checkpoint
        ledger.checkpoint=Checkpoint(current,now)
        guard let old=previous,old.key==current.key,duration>0.1,duration<90 else {
            speed=Bytes();samples=[];reconciliation=AttributionWindow()
            if let change=prior?.bridged(current,now:now), change.sum>0 {
                ledger.record(Bucket(recovered:change,total:change),hotspot:current.hot,date:now)
                let notes=ledger.check(now)
                if !notes.isEmpty {alert(notes)}
                save()
            }
            return
        }
        let amount=current.bytes-old.bytes
        speed=Bytes(rx:amount.rx/duration,tx:amount.tx/duration)
        samples=Array((samples+[speed.sum]).suffix(60))
        var raw=[String:Bytes]()
        if cache.count>1500 {cache.removeAll()}
        for (token,count) in entries {
            let id=cache[token] ?? identity(token)
            cache[token]=id
            if id.relay {continue}
            raw[id.name,default:Bytes()] += count
            if let path=id.path,ledger.paths[id.name] != path { ledger.paths[id.name]=path }
        }
        var next=ledger
        next.record(reconciliation.place(raw,amount,now,current.key),hotspot:current.hot,date:now)
        let notes=next.check(now)
        ledger=next
        if !notes.isEmpty {alert(notes)}
        if !notes.isEmpty || now.timeIntervalSince(lastSave)>=15 {save()}
    }
    func save(){
        guard !failedLoad else {return}
        do {
            try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let encoder=JSONEncoder()
            try encoder.encode(ledger).write(to:file,options:.atomic)
            lastSave=Date()
        } catch {problem="统计未能写入磁盘，请检查剩余空间"}
    }
    func apply(_ prefs:Prefs, balanceGB:Double?,clear:Bool=false) {
        if prefs.trackMode != ledger.prefs.trackMode {previous=nil;ledger.checkpoint=nil}
        ledger.prefs=prefs
        if clear {ledger.balance=nil}
        if let b=balanceGB {ledger.balance=Balance(at:Date(),initial:b*GB)}
        let notes=ledger.check(Date())
        if !notes.isEmpty {alert(notes)}
        save();statusChanged()
    }
    func stop(){
        paused=true;flush?.cancel();timer?.invalidate();pathMonitor.cancel()
        proc?.terminate();proc=nil
        if let prev=previous,let end=link(ledger.prefs.trackMode,expensive),end.key==prev.key {
            let now=Date()
            ledger.record(Bucket(total:end.bytes-prev.bytes),hotspot:end.hot,date:now)
            ledger.checkpoint=Checkpoint(end,now)
        }
        save()
    }
}
