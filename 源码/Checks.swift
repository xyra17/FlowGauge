import Foundation
@main enum Checks {
  // Exercise real parent death without touching the installed monitor or its data.
  static func checkReaderExit(_ signal:Int32) throws {
    let owner=Process(), pipe=Pipe()
    owner.executableURL=Bundle.main.executableURL!
    owner.arguments=["--reader-owner"]
    owner.standardOutput=pipe
    try owner.run()
    let data=pipe.fileHandleForReading.availableData
    guard let pid=Int32(String(decoding:data,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)),
          pid>1, owner.isRunning, kill(pid,0)==0 else {
        if owner.isRunning {owner.terminate()}
        fatalError("test reader did not start")
    }
    kill(owner.processIdentifier,signal)
    owner.waitUntilExit()
    for _ in 0..<100 {
        if kill(pid,0)<0 && errno==ESRCH {return}
        usleep(20_000)
    }
    fatalError("reader survived its owner: \(pid)")
  }
  static func main() throws {
    if CommandLine.arguments.contains("--reader-owner") {
        let m=Monitor()
        m.file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"/session.json")
        m.startReader()
        let timeout=Date().addingTimeInterval(4)
        while !m.parser.header && Date()<timeout {RunLoop.current.run(until:Date().addingTimeInterval(0.02))}
        guard m.parser.header, let reader=m.proc, reader.isRunning else {m.proc?.terminate();exit(1)}
        print(reader.processIdentifier);fflush(stdout)
        RunLoop.current.run(until:Date().addingTimeInterval(6))
        reader.terminate()
        exit(1)
    }
    try checkReaderExit(SIGTERM)
    try checkReaderExit(SIGKILL)
    print("OK: reader exits on TERM and KILL of its owner")
    if CommandLine.arguments.contains("--reader-only") {return}
    let fmt=ISO8601DateFormatter()
    let day=fmt.date(from:"2026-12-22T15:55:00Z")!
    let tomorrow=day.addingTimeInterval(3600)
    var book=Ledger()
    book.prefs.daily=1;book.prefs.single=500;book.prefs.monthly=2
    book.prefs.custom["A"]=100;book.prefs.custom["B"]=0
    book.balance=Balance(at:day,initial:1.9*GB)
    let b=Bucket(total:Bytes(rx:800*MB,tx:10*MB),apps:["A":Bytes(rx:90*MB),"B":Bytes(rx:710*MB,tx:10*MB)])
    book.record(b,hotspot:false,date:day)
    precondition(book.check(day).isEmpty && book.activeBalance(day)?.left==1.9*GB)
    book.record(b,hotspot:true,date:day)
    precondition(book.check(day).count==2 && book.check(day).isEmpty)
    book.record(Bucket(total:Bytes(rx:200*MB),apps:["A":Bytes(rx:40*MB)]),hotspot:true,date:day)
    precondition(book.check(day).count==3 && book.check(day).isEmpty)
    precondition(book.bucket(.all,.today,day).total.sum==1820*MB)
    precondition(book.bucket(.hot,.today,tomorrow).total.sum==0)
    precondition(book.bucket(.hot,.yesterday,tomorrow).total.sum==1010*MB)
    book.record(b,hotspot:true,date:tomorrow)
    precondition(book.check(tomorrow).count==3)
    precondition(book.activeBalance(fmt.date(from:"2027-01-01T01:10:00Z")!)==nil)
    precondition(dayKey(period(fmt.date(from:"2026-02-28T01:00:00Z")!,31).0)=="2026-02-28")
    precondition(dayKey(period(fmt.date(from:"2026-02-24T01:00:00Z")!,31).0)=="2026-01-31")
    let copy=try JSONDecoder().decode(Ledger.self,from:JSONEncoder().encode(book))
    precondition(copy.bucket(.hot,.month,tomorrow).total.sum==1820*MB)
    let capped=attribute(["A":Bytes(rx:700,tx:200),"B":Bytes(rx:300,tx:900)],Bytes(rx:800,tx:900))
    precondition(capped.apps.values.reduce(Bytes(),+).sum<=1700)
    precondition(ranked(capped.apps,.tx).first!.key=="B" && ranked(capped.apps,.rx).first!.key=="A")
    var parser=Parser()
    for line in [",interface,bytes_in,bytes_out,","test.99,,90000,0,",",interface,bytes_in,bytes_out,","test.99,,40,2,","tcp4 local<->remote,utun98,40,2,","tcp4 local<->local,lo0,50,3,"] {_=parser.line(line)}
    precondition(parser.entries["test.99"]?.sum==42)
    precondition(identity("iKuuuVPNCore.999999").relay)
    print("OK: scopes, custom and muted rules, reminders, deduplication, cycle resets, balance, ranking, parser, persistence, VPN")
    precondition(barText(255000000)=="今日 0.26 G" || barText(255000000)=="今日 0.25 G")
    precondition(barText(251000000)=="今日 0.25 G" && barText(0,compact:true)=="0.00G")
    var style=Prefs();style.compactBar=true
    var sample=Ledger()
    let date=fmt.date(from:"2026-12-23T01:00:00Z")!
    for (offset,amount) in [(0,0.72),(-2,2.73),(-3,9.03),(-23,5.0)] {
        sample.record(Bucket(total:Bytes(rx:amount*GB)),hotspot:true,date:date.addingTimeInterval(Double(offset)*86400))
    }
    sample.record(Bucket(total:Bytes(tx:GB)),hotspot:false,date:date)
    style.reset=21
    var automatic=style
    automatic.barLayout = .today
    let ordinary=BarUsage(sample,automatic,date,current:.other)
    precondition(ordinary.scope == .other && ordinary.gauge.readout?.top=="1.00G")
    precondition(ordinary.gauge.percent==nil && !ordinary.gauge.showsRing)
    let hotspot=BarUsage(sample,automatic,date,current:.hot)
    precondition(hotspot.gauge.readout?.top=="0.72G" && hotspot.gauge.percent==72)
    automatic.barStyle="ring"
    precondition(!BarUsage(sample,automatic,date,current:.other).gauge.showsRing)
    precondition(BarUsage(sample,automatic,date,current:.hot).gauge.showsRing)
    automatic.barStyle=nil
    for layout in BarLayout.allCases {
        automatic.barLayout=layout
        for pin:Scope? in [nil,.hot,.other,.all] {
            automatic.barScope=pin
            let decoded=try JSONDecoder().decode(Prefs.self,from:JSONEncoder().encode(automatic))
            for current:Scope in [.hot,.other] {
                let value=BarUsage(sample,decoded,date,current:current)
                precondition(value.scope == (pin ?? current))
                precondition(value.primary == sample.bucket(pin ?? current,layout.first,date).total)
                precondition(value.today == sample.bucket(pin ?? current,.today,date).total)
                precondition((value.gauge.percent != nil) == (value.scope == .hot))
            }
        }
    }
    let home=Monitor()
    precondition(home.dashboardScope == .all)
    home.live = .other
    home.ledger.prefs.barScope = .hot
    precondition(home.dashboardScope == .other)
    home.dashboardOverride = .all
    home.live = .hot
    precondition(home.dashboardScope == .all)
    home.openDashboard()
    precondition(home.dashboardScope == .hot)
    home.live = .other
    precondition(home.dashboardScope == .other)
    home.dashboardOverride = .hot
    home.openDashboard()
    precondition(home.dashboardScope == .other)
    home.ledger.checkpoint=Checkpoint(Link(name:"en0",addr:"test",hot:false,bytes:Bytes()),date)
    home.live=nil
    precondition(home.dashboardScope == .other)
    print("OK: menu follows both networks, pinned scopes, reopening, manual browsing and offline fallback")
    let expected:[BarLayout:(String,String?)]=[.weekToday:("3.45G","0.72G"),.monthToday:("12.48G","0.72G"),.today:("0.72G",nil),.week:("3.45G",nil),.month:("12.48G",nil)]
    precondition(style.layout == .weekToday && style.palette == .lagoon)
    precondition(style.textSize == .standard)
    for size in BarTextSize.allCases {
        style.barTextSize=size
        for layout in BarLayout.allCases {
            style.barLayout=layout
            let persisted=try JSONDecoder().decode(Prefs.self,from:JSONEncoder().encode(style))
            let reading=BarUsage(sample,persisted,date,current:.hot).gauge.readout!
            precondition(reading.pointSize==size.points(paired:layout.paired))
            precondition(reading.image(dark:true).size.height<=22)
        }
    }
    style.barTextSize=nil
    print("OK: four size settings on five layouts, persistence and height")
    for palette in BarPalette.allCases {
        style.barPalette=palette
        let restored=try JSONDecoder().decode(Prefs.self,from:JSONEncoder().encode(style))
        precondition(restored.palette==palette)
        for layout in BarLayout.allCases {
            style.barLayout=layout
            let label=BarUsage(sample,style,date,current:.hot).gauge.readout!
            precondition(label.palette==palette && label.topIsToday==(layout == .today))
            for dark in [true,false] {
                precondition(label.image(dark:dark).isTemplate == (palette == .mono))
                precondition(label.image(dark:dark,preview:true).isTemplate==false)
            }
        }
    }
    style.barPalette=nil
    print("OK: palette persistence, all layouts, light and dark rendering modes")
    for layout in BarLayout.allCases {
        style.barLayout=layout
        let restored=try JSONDecoder().decode(Prefs.self,from:JSONEncoder().encode(style))
        let readout=BarUsage(sample,restored,date,current:.hot).gauge.readout!
        precondition(readout.top==expected[layout]!.0 && readout.bottom==expected[layout]!.1)
        for scope in Scope.allCases {
            precondition(sample.barTotal(scope,layout.first,date)==sample.bucket(scope,layout.first,date).total)
        }
    }
    style.barLayout = .today
    for size in BarTextSize.allCases {
        style.barTextSize=size
        for amount in [0.0,1.00,8.88,12.34,123.45,8888.88] {
            let g=MenuGauge(bytes:amount*GB,prefs:style)
            let readout=g.readout!
            precondition(readout.caption==nil && readout.metric && readout.bottom==nil && readout.top==barText(amount*GB,compact:true) && !g.showsRing && !g.digital)
            precondition(readout.arrows && readout.width>=25 && readout.width<80)
            var hidden=style;hidden.barArrows=false
            let saved=try JSONDecoder().decode(Prefs.self,from:JSONEncoder().encode(hidden))
            let plain=MenuGauge(bytes:amount*GB,prefs:saved).readout!
            precondition(!plain.arrows && plain.width+11==readout.width && plain.top==readout.top)
        }
    }
    style.barTextSize=nil
    style.compactBar=false
    precondition(BarUsage(sample,style,date,current:.hot).gauge.readout?.caption=="TODAY")
    style.barStyle="plain"
    precondition(BarUsage(sample,style,date,current:.hot).gauge.readout?.caption==nil)
    style.barStyle=nil
    print("OK: centered digits, optional TODAY, single-line fallback and multi-digit totals")
    style.barLayout = .weekToday;style.compactBar=false;style.barScope = .all
    let labelled=BarUsage(sample,style,date,current:.hot).gauge.readout!
    precondition(labelled.top=="周 4.45G" && labelled.bottom=="日 1.72G")
    let monday=fmt.date(from:"2026-12-28T01:00:00Z")!
    precondition(sample.barTotal(.hot,.calendarWeek,monday).sum==0)
    let jan=fmt.date(from:"2027-01-01T01:00:00Z")!
    sample.record(Bucket(total:Bytes(rx:GB)),hotspot:true,date:monday)
    precondition(sample.barTotal(.hot,.calendarMonth,jan).sum==0 && sample.barTotal(.hot,.calendarWeek,jan).sum==GB)
    print("OK: five menu layouts, scope, stored settings, Monday and month rollover")
    style=Prefs();style.compactBar=true;style.barLayout = .today;style.barStyle="digital"
    let badge=MenuGauge(bytes:604_000_000,prefs:style)
    precondition(badge.text=="0.60G" && badge.percent==60 && badge.tone == .normal && badge.showsRing)
    precondition(MenuGauge(bytes:800_000_000,prefs:style).tone == .near)
    precondition(MenuGauge(bytes:GB,prefs:style).tone == .reached)
    precondition(badge.digital && DigitalReadout(gauge:badge).width==32)
    style.barStyle="ring"
    precondition(!MenuGauge(bytes:GB,prefs:style).digital)
    style.barStyle=nil
    style.barScope = .all
    precondition(MenuGauge(bytes:GB,prefs:style).ring==nil)
    style.scope = .all; style.daily=0
    precondition(MenuGauge(bytes:GB,prefs:style).percent==nil)
    style.daily=1;style.showGauge=false
    precondition(MenuGauge(bytes:GB,prefs:style).ring==nil)
    let now=Date(), first=Link(name:"en0",addr:"test",hot:true,bytes:Bytes(rx:100,tx:50))
    let checkpoint=Checkpoint(first,now.addingTimeInterval(-12))
    let next=Link(name:"en0",addr:"test2",hot:true,bytes:Bytes(rx:150,tx:65))
    var actual=checkpoint
    actual=Checkpoint(first,now)
    precondition(actual.bridged(next,now:now)==Bytes(rx:50,tx:15))
    precondition(actual.bridged(Link(name:"en0",addr:"x",hot:false,bytes:next.bytes),now:now)==nil)
    precondition(actual.bridged(next,now:now.addingTimeInterval(100))==nil)
    var recon=AttributionWindow()
    let x=recon.place(["A":Bytes(rx:500,tx:20)],Bytes(rx:200,tx:60),now,"hot")
    let y=recon.place(["B":Bytes(rx:100,tx:80)],Bytes(rx:400,tx:40),now.addingTimeInterval(2),"hot")
    precondition(x.apps["A"]!.rx+y.apps["A"]!.rx==500 && y.apps["B"]!.tx==80)
    let z=recon.place(["C":Bytes(rx:400,tx:400)],Bytes(),now.addingTimeInterval(4),"other")
    precondition(z.apps.isEmpty)
    let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
    let ledgerPath=Monitor.ledgerURL(beside:root.appendingPathComponent("流量表.app"))
    precondition(ledgerPath.standardizedFileURL.path==root.appendingPathComponent("数据/session.json").standardizedFileURL.path)
    if FileManager.default.fileExists(atPath:ledgerPath.path) {
        _=try JSONDecoder().decode(Ledger.self,from:Data(contentsOf:ledgerPath))
        print("Verified project ledger",ledgerPath.path)
    }
    print("OK: G formatting, checkpoint separation, delayed VPN intervals, legacy ledger")
    let m=Monitor()
    m.file=FileManager.default.temporaryDirectory.appendingPathComponent("flowtest-"+UUID().uuidString+"/session.json")
    m.start();print("Initial",m.live as Any,m.problem,m.proc?.processIdentifier as Any);fflush(stdout)
    RunLoop.current.run(until:Date().addingTimeInterval(7.1))
    let result=m.ledger.bucket(.all,.today)
    print("REAL:",m.live?.rawValue ?? "offline",result.total.sum, "ranked", result.apps.count,"attributed",result.apps.values.reduce(Bytes(),+).sum,"samples",m.samples.count, "running",m.proc?.isRunning ?? false)
    let reader=m.proc!
    m.startReader()
    precondition(reader===m.proc && reader.isRunning)
    print("parser",m.parser.header,m.parser.first,m.parser.entries.count,m.buffer.count,m.problem);fflush(stdout)
    m.stop();m.stop()
    precondition(!reader.isRunning && m.proc==nil && kill(reader.processIdentifier,0) == -1 && errno==ESRCH)
    print("OK: single reader and normal shutdown")
    try? FileManager.default.removeItem(at:m.file.deletingLastPathComponent())
    precondition(result.total.sum>0 && m.samples.count>=3 && !result.apps.isEmpty)
  }
}
