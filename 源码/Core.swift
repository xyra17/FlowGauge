import Cocoa
import SystemConfiguration
import Network
import ServiceManagement

@_silgen_name("totals") func totals(_ name:UnsafePointer<CChar>, _ rx:UnsafeMutablePointer<UInt64>, _ tx:UnsafeMutablePointer<UInt64>) -> Int32
@_silgen_name("apppath") func apppath(_ pid:Int32, _ path:UnsafeMutablePointer<CChar>) -> Int32

let GB = 1_000_000_000.0, MB = 1_000_000.0
func sizeText(_ amount:Double) -> String {
    if amount >= GB { return String(format:"%.2f GB",amount/GB) }
    if amount >= MB { return String(format:"%.1f MB",amount/MB) }
    if amount >= 1000 { return String(format:"%.1f KB",amount/1000) }
    return "\(Int(max(0,amount))) B"
}
struct Bytes:Codable,Equatable {
    var rx=0.0, tx=0.0
    var sum:Double { rx+tx }
    static func +(l:Self,r:Self)->Self { Self(rx:l.rx+r.rx,tx:l.tx+r.tx) }
    static func +=(l:inout Self,r:Self){ l=l+r }
    static func -(l:Self,r:Self)->Self { Self(rx:max(0,l.rx-r.rx),tx:max(0,l.tx-r.tx)) }
}
func barText(_ amount:Double,compact:Bool=false)->String {
    (compact ? "" : "今日 ")+String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),amount/GB)+(compact ? "G":" G")
}
struct Bucket:Codable {
    var recovered:Bytes? = nil
    var total=Bytes()
    var apps=[String:Bytes]()
    mutating func add(_ b:Bucket) {
        total += b.total
        if let r=b.recovered { recovered=(recovered ?? Bytes())+r }
        for (key,value) in b.apps { apps[key,default:Bytes()] += value }
    }
}
enum Scope:String,CaseIterable,Codable,Identifiable {
    case hot="手机热点",other="普通网络",all="全部网络"
    var id:Self { self }
}
enum Span:String,CaseIterable,Identifiable {
    case today="今天",yesterday="昨天",calendarWeek="本周",calendarMonth="本月",week="近 7 天",month="本周期"
    var id:Self {self}
}
enum Order:String,CaseIterable,Identifiable {
    case sum="总流量",rx="下载",tx="上传"
    var id:Self {self}
    func value(_ b:Bytes)->Double {switch self {case .sum:return b.sum;case .rx:return b.rx;case .tx:return b.tx}}
}
func ranked(_ apps:[String:Bytes],_ order:Order)->[(key:String,value:Bytes)] {
    apps.sorted {
        let a=order.value($0.value), b=order.value($1.value)
        return a==b ? $0.key.localizedStandardCompare($1.key) == .orderedAscending : a>b
    }
}
func dayKey(_ day:Date)->String {
    let p=Calendar.current.dateComponents([.year,.month,.day],from:day)
    return String(format:"%04d-%02d-%02d",p.year!,p.month!,p.day!)
}
func period(_ date:Date,_ reset:Int)->(Date,Date) {
    let cal=Calendar.current, month=cal.dateInterval(of:.month,for:date)!.start
    func anchor(_ i:Int)->Date {
        let first=cal.date(byAdding:.month,value:i,to:month)!
        let last=cal.range(of:.day,in:.month,for:first)!.count
        return cal.date(byAdding:.day,value:min(last,max(reset,1))-1,to:first)!
    }
    return date<anchor(0) ? (anchor(-1),anchor(0)):(anchor(0),anchor(1))
}
enum BarTextSize:Int,Codable,CaseIterable {
    case small=18, standard=19, large=20, extraLarge=21
    func points(paired:Bool)->CGFloat {
        CGFloat(rawValue)/2 + (paired ? 0:1)
    }
}
enum BarPalette:String,Codable,CaseIterable {
    case lagoon,iris,sunset,mono
    var label:String {
        switch self {
        case .lagoon:return "蓝绿"
        case .iris:return "紫粉"
        case .sunset:return "暖橙"
        case .mono:return "单色"
        }
    }
}
enum BarLayout:String,Codable,CaseIterable {
    case weekToday, monthToday, today, week, month
    var label:String {
        switch self {
        case .weekToday:return "双行 · 本周 / 今日"
        case .monthToday:return "双行 · 本月 / 今日"
        case .today:return "今日"
        case .week:return "单行 · 本周"
        case .month:return "单行 · 本月"
        }
    }
    var first:Span {
        switch self {
        case .weekToday,.week:return .calendarWeek
        case .monthToday,.month:return .calendarMonth
        case .today:return .today
        }
    }
    var paired:Bool { self == .weekToday || self == .monthToday }
}
struct Prefs:Codable {
    var scope:Scope = .hot
    var daily=1.0, monthly=0.0, single=500.0
    var custom=[String:Double]()
    var reset=1, early=80, warning=1.0
    var trackMode=0
    // nil follows the connection. Explicit choices pin only the menu bar.
    var barScope:Scope?
    func menuScope(on current:Scope)->Scope {barScope ?? current}
    var compactBar:Bool?
    var showGauge:Bool?
    var barStyle:String?
    var barLayout:BarLayout?
    var barPalette:BarPalette?
    var barTextSize:BarTextSize?
    var barArrows:Bool?
    var textSize:BarTextSize {barTextSize ?? .standard}
    var palette:BarPalette {barPalette ?? .lagoon}
    var layout:BarLayout { barLayout ?? .weekToday }
    var singleStyle:String { (showGauge ?? true) ? (barStyle ?? "metric") : "plain" }
    var usesProgress:Bool { layout == .today && ["ring","digital"].contains(singleStyle) }
}
struct Balance:Codable {
    var at:Date
    var initial:Double
    var spent=0.0
    var left:Double { max(0,initial-spent) }
}
struct LogEntry:Codable,Identifiable {
    var id=UUID()
    var at:Date
    var message:String
}
struct Ledger:Codable {
    var start=Date()
    var hot=[String:Bucket](), other=[String:Bucket]()
    var prefs=Prefs()
    var balance:Balance?
    var fired=[String:String]()
    var alerts=[LogEntry]()
    var paths=[String:String]()
    var checkpoint:Checkpoint?
    func bounds(_ span:Span,_ date:Date)->(Date,Date) {
        let cal=Calendar.current
        var first=date, last=date
        switch span {
        case .today:break
        case .yesterday:first=cal.date(byAdding:.day,value:-1,to:date)!;last=first
        case .calendarWeek:first=cal.date(byAdding:.day,value: -((cal.component(.weekday,from:date)+5)%7),to:cal.startOfDay(for:date))!
        case .calendarMonth:first=cal.dateInterval(of:.month,for:date)!.start
        case .week:first=cal.date(byAdding:.day,value:-6,to:date)!
        case .month:first=period(date,prefs.reset).0
        }
        return (first,last)
    }
    // The status item needs only totals. Avoid merging a month of per-app dictionaries.
    func barTotal(_ scope:Scope,_ span:Span,_ date:Date)->Bytes {
        let (first,last)=bounds(span,date)
        let a=dayKey(first), b=dayKey(last)
        var result=Bytes()
        func collect(_ map:[String:Bucket]) {
            if a==b {result += map[a]?.total ?? Bytes();return}
            for (key,value) in map where key>=a && key<=b {result += value.total}
        }
        if scope != .other {collect(hot)}
        if scope != .hot {collect(other)}
        return result
    }
    func bucket(_ scope:Scope,_ span:Span,_ date:Date = Date())->Bucket {
        let (first,last)=bounds(span,date)
        let a=dayKey(first), b=dayKey(last)
        var result=Bucket()
        func collect(_ map:[String:Bucket]) {
            for (k,v) in map where k>=a && k<=b {result.add(v)}
        }
        if scope != .other {collect(hot)}
        if scope != .hot {collect(other)}
        return result
    }
    mutating func record(_ b:Bucket,hotspot:Bool,date:Date) {
        let k=dayKey(date)
        if hotspot { hot[k,default:Bucket()].add(b); balance?.spent += b.total.sum }
        else {other[k,default:Bucket()].add(b)}
    }
    func activeBalance(_ date:Date)->Balance? {
        guard let b=balance, b.at>=period(date,prefs.reset).0, b.at<=date else {return nil}
        return b
    }
    mutating func check(_ date:Date)->[String] {
        // Quotas are for carrier data, so ordinary Wi-Fi must never trigger them.
        let scope:Scope = .hot
        let daily=bucket(scope,.today,date)
        let day=dayKey(date), month=dayKey(period(date,prefs.reset).0)
        var messages=[String]()
        func emit(_ code:String,_ stamp:String,_ message:String) {
            guard fired[code] != stamp else {return}
            fired[code]=stamp
            messages.append(message)
            alerts.insert(LogEntry(at:date,message:message),at:0)
        }
        func test(_ name:String,_ amount:Double,_ limit:Double,_ key:String,_ stamp:String) {
            guard limit>0 else {return}
            let code=scope.rawValue+key+String(limit)
            let msg="\(scope.rawValue) · \(name)已用 \(sizeText(amount))"
            if amount>=limit {
                emit(code,stamp,msg+"，达到 \(sizeText(limit)) 上限")
                fired[code+"early"]=stamp
            } else if prefs.early>0 && amount>=limit*Double(prefs.early)/100 && fired[code] != stamp {
                emit(code+"early",stamp+"-\(prefs.early)",msg+"，达到上限的 \(prefs.early)%")
            }
        }
        test("今日",daily.total.sum,prefs.daily*GB,"day",day)
        if prefs.monthly>0 {
            test("本周期",barTotal(scope,.month,date).sum,prefs.monthly*GB,"month",month)
        }
        for (name,n) in ranked(daily.apps,.sum) {
            test(name+" 今日",n.sum,(prefs.custom[name] ?? prefs.single)*MB,"app:"+name,day)
        }
        if let b=activeBalance(date),prefs.warning>0,b.left<=prefs.warning*GB {
            emit("balance",String(b.at.timeIntervalSince1970)+"-\(prefs.warning)","通用流量估算剩余 \(sizeText(b.left))，请在运营商 App 核对")
        }
        if alerts.count>80 {alerts=Array(alerts.prefix(80))}
        return messages
    }
}
struct Checkpoint:Codable {
    let name:String, hot:Bool, at:Date, boot:TimeInterval, bytes:Bytes
    init(_ link:Link,_ date:Date) {
        name=link.name;hot=link.hot;at=date;boot=date.timeIntervalSince1970-ProcessInfo.processInfo.systemUptime;bytes=link.bytes
    }
    func bridged(_ current:Link,now:Date)->Bytes? {
        let dt=now.timeIntervalSince(at)
        guard dt>=0 && dt<=90 && dayKey(at)==dayKey(now),name==current.name, hot==current.hot,
              abs(now.timeIntervalSince1970-ProcessInfo.processInfo.systemUptime-boot)<3,
              current.bytes.rx>=bytes.rx,current.bytes.tx>=bytes.tx else{return nil}
        return current.bytes-bytes
    }
}
struct Link {
    let name:String, addr:String, hot:Bool, bytes:Bytes
    var key:String {name+"|"+addr+"|"+String(hot)}
}
func link(_ mode:Int,_ expensive:Bool)->Link? {
    // Use the physical service even when a VPN owns the default route.
    guard let db=SCDynamicStoreCreate(nil,"FlowMeter" as CFString,nil,nil) else {return nil}
    func read(_ key:String)->[String:Any] { SCDynamicStoreCopyValue(db,key as CFString) as? [String:Any] ?? [:] }
    let main=read("State:/Network/Global/IPv4")
    let primary=main["PrimaryInterface"] as? String ?? ""
    var choices=["en0"]
    if primary.hasPrefix("en"){choices.insert(primary,at:0)}
    if let keys=SCDynamicStoreCopyKeyList(db,"State:/Network/Interface/en[0-9]+/IPv[46]" as CFString) as? [String] {
        for k in keys {let parts=k.split(separator:"/"); if parts.count>=5 { choices.append(String(parts[3])) }}
    }
    for n in choices {
        let v4=read("State:/Network/Interface/"+n+"/IPv4")
        let ips=v4["Addresses"] as? [String] ?? []
        let v6=(read("State:/Network/Interface/"+n+"/IPv6")["Addresses"] as? [String] ?? []).filter{!$0.hasPrefix("fe80:")}
        guard let ip=ips.first(where:{!$0.hasPrefix("169.254.")}) ?? v6.first else {continue}
        var r:UInt64=0,t:UInt64=0
        guard totals(n,&r,&t)==1 else {continue}
        let auto=ip.hasPrefix("172.20.10.") || (n=="en0" && expensive)
        return Link(name:n,addr:ip,hot:mode==0 ? auto:mode==1,bytes:Bytes(rx:Double(r),tx:Double(t)))
    }
    return nil
}
struct IDInfo {
    let name:String
    var path:String?=nil
    var relay=false
}
func identity(_ token:String)->IDInfo {
    guard let dot=token.lastIndex(of:"."),let pid=Int32(token[token.index(after:dot)...]) else {return IDInfo(name:token)}
    let raw=String(token[..<dot]).trimmingCharacters(in:.whitespaces)
    var buf=[CChar](repeating:0,count:4096)
    let path=apppath(pid,&buf)>0 ? String(cString:buf):""
    let short=(path as NSString).lastPathComponent
    let relays=["ikuuuvpncore","ikuuuvpn","mihomo","clash","sing-box","surge","v2ray","xray","clash-verge","ss-local","wireguard-go","shadowrocket"]
    if relays.contains(where:{raw.lowercased().hasPrefix($0) || short.lowercased().hasPrefix($0)}) {return IDInfo(name:raw,relay:true)}
    if let range=path.range(of:".app/"){
        let bundle=String(path[..<range.upperBound].dropLast())
        let name=(bundle as NSString).lastPathComponent.dropLast(4)
        let map=["BaiduNetdisk":"百度网盘","TencentMeeting":"腾讯会议","WeChat":"微信","WeCom":"企业微信","NeteaseMusic":"网易云音乐","CometUpdater":"Comet 后台更新器"]
        return IDInfo(name:map[String(name)] ?? String(name),path:bundle)
    }
    if raw.hasPrefix("com.apple.WebKi") {
        if let app=NSRunningApplication(processIdentifier:pid),let name=app.localizedName, !name.contains("com.apple"),name != "Networking" {
            let label=name.replacingOccurrences(of:" Networking",with:"")
            if label.hasPrefix("Safari") {return IDInfo(name:"Safari",path:"/Applications/Safari.app")}
            return IDInfo(name:label)
        }
        return IDInfo(name:"WebKit 网页服务")
    }
    let label=short.isEmpty ? raw:short
    let map=["mobileassetd":"系统组件下载","nsurlsessiond":"系统后台传输","softwareupdated":"系统更新","bird":"iCloud 云盘","cloudd":"iCloud","mDNSResponder":"系统域名服务","apsd":"系统推送","WeChat":"微信","BaiduNetdisk":"百度网盘","TencentMeeting":"腾讯会议"]
    return IDInfo(name:map[label] ?? label)
}
struct Parser {
    var owner="", header=false, first=true
    var entries=[String:Bytes]()
    var adapter="en0"
    // Never store endpoint addresses. Ignore loopback and VPN relays.
    mutating func line(_ line:String)->[String:Bytes]? {
        if line.hasPrefix(",interface,") {
            let previous=entries
            entries.removeAll(keepingCapacity:true);owner=""
            if !header {header=true;return nil}
            if first {first=false;return nil}
            return previous
        }
        let s=line.split(separator:",",omittingEmptySubsequences:false)
        guard s.count>=4 else {return nil}
        if s[1].isEmpty {
            if !s[0].contains("<->") && s[0].last?.isNumber == true {owner=String(s[0])}
            return nil
        }
        guard !owner.isEmpty, s[1]==adapter || s[1].hasPrefix("utun") else {return nil}
        let r=Double(s[2]) ?? 0, t=Double(s[3]) ?? 0
        if r>=0 && t>=0 && r+t>0 && r+t<1e12 {entries[owner,default:Bytes()] += Bytes(rx:r,tx:t)}
        return nil
    }
}
func attribute(_ raw:[String:Bytes],_ total:Bytes)->Bucket {
    // Do not inflate a process to fill gaps. Cap each direction at the real interface total.
    let sum=raw.values.reduce(Bytes(),+)
    let a=min(1,total.rx/max(1,sum.rx)), b=min(1,total.tx/max(1,sum.tx))
    var result=Bucket(total:total)
    for (k,v) in raw {
        let amount=Bytes(rx:(v.rx*a).rounded(.down),tx:(v.tx*b).rounded(.down))
        if amount.sum>0 { result.apps[k]=amount }
    }
    return result
}

func num(_ x:Double)->String { String(format:"%.6f",x).replacingOccurrences(of:"\\.?0+$",with:"",options:.regularExpression) }

/// Reconcile only observed app bytes and matching physical bytes over a few seconds.
/// Tunnels can deliver their samples slightly before or after the physical adapter.
struct AttributionWindow {
    private var pending=[(Date,[String:Bytes])]()
    private var unused=[(Date,Bytes)]()
    private var group=""
    mutating func place(_ raw:[String:Bytes],_ total:Bytes,_ date:Date,_ scope:String)->Bucket {
        let key=dayKey(date)+scope
        if key != group {pending=[];unused=[];group=key}
        pending.removeAll{date.timeIntervalSince($0.0)>8}
        unused.removeAll{date.timeIntervalSince($0.0)>8}
        pending.append((date,raw));unused.append((date,total))
        var combined=[String:Bytes]()
        for (_,dict) in pending {for (app,v) in dict {combined[app,default:Bytes()] += v}}
        let available=unused.reduce(Bytes()){$0+$1.1}
        var result=attribute(combined,available)
        var allocation=result.apps
        for i in pending.indices {
            for (app,v) in pending[i].1 {
                guard let used=allocation[app] else {continue}
                let residual=v-used
                allocation[app]=used-v
                if residual.sum==0 {pending[i].1.removeValue(forKey:app)} else {pending[i].1[app]=residual}
            }
        }
        var used=result.apps.values.reduce(Bytes(),+)
        for i in unused.indices {
            let avail=unused[i].1;unused[i].1=avail-used;used=used-avail
        }
        result.total=total
        return result
    }
}
