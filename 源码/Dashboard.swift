import SwiftUI
import AppKit
import ServiceManagement

private func adaptive(_ light:Int,_ dark:Int)->Color {
    Color(nsColor:NSColor(name:nil){ appearance in
        let rgb=appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dark:light
        return NSColor(srgbRed:CGFloat(rgb>>16)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
    })
}
private enum GaugeTheme:String,CaseIterable {
    case aurora="极光彩", champagne="香槟金", arctic="冰川蓝", jade="松石绿"
    var accent:Color {
        switch self {
        case .aurora:return adaptive(0x087E86,0x7BE8E0)
        case .champagne:return adaptive(0x86561C,0xEAC48B)
        case .arctic:return adaptive(0x305D91,0xA4CBF6)
        case .jade:return adaptive(0x176758,0x84D3B7)
        }
    }
    var upload:Color {
        switch self {
        case .aurora:return adaptive(0x6E4A9E,0xC8ACFF)
        case .champagne:return adaptive(0x456283,0xA3BBD5)
        case .arctic:return adaptive(0x705197,0xC3AEDF)
        case .jade:return adaptive(0x884D29,0xE2AC8C)
        }
    }
    var downloadBar:Color {
        switch self {
        case .aurora:return adaptive(0x129C8B,0x5CE4B5)
        case .champagne:return adaptive(0xB08649,0xDBB581)
        case .arctic:return adaptive(0x5789BB,0x91B9E4)
        case .jade:return adaptive(0x388D76,0x73BCA4)
        }
    }
    var uploadBar:Color {
        switch self {
        case .aurora:return adaptive(0x9B70D0,0xB995FF)
        case .champagne:return adaptive(0x6886A7,0x92AAC3)
        case .arctic:return adaptive(0x9470B2,0xB49FD5)
        case .jade:return adaptive(0xB37554,0xCE9C7D)
        }
    }
    var traceColors:[Color] {
        switch self {
        case .aurora:return [adaptive(0x0A9C91,0x6FF5D0),adaptive(0x427CDA,0x8CC7FF),adaptive(0x9259C8,0xD0A7FF)]
        default:return [accent,downloadBar]
        }
    }
    var backgroundColors:[Color] {
        switch self {
        case .aurora:return [adaptive(0xF3FBFC,0x101A23),adaptive(0xFCFDFE,0x11131B),adaptive(0xF8F4FC,0x171422)]
        default:return [dashboardBackground,dashboardBackground]
        }
    }
    var sidebarColors:[Color] {
        switch self {
        case .aurora:return [adaptive(0xEAF7F5,0x172A31),adaptive(0xF2ECF9,0x211A2C)]
        default:return [panelColor,panelColor]
        }
    }
}
private struct GaugeThemeKey:EnvironmentKey {static let defaultValue=GaugeTheme.champagne}
private extension EnvironmentValues {
    var gaugeTheme:GaugeTheme {
        get {self[GaugeThemeKey.self]}
        set {self[GaugeThemeKey.self]=newValue}
    }
}
private let secondaryInk=adaptive(0x635F58,0xADAEB3)
private let line=adaptive(0xE1DFDA,0x303035)
private let panelColor=adaptive(0xF2F1ED,0x1B1B1F)
let dashboardBackground=adaptive(0xFDFCF9,0x111114)
private let soft=adaptive(0xEAE8E3,0x252529)
private let porcelain=adaptive(0x23211F,0xF5F2ED)
func valid(_ s:String)->Double? {
    guard let d=Double(s.trimmingCharacters(in:.whitespacesAndNewlines).replacingOccurrences(of:",",with:".")), d.isFinite,d>=0,d<=10000000 else{return nil}
    return d
}
private struct QuietButton:ButtonStyle {
    @State private var hover=false
    func makeBody(configuration:Configuration)->some View {
        configuration.label.padding(.horizontal,7).frame(height:28).contentShape(Rectangle())
            .background(Color.primary.opacity(configuration.isPressed ? 0.13:hover ? 0.07:0),in:RoundedRectangle(cornerRadius:6))
            .onHover{hover=$0}
    }
}
private struct RateTrace:View {
    @Environment(\.gaugeTheme) private var theme
    let samples:[Double]
    @Binding var samplePosition:Double?
    var body:some View {
        Canvas { ctx,size in
            let h=size.height-7,w=size.width-7
            var grid=Path()
            for y in [3.5,h/2+3.5,h+3.5] {
                grid.move(to:.init(x:0,y:y));grid.addLine(to:.init(x:size.width,y:y))
            }
            ctx.stroke(grid,with:.color(secondaryInk.opacity(0.26)),style:StrokeStyle(lineWidth:0.6,dash:[2,3]))
            guard samples.count>1 else{return}
            let peak=max(1,samples.max() ?? 0)
            let points=samples.enumerated().map { i,value in
                CGPoint(x:3.5+w*CGFloat(i)/CGFloat(samples.count-1),y:3.5+h*(1-value/peak))
            }
            var trace=Path();trace.move(to:points[0])
            for i in 1..<points.count {
                let prev=points[i-1], p=points[i], mid=(prev.x+p.x)/2
                trace.addCurve(to:p,control1:CGPoint(x:mid,y:prev.y),control2:CGPoint(x:mid,y:p.y))
            }
            let end=points.last!
            var area=trace;area.addLine(to:CGPoint(x:end.x,y:h+3.5))
            area.addLine(to:CGPoint(x:3.5,y:h+3.5));area.closeSubpath()
            ctx.fill(area,with:.linearGradient(Gradient(colors:[theme.downloadBar.opacity(0.3),theme.downloadBar.opacity(0.025)]),startPoint:.zero,endPoint:CGPoint(x:0,y:h)))
            ctx.stroke(trace,with:.linearGradient(Gradient(colors:theme.traceColors),startPoint:.zero,endPoint:CGPoint(x:size.width,y:0)),style:StrokeStyle(lineWidth:1.55,lineCap:.round,lineJoin:.round))
            var dot=end
            if let samplePosition {
                dot=points[Int((samplePosition*Double(points.count-1)).rounded())]
                var cursor=Path()
                cursor.move(to:CGPoint(x:dot.x,y:0));cursor.addLine(to:CGPoint(x:dot.x,y:size.height))
                ctx.stroke(cursor,with:.color(secondaryInk.opacity(0.75)),style:StrokeStyle(lineWidth:1,dash:[2,2]))
            }
            ctx.fill(Path(ellipseIn:CGRect(x:dot.x-5.5,y:dot.y-5.5,width:11,height:11)),with:.color(theme.accent.opacity(0.18)))
            ctx.fill(Path(ellipseIn:CGRect(x:dot.x-3,y:dot.y-3,width:6,height:6)),with:.color(theme.accent))
        }.overlay {
            GeometryReader { geo in
                Color.clear.contentShape(Rectangle()).onContinuousHover { phase in
                    switch phase {
                    case .active(let point): samplePosition=min(1,max(0,(point.x-3.5)/max(1,geo.size.width-7)))
                    case .ended: samplePosition=nil
                    }
                }
            }
        }.onDisappear{samplePosition=nil}.accessibilityHidden(true)
    }
}
private struct MeterNumber:View {
    let bytes:Double, size:CGFloat
    var body:some View {
        let pieces=sizeText(bytes).split(separator:" ")
        HStack(alignment:.firstTextBaseline,spacing:5) {
            Text(String(pieces.first ?? "")).font(.system(size:size,weight:size>30 ? .medium:.semibold)).monospacedDigit().tracking(-0.85).foregroundStyle(porcelain)
            Text(String(pieces.last ?? "")).font(.system(size:size*0.5,weight:.medium)).foregroundStyle(secondaryInk)
        }.lineLimit(1).minimumScaleFactor(0.7).accessibilityElement(children:.combine)
    }
}
private struct BalanceMeter:View {
    @Environment(\.gaugeTheme) private var theme
    let balance:Balance?, expired:Bool, warning:Double, calibrate:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:4){
                Text("预计通用流量余额").foregroundStyle(secondaryInk)
                Spacer(minLength:1)
                Button(balance == nil ? "导入":"校准",action:calibrate).buttonStyle(.plain).foregroundStyle(theme.accent)
                    .help("导入运营商截图或手动填写余额")
            }.font(.system(size:12,weight:.medium)).frame(height:20)
            Spacer(minLength:4)
            if let bal=balance {
                let ratio=min(1,bal.left/max(1,bal.initial))
                let low=warning>0 && bal.left<=warning*GB
                MeterNumber(bytes:bal.left,size:27).foregroundStyle(low ? Color.orange:Color.primary)
                Spacer(minLength:4)
                GeometryReader { geo in
                    let count=36, pitch=(geo.size.width+2)/CGFloat(count)
                    HStack(spacing:2) {
                        ForEach(0..<count,id:\.self){ i in
                            RoundedRectangle(cornerRadius:1).fill(secondaryInk.opacity(0.23))
                                .overlay(alignment:.leading) {
                                    Rectangle().fill(low ? Color.orange:theme.downloadBar)
                                        .frame(width:max(0,pitch-2)*min(1,max(0,ratio*Double(count)-Double(i))))
                                }.clipShape(RoundedRectangle(cornerRadius:1))
                        }
                    }
                }.frame(height:10).help("校准时 "+sizeText(bal.initial)+"，已扣除 "+sizeText(bal.spent))
                Spacer(minLength:6)
                Text("仅扣除校准后的本机热点用量").font(.system(size:10.5)).foregroundStyle(secondaryInk).lineLimit(1).minimumScaleFactor(0.88)
            } else {
                Text(expired ? "新周期待校准":"尚未校准").font(.system(size:19,weight:.semibold))
                Spacer(minLength:4)
                Text("导入运营商截图或手动填写，按本机热点用量估算。").font(.system(size:11)).foregroundStyle(secondaryInk).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
}
enum Panel:Identifiable {case settings,balance,history,details,app(String)
    var id:String {switch self {case .details:return "details";case .balance:return "balance";case .settings:return "settings";case .history:return "history";case .app(let name):return "app"+name}}
}
private struct BalanceDial:View {
    @Environment(\.gaugeTheme) private var theme
    let balance:Balance
    let warning:Double
    var body:some View {
        let ratio=min(1,balance.left/max(1,balance.initial))
        let low=warning>0 && balance.left<=warning*GB
        let ink=low ? Color.orange:theme.downloadBar
        ZStack {
            Canvas {ctx,size in
                let center=CGPoint(x:size.width/2,y:size.height*0.645)
                let radius=min(size.width*0.46,size.height*0.615)
                func point(_ f:Double,_ r:CGFloat)->CGPoint {
                    let a=(148+244*f)*Double.pi/180
                    return CGPoint(x:center.x+r*CGFloat(Darwin.cos(a)),y:center.y+r*CGFloat(Darwin.sin(a)))
                }
                var arc=Path()
                arc.addArc(center:center,radius:radius-13,startAngle:.degrees(148),endAngle:.degrees(392),clockwise:false)
                ctx.stroke(arc,with:.color(secondaryInk.opacity(0.18)),lineWidth:0.6)
                for tick in 0...52 {
                    let fraction=Double(tick)/52
                    var mark=Path()
                    mark.move(to:point(fraction,radius-(tick%13==0 ? 10:6)))
                    mark.addLine(to:point(fraction,radius))
                    ctx.stroke(mark,with:.color(fraction<ratio || ratio==1 ? ink:secondaryInk.opacity(0.27)),style:StrokeStyle(lineWidth:tick%13==0 ? 2.1:1.5,lineCap:.round))
                }
                let here=point(ratio,radius-3)
                ctx.fill(Path(ellipseIn:CGRect(x:here.x-4.5,y:here.y-4.5,width:9,height:9)),with:.color(panelColor))
                ctx.fill(Path(ellipseIn:CGRect(x:here.x-2.9,y:here.y-2.9,width:5.8,height:5.8)),with:.color(ink))
            }
            VStack(spacing:2){
                MeterNumber(bytes:balance.left,size:23).frame(maxWidth:102)
                Text("估算剩余").font(.system(size:10.5)).foregroundStyle(secondaryInk)
            }.offset(y:12)
        }.frame(height:101).help("校准时 "+sizeText(balance.initial)+"，校准后本机热点已用 "+sizeText(balance.spent))
        .accessibilityElement(children:.ignore).accessibilityLabel("预计剩余"+sizeText(balance.left))
    }
}
private struct RailAction:View {
    @Environment(\.gaugeTheme) private var theme
    let title:String, icon:String
    var selected=false,live=false
    let action:()->Void
    @State private var hovering=false
    var body:some View {
        Button(action:action){
            HStack(spacing:9){
                Image(systemName:icon).font(.system(size:14,weight:.medium)).frame(width:19)
                Text(title).font(.system(size:13,weight:selected ? .semibold:.regular))
                Spacer()
                if live {Circle().fill(theme.downloadBar).frame(width:6,height:6).help("当前连接")}
            }.foregroundStyle(selected ? theme.accent:Color.primary.opacity(0.86))
            .padding(.horizontal,10).frame(height:34).contentShape(Rectangle())
            .background(selected ? theme.accent.opacity(0.11):Color.primary.opacity(hovering ? 0.06:0),in:RoundedRectangle(cornerRadius:7))
            .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(selected ? theme.accent.opacity(0.17):Color.clear,lineWidth:0.65))
        }.buttonStyle(.plain).onHover{hovering=$0}
        .accessibilityAddTraits(selected ? .isSelected:[])
    }
}
struct Dashboard:View {
    @AppStorage("FlowGauge.mainTheme") private var theme=GaugeTheme.champagne
    @AppStorage("FlowGauge.sidebar") private var sidebar=true
    @ObservedObject var m:Monitor
    private var scope:Scope {m.dashboardScope}
    @State var span:Span = .today
    @State var order:Order = .sum
    @State var panel:Panel?
    @State var filter=""
    @State var maxRows=4
    @State private var rowWidth:CGFloat=0
    @State private var samplePosition:Double?
    private var sampleIndex:Int? {
        guard let samplePosition,m.samples.count>1 else{return nil}
        return Int((samplePosition*Double(m.samples.count-1)).rounded())
    }
    @FocusState private var searching:Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabs
    private var timePicker:some View {
            HStack(spacing:1) {
                ForEach(Span.allCases){ t in
                    Button {span=t} label:{
                        Text(t.rawValue).font(.system(size:12,weight:span == t ? .semibold:.regular))
                            .foregroundStyle(span == t ? porcelain:secondaryInk)
                            .frame(width:t == .week || t == .month ? 59:48,height:24)
                            .background(span == t ? adaptive(0xFFFFFF,0x414146):Color.clear,in:RoundedRectangle(cornerRadius:5))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(t == span ? .isSelected:[])
                }
            }.padding(3).background(soft,in:RoundedRectangle(cornerRadius:8))
    }
    private var speedChart:some View {
            VStack(alignment:.leading,spacing:0){
                HStack(spacing:4) {
                    Text(sampleIndex==nil ? "实时网速":"采样网速").foregroundStyle(secondaryInk)
                    Spacer(minLength:0)
                    Text(m.live==nil ? "离线":sizeText(sampleIndex.map{m.samples[$0]} ?? m.speed.sum)+"/s").fontWeight(.semibold).monospacedDigit().foregroundStyle(theme.accent)
                }.font(.system(size:12)).frame(height:20)
                Spacer(minLength:3)
                if m.samples.count>1 && m.live != nil {
                    RateTrace(samples:m.samples,samplePosition:$samplePosition).frame(height:sidebar ? 57:51)
                } else {
                    Text(m.live==nil ? "等待网络连接":"正在采集网速…").font(.caption).foregroundStyle(secondaryInk).frame(maxWidth:.infinity).frame(height:sidebar ? 57:51)
                }
                Spacer(minLength:4)
                HStack {
                    Text(m.live?.rawValue ?? "离线")
                    Spacer()
                    if let index=sampleIndex {
                        Text("第 \(index+1) / \(m.samples.count) 次采样").monospacedDigit()
                    } else if m.live != nil && m.samples.count>1 {
                        Text("峰值 "+sizeText(m.samples.max() ?? 0)+"/s").monospacedDigit()
                    }
                }.font(.system(size:10.5)).foregroundStyle(secondaryInk)
            }.frame(minWidth:165,maxWidth:.infinity)
                .help("当前连接的实时收发速率，不随上方筛选变化")
    }
    private var layoutSwitch:some View {
        Button {sidebar.toggle()} label:{
            Image(systemName:"sidebar.left").font(.system(size:15,weight:.medium)).frame(width:18,height:24)
        }.buttonStyle(QuietButton()).foregroundStyle(secondaryInk)
            .help(sidebar ? "切换为横向布局":"切换为侧栏布局")
            .accessibilityLabel(sidebar ? "切换为横向布局":"切换为侧栏布局").keyboardShortcut("s",modifiers:[.control,.command])
    }
    private var rail:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:7){
                Image(systemName:"waveform.path.ecg").font(.system(size:17,weight:.semibold))
                    .foregroundStyle(theme.accent).frame(width:29,height:29)
                    .background(LinearGradient(colors:[theme.accent.opacity(0.17),theme.accent.opacity(0.045)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:8))
                    .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(theme.accent.opacity(0.32),lineWidth:0.7))
                Text("流量表").font(.system(size:17,weight:.bold))
                Spacer()
                layoutSwitch
            }.padding(.leading,8).padding(.trailing,2).frame(height:40)
            Text("网络范围").font(.system(size:11,weight:.medium)).foregroundStyle(secondaryInk).padding(.leading,10).padding(.top,18).padding(.bottom,6)
            VStack(spacing:3){
                ForEach(Scope.allCases){ s in
                    RailAction(title:s.rawValue,icon:s == .hot ? "personalhotspot":s == .other ? "wifi":"globe",selected:scope == s,live:m.live==s) {
                        m.dashboardOverride=s
                    }.help(s==m.live ? s.rawValue+" · 当前连接":s.rawValue)
                }
            }
            Rectangle().fill(line).frame(height:1).padding(.vertical,14).padding(.horizontal,8)
            VStack(spacing:3){
                RailAction(title:"每日明细",icon:"chart.bar.xaxis"){panel = .details}
                RailAction(title:"提醒记录",icon:"clock.arrow.circlepath"){panel = .history}
                RailAction(title:"预警设置",icon:"slider.horizontal.3"){panel = .settings}.keyboardShortcut(",",modifiers:.command)
            }
            Spacer(minLength:10)
            VStack(spacing:9) {
                HStack{
                    Text("通用流量").font(.system(size:12,weight:.semibold))
                    Spacer()
                    Button(m.ledger.activeBalance(m.currentDate)==nil ? "导入":"校准"){panel = .balance}
                        .font(.system(size:11.5,weight:.medium)).buttonStyle(.plain).foregroundStyle(theme.accent).help("导入运营商截图或手动输入")
                }
                if let balance=m.ledger.activeBalance(m.currentDate){
                    BalanceDial(balance:balance,warning:m.ledger.prefs.warning)
                    Text("仅扣除校准后本机热点用量").font(.system(size:10)).foregroundStyle(secondaryInk).lineLimit(1).minimumScaleFactor(0.9)
                } else {
                    Button {panel = .balance} label:{
                        VStack(spacing:8) {
                            Image(systemName:"photo.badge.plus").font(.system(size:23,weight:.light)).foregroundStyle(theme.accent)
                            Text(m.ledger.balance == nil ? "导入截图或手动填写":"新周期需重新校准").font(.system(size:11.5)).foregroundStyle(secondaryInk)
                        }.frame(maxWidth:.infinity).frame(height:86)
                            .background(theme.accent.opacity(0.06),in:RoundedRectangle(cornerRadius:8))
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal,9).padding(.bottom,18)
        }.padding(.horizontal,12).padding(.top,6).frame(width:178)
            .background(LinearGradient(colors:theme.sidebarColors,startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea())
            .overlay(alignment:.trailing){line.frame(width:0.7)}
    }
    private func workspace(_ b:Bucket,_ first:Date,_ last:Date,_ extra:Bytes)->some View {
        let range=dayKey(first)==dayKey(last) ? dayKey(first):String(dayKey(first).suffix(5))+" – "+String(dayKey(last).suffix(5))
        return HStack(spacing:0) {
            rail
            VStack(spacing:0) {
                HStack(alignment:.center) {
                    VStack(alignment:.leading,spacing:3) {
                        Text(scope.rawValue).font(.system(size:20,weight:.semibold)).foregroundStyle(porcelain)
                        Text(range).font(.system(size:11.5)).monospacedDigit().foregroundStyle(secondaryInk)
                    }
                    Spacer()
                    timePicker
                }.padding(.top,9).padding(.bottom,15)
                Rectangle().fill(line).frame(height:0.7)
                HStack(spacing:20) {
                    VStack(alignment:.leading,spacing:0){
                        HStack(spacing:7) {
                            Text((span == .today ? "今日":span.rawValue)+"用量").font(.system(size:12,weight:.medium))
                            if scope==m.ledger.prefs.scope && span == .today && m.ledger.prefs.daily>0 {
                                Text("·  上限 "+num(m.ledger.prefs.daily)+" GB").font(.system(size:11.5)).lineLimit(1)
                                    .foregroundStyle(b.total.sum>=m.ledger.prefs.daily*GB ? Color.orange:secondaryInk)
                            }
                        }.frame(height:19).foregroundStyle(secondaryInk)
                        Spacer(minLength:0)
                        MeterNumber(bytes:b.total.sum,size:42)
                        Spacer(minLength:0)
                        HStack(spacing:16){
                            traffic(b.total.rx,down:true)
                            traffic(b.total.tx,down:false)
                        }.lineLimit(1).minimumScaleFactor(0.85)
                    }.frame(width:193,alignment:.leading)
                    Rectangle().fill(line).frame(width:0.7)
                    speedChart
                }.frame(height:105).padding(.vertical,18)
                Rectangle().fill(line).frame(height:0.7)
                ranking(b,extra).padding(.top,5)
                footer(extra)
            }.padding(.horizontal,20).padding(.bottom,2)
        }
    }
    private var masthead:some View {
        HStack(spacing:9) {
            Image(systemName:"waveform.path.ecg").font(.system(size:22,weight:.semibold)).foregroundStyle(theme.accent)
            Text("流量表").font(.system(size:20,weight:.bold))
            layoutSwitch
            Rectangle().fill(line).frame(width:1,height:15).padding(.horizontal,4)
            Circle().fill(m.live==nil ? secondaryInk:theme.downloadBar).frame(width:6,height:6)
            Text(m.live.map{"已连接"+$0.rawValue} ?? "当前离线").font(.system(size:12)).foregroundStyle(secondaryInk)
            Spacer()
            Button {panel = .history} label:{Label("提醒记录",systemImage:"clock.arrow.circlepath")}
                .buttonStyle(QuietButton()).foregroundStyle(secondaryInk)
            Button {panel = .settings} label:{Label("预警设置",systemImage:"slider.horizontal.3")}
                .buttonStyle(QuietButton()).foregroundStyle(theme.accent)
                .background(theme.accent.opacity(0.11),in:RoundedRectangle(cornerRadius:7))
                .keyboardShortcut(",",modifiers:.command)
        }.font(.system(size:12,weight:.medium)).frame(height:34)
    }
    private var controls:some View {
        HStack(spacing:0) {
            ForEach(Scope.allCases){ s in
                Button {
                    withAnimation(reduceMotion ? nil:.easeOut(duration:0.18)){m.dashboardOverride=s}
                } label:{
                    HStack(spacing:5) {
                        Image(systemName:s == .hot ? "personalhotspot":s == .other ? "wifi":"globe")
                        Text(s.rawValue)
                    }.font(.system(size:12.5,weight:scope == s ? .semibold:.regular))
                        .foregroundStyle(scope == s ? theme.accent:secondaryInk)
                        .frame(height:36).contentShape(Rectangle())
                        .overlay(alignment:.bottom){if s==scope {Capsule().fill(theme.accent).frame(height:2).matchedGeometryEffect(id:"network",in:tabs)}}
                }.buttonStyle(.plain).accessibilityAddTraits(s == scope ? .isSelected:[]).padding(.trailing,18)
            }
            Spacer(minLength:0)
            timePicker
        }.frame(height:36)
    }
    private func summary(_ b:Bucket,_ first:Date,_ last:Date)->some View {
        let range=dayKey(first)==dayKey(last) ? dayKey(first) : String(dayKey(first).suffix(5))+" – "+String(dayKey(last).suffix(5))
        let name=span == .today ? "今日":span.rawValue
        return HStack(spacing:17) {
            VStack(alignment:.leading,spacing:0) {
                HStack(spacing:3) {
                    Text(name+"用量").foregroundStyle(secondaryInk).help(scope.rawValue+" · "+range)
                    Spacer(minLength:0)
                    Button {panel = .details} label:{
                        HStack(spacing:3){Text("每日明细");Image(systemName:"chevron.right").font(.system(size:9,weight:.semibold))}
                    }.buttonStyle(.plain).foregroundStyle(theme.accent)
                }.font(.system(size:12,weight:.medium)).frame(height:20)
                Spacer(minLength:0)
                HStack(alignment:.firstTextBaseline,spacing:7){
                    MeterNumber(bytes:b.total.sum,size:36).layoutPriority(1)
                    if scope==m.ledger.prefs.scope && span == .today && m.ledger.prefs.daily>0 {
                        let limit=m.ledger.prefs.daily
                        Text("/ "+num(limit)+" GB").font(.system(size:13,weight:.medium)).monospacedDigit()
                            .foregroundStyle(b.total.sum>=limit*GB ? Color.orange:secondaryInk).lineLimit(1).minimumScaleFactor(0.7)
                            .help("每日提醒上限 "+num(limit)+" GB")
                    }
                }
                Spacer(minLength:0)
                HStack(spacing:14) {
                    traffic(b.total.rx,down:true)
                    traffic(b.total.tx,down:false)
                }.lineLimit(1).minimumScaleFactor(0.84)
            }.frame(minWidth:184,maxWidth:.infinity,alignment:.leading)
            Rectangle().fill(line).frame(width:1)
            speedChart
            Rectangle().fill(line).frame(width:1)
            BalanceMeter(balance:m.ledger.activeBalance(m.currentDate),expired:m.ledger.balance != nil,warning:m.ledger.prefs.warning,calibrate:{panel = .balance})
                .frame(minWidth:175,maxWidth:.infinity)
        }.padding(.horizontal,19).padding(.vertical,16).frame(height:139)
        .background(panelColor,in:RoundedRectangle(cornerRadius:13,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:13,style:.continuous).strokeBorder(line,lineWidth:0.7))
    }
    private func traffic(_ value:Double,down:Bool)->some View {
        HStack(spacing:4){
            Image(systemName:down ? "arrow.down":"arrow.up").font(.system(size:12,weight:.semibold))
            Text(sizeText(value)).font(.system(size:12,weight:.medium)).monospacedDigit()
        }.foregroundStyle(down ? theme.accent:theme.upload).accessibilityLabel((down ? "下载":"上传")+sizeText(value))
    }
    private func listTools(_ count:Int,_ matches:Int)->some View {
        HStack(spacing:9) {
            Text("应用排行").font(.system(size:16,weight:.semibold))
            Text(filter.isEmpty ? "\(count)":"\(matches) / \(count)").font(.system(size:12,weight:.medium)).foregroundStyle(secondaryInk).monospacedDigit()
            Spacer()
            Menu {
                Picker("主窗口配色",selection:$theme){
                    ForEach(GaugeTheme.allCases,id:\.self){t in Text(t.rawValue).tag(t)}
                }.pickerStyle(.inline)
            } label:{
                Image(systemName:"paintpalette").font(.system(size:14)).foregroundStyle(theme.accent).frame(width:24,height:26)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help("主窗口配色 · "+theme.rawValue).accessibilityLabel("主窗口配色")
            HStack(spacing:6){
                Image(systemName:"magnifyingglass").foregroundStyle(secondaryInk)
                TextField("搜索应用",text:$filter).textFieldStyle(.plain).focused($searching)
                    .accessibilityLabel("搜索应用").onExitCommand{filter="";searching=false}
                if !filter.isEmpty {
                    Button{filter=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(secondaryInk)}.buttonStyle(.plain).accessibilityLabel("清空搜索")
                }
            }.font(.system(size:12)).padding(.horizontal,9).frame(width:164,height:27)
                .background(panelColor,in:RoundedRectangle(cornerRadius:7))
                .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(searching ? theme.accent:line,lineWidth:1))
                .background(Button("搜索应用"){searching=true}.keyboardShortcut("f",modifiers:.command).frame(width:0,height:0).opacity(0).accessibilityHidden(true))
        }.frame(height:sidebar ? 47:43)
    }
    private func column(_ value:Order,_ title:String)->some View {
        Button {order=value} label:{
            HStack(spacing:4){
                if order==value {Image(systemName:"arrow.down").font(.system(size:10,weight:.bold))}
                if value != .sum {Circle().fill(value == .rx ? theme.downloadBar:theme.uploadBar).frame(width:6,height:6)}
                Text(title)
            }.frame(width:sidebar ? 70:77,height:26,alignment:.trailing).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(order == value ? Color.primary:secondaryInk)
            .help("按"+title+"从高到低排列").accessibilityAddTraits(order == value ? .isSelected:[])
    }
    private var columns:some View {
        HStack(spacing:sidebar ? 7:12) {
            Text("应用").padding(.leading,31).frame(maxWidth:.infinity,alignment:.leading)
            Text(sidebar ? "占比":"收发分布 / 总量占比").frame(width:sidebar ? 45:146,alignment:sidebar ? .trailing:.leading)
                .help("条长按最高用量应用缩放，百分比为该应用占所选网络总用量的比例")
            column(.rx,"下载");column(.tx,"上传");column(.sum,"合计")
            Text("预警").frame(width:sidebar ? 28:34)
        }.font(.system(size:11,weight:.medium)).foregroundStyle(secondaryInk)
            .padding(.leading,6).padding(.trailing,13).frame(height:29)
            .background(panelColor,in:RoundedRectangle(cornerRadius:6))
    }
    private func row(_ name:String,_ n:Bytes,_ rank:Int,_ peak:Double,_ total:Double)->some View {
        AppRow(sidebar:sidebar,name:name,n:n,index:rank,path:m.ledger.paths[name],peak:peak,total:total,
               custom:m.ledger.prefs.custom[name] != nil,order:order,open:{panel = .app(name)})
    }
    private func ranking(_ b:Bucket,_ extra:Bytes)->some View {
        let rows=ranked(b.apps,order).filter{filter.isEmpty || $0.key.localizedCaseInsensitiveContains(filter)}
        let peak=max(1,b.apps.values.map(\.sum).max() ?? 1)
        let rest=b.total-b.apps.values.reduce(Bytes(),+)-extra
        return VStack(spacing:0) {
            listTools(b.apps.count,rows.count)
            columns.frame(width:rowWidth>0 ? rowWidth:nil).frame(maxWidth:.infinity,alignment:.leading)
                .background(panelColor,in:RoundedRectangle(cornerRadius:6))
            ScrollView {
                LazyVStack(spacing:0) {
                    if rows.isEmpty {
                        VStack(spacing:7){
                            Image(systemName:filter.isEmpty ? "chart.bar":"magnifyingglass").font(.system(size:21))
                            Text(filter.isEmpty ? "这个时段暂无应用记录":"没有找到匹配的应用")
                            if !filter.isEmpty {Button("清空搜索"){filter=""}.buttonStyle(.plain).foregroundStyle(theme.accent)}
                        }.foregroundStyle(secondaryInk).frame(maxWidth:.infinity).padding(.vertical,32)
                    }
                    ForEach(Array(rows.prefix(maxRows).enumerated()),id:\.element.key){i,entry in
                        row(entry.key,entry.value,i+1,peak,b.total.sum)
                    }
                    if rows.count>maxRows {
                        Button("再显示 \(min(12,rows.count-maxRows)) 个应用"){maxRows+=30}.buttonStyle(.plain).foregroundStyle(theme.accent).padding(12)
                    }
                    if extra.sum>0 && filter.isEmpty {
                        row("系统补计",extra,0,peak,b.total.sum).help("启动前或短暂断连期间可核实的流量，已计入总量。")
                    }
                    if rest.sum>0 && filter.isEmpty {
                        row("未归属及网络开销",rest,0,peak,b.total.sum).help("包括协议开销和无法可靠分配给应用的短连接。")
                    }
                }.frame(maxWidth:.infinity)
                 .onGeometryChange(for:CGFloat.self){$0.size.width} action:{rowWidth=$0}
            }.id(scope.rawValue+span.rawValue+order.rawValue+filter)
        }
    }
    private func footer(_ extra:Bytes)->some View {
        HStack(spacing:6) {
            Image(systemName:m.problem.isEmpty ? "info.circle":"exclamationmark.triangle")
            Text(m.problem.isEmpty ? "应用用量自 "+m.ledger.start.formatted(.dateTime.month().day().hour().minute())+" 起估算"+(extra.sum>0 ? "  ·  含系统补计 "+sizeText(extra.sum):"  ·  含局域网传输"):m.problem)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength:6)
            Button {panel = .settings} label:{Label("提醒范围 · 手机热点",systemImage:"bell")}.buttonStyle(.plain)
            Rectangle().fill(line).frame(width:1,height:11).padding(.horizontal,5)
            Button("退出"){NSApp.terminate(nil)}.buttonStyle(.plain).help("退出后停止统计。关闭窗口可保留菜单栏监控。")
        }.font(.system(size:10.5)).foregroundStyle(m.problem.isEmpty ? secondaryInk:Color.orange)
            .frame(height:35).overlay(alignment:.top){line.frame(height:0.7)}
    }
    var body:some View {
        let b=m.ledger.bucket(scope,span,m.currentDate)
        let (first,last)=m.ledger.bounds(span,m.currentDate)
        let extra=b.recovered ?? Bytes()
        Group {
        if sidebar {workspace(b,first,last,extra)} else {
        VStack(spacing:0) {
            masthead.padding(.top,7)
            controls.padding(.top,10).padding(.bottom,12)
            summary(b,first,last)
            ranking(b,extra).padding(.top,10)
            footer(extra)
        }.padding(.horizontal,22).padding(.bottom,2)
        }
        }.frame(minWidth:730,idealWidth:820,minHeight:500,idealHeight:530)
        .background(LinearGradient(colors:theme.backgroundColors,startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea())
        .environment(\.gaugeTheme,theme)
        .onAppear{DispatchQueue.main.async{searching=false}}
        .onChange(of:scope){maxRows=4}
        .onChange(of:span){maxRows=4}
        .sheet(item:$panel){item in
            Group {switch item {
            case .balance:SettingsView(m:m,focusBalance:true)
            case .settings:SettingsView(m:m)
            case .details:DailyDetails(m:m,scope:scope,span:span)
            case .history:History(m:m)
            case .app(let name):AppLimit(m:m,name:name)
            }}.environment(\.gaugeTheme,theme)
        }
    }
}
private struct AppRow:View {
    @Environment(\.gaugeTheme) private var theme
    let sidebar:Bool
    let name:String,n:Bytes,index:Int,path:String?,peak:Double,total:Double,custom:Bool,order:Order,open:()->Void
    @State private var hover=false
    private var percentage:String {
        guard n.sum>0,total>0 else{return "0%"}
        let share=100*n.sum/total
        return share<0.1 ? "<0.1%":String(format:"%.1f%%",share)
    }
    private var splitBar:some View {
        GeometryReader {g in
                let length=g.size.width*min(1,n.sum/peak)
                let rx=n.sum>0 ? length*n.rx/n.sum:0
                ZStack(alignment:.leading) {
                    Capsule().fill(soft)
                    HStack(spacing:0) {
                        Rectangle().fill(theme.downloadBar).frame(width:rx)
                        Rectangle().fill(theme.uploadBar).frame(width:max(0,length-rx))
                    }.clipShape(Capsule())
                }
            }.frame(height:sidebar ? 3:5).opacity(index==0 ? 0:1)
    }
    private var distribution:some View {
        HStack(spacing:7) {
            if !sidebar {splitBar}
            Text(percentage).font(.system(size:11)).foregroundStyle(secondaryInk).frame(width:45,alignment:.trailing)
        }.frame(width:sidebar ? 45:146).help("占所选总量 "+percentage+"，下载 "+sizeText(n.rx)+"，上传 "+sizeText(n.tx))
    }
    private func amount(_ o:Order)->some View {
        Text(sizeText(o.value(n))).font(.system(size:12.5,weight:o == order ? .semibold:.regular))
            .foregroundStyle(o == order ? Color.primary:secondaryInk).lineLimit(1).minimumScaleFactor(0.8)
            .frame(width:sidebar ? 70:77,alignment:.trailing)
    }
    var body:some View {
        HStack(spacing:sidebar ? 7:12) {
            HStack(spacing:9) {
                Text(index>0 ? String(index):"–").foregroundStyle(secondaryInk).font(.system(size:11)).frame(width:22)
                if let path {
                    Image(nsImage:NSWorkspace.shared.icon(forFile:path)).resizable().frame(width:27,height:27)
                } else {Image(systemName:index>0 ? "app.dashed":"circle.dotted").foregroundStyle(secondaryInk).font(.title2).frame(width:27)}
                VStack(alignment:.leading,spacing:5) {
                    Text(name).font(.system(size:13,weight:.medium)).lineLimit(1).minimumScaleFactor(0.87).truncationMode(.middle).help(name)
                    if sidebar && index>0 {splitBar.frame(maxWidth:210)}
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
            distribution
            amount(.rx);amount(.tx);amount(.sum)
            if index>0 {
                Button(action:open){
                    Image(systemName:custom ? "bell.fill":"bell").font(.system(size:13))
                        .foregroundStyle(custom || hover ? theme.accent:secondaryInk)
                        .frame(width:sidebar ? 28:34,height:29).contentShape(Rectangle())
                }.buttonStyle(.plain).help("为"+name+"自定义每日提醒").accessibilityLabel("设置"+name+"的提醒")
            } else {Color.clear.frame(width:sidebar ? 28:34,height:1)}
        }.monospacedDigit().padding(.leading,6).padding(.trailing,13).frame(height:sidebar ? 48:44)
            .background(hover ? theme.accent.opacity(0.07):Color.clear,in:RoundedRectangle(cornerRadius:6))
            .overlay(alignment:.bottom){line.opacity(0.7).frame(height:0.5).padding(.leading,37)}
            .onHover{hover=$0}
    }
}
struct BarPreview:View {
    let ledger:Ledger, prefs:Prefs, limit:Double, current:Scope
    var body:some View {
        let gauge:MenuGauge = {
            var p=prefs;p.daily=limit
            return BarUsage(ledger,p,current:current).gauge
        }()
        HStack {
            Text("实际大小预览").foregroundStyle(.secondary)
            Spacer()
            if let readout=gauge.readout {
                ForEach([true,false],id:\.self){dark in
                    Image(nsImage:readout.image(dark:dark,preview:true))
                        .frame(minWidth:52,minHeight:28).padding(.horizontal,7)
                        .background(Color(white:dark ? 0.075:0.96),in:RoundedRectangle(cornerRadius:6))
                        .accessibilityLabel((dark ? "深色":"浅色")+prefs.layout.label)
                }
            } else if gauge.digital {
                Image(nsImage:DigitalReadout(gauge:gauge).preview)
            } else {
                if let ring=gauge.ring {Image(nsImage:ring)}
                Text(gauge.text).font(.system(size:10)).monospacedDigit()
            }
        }.frame(minHeight:24)
    }
}
private struct SheetHeader:View {
    @Environment(\.gaugeTheme) private var theme
    let title:String
    let subtitle:String
    let icon:String
    let actionTitle:String?
    let action:()->Void
    var body:some View {
        HStack(spacing:12) {
            ZStack {
                RoundedRectangle(cornerRadius:10).fill(theme.accent.opacity(0.14))
                Image(systemName:icon).font(.system(size:16,weight:.semibold)).foregroundStyle(theme.accent)
            }.frame(width:34,height:34)
            VStack(alignment:.leading,spacing:2) {
                Text(title).font(.system(size:19,weight:.semibold))
                Text(subtitle).font(.system(size:11)).foregroundStyle(secondaryInk)
            }
            Spacer(minLength:12)
            if let actionTitle {
                Button(actionTitle,action:action).buttonStyle(.borderedProminent).tint(theme.accent).controlSize(.regular)
            }
        }
        .padding(.horizontal,20).padding(.top,17).padding(.bottom,14)
        .background(theme.accent.opacity(0.045))
        .overlay(alignment:.bottom) {Rectangle().fill(theme.accent.opacity(0.16)).frame(height:1)}
    }
}
struct SettingsView:View {
    @Environment(\.gaugeTheme) private var theme
    @ObservedObject var m:Monitor
    @Environment(\.dismiss) var dismiss
    @State var prefs:Prefs
    @State var daily:String
    @State var monthly:String
    @State var single:String
    @State var warning:String
    @State var balance=""
    @State var clear=false
    @State var login=SMAppService.mainApp.status == .enabled
    @State var loginError=""
    let focusBalance:Bool
    init(m:Monitor,focusBalance:Bool=false) {
        self.focusBalance=focusBalance
        self.m=m
        let p=m.ledger.prefs
        _prefs=State(initialValue:p);_daily=State(initialValue:num(p.daily));_monthly=State(initialValue:num(p.monthly))
        _single=State(initialValue:num(p.single));_warning=State(initialValue:num(p.warning))
    }
    func field(_ title:String,_ text:Binding<String>,_ unit:String)->some View {
        HStack(spacing:10) {Text(title);Spacer();TextField("",text:text).labelsHidden().accessibilityLabel(title).textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).frame(width:95);Text(unit).foregroundStyle(secondaryInk).frame(width:29,alignment:.leading)}
    }
    var body:some View {
        VStack(spacing:0) {
            SheetHeader(title:focusBalance ? "校准通用流量余额":"预警设置",
                        subtitle:focusBalance ? "导入运营商截图，或手动填写剩余通用流量":"设置额度、提醒时机和菜单栏显示方式",
                        icon:focusBalance ? "chart.pie.fill":"slider.horizontal.3",
                        actionTitle:focusBalance ? nil:"测试提醒",
                        action:{m.alert(["测试成功 · 达到设定用量时会在桌面弹出提醒。"])})
            Form {
                if !focusBalance {
                Section {
                    HStack(spacing:10) {
                        Image(systemName:"personalhotspot").foregroundStyle(theme.accent).frame(width:18)
                        Text("提醒范围")
                        Spacer()
                        Text("仅手机热点").foregroundStyle(secondaryInk)
                    }.help("普通网络用量不会触发套餐提醒")
                    field("每天总量",$daily,"GB")
                    field("每个账单周期总量",$monthly,"GB")
                    VStack(alignment:.leading,spacing:5) {
                        field("单个应用每日上限",$single,"MB")
                        Text("默认应用上限。填 0 表示不设限，单独调整请点应用排行右侧的铃铛。")
                            .font(.caption).foregroundStyle(secondaryInk).fixedSize(horizontal:false,vertical:true)
                    }
                    Picker("提前提醒",selection:$prefs.early){
                        Text("只在达到上限时提醒").tag(0)
                        ForEach([50,60,70,75,80,85,90,95],id:\.self){Text("\($0)% 和 100%").tag($0)}
                    }
                } header:{Text("用量上限")} footer:{Text("每天总量限制所有应用合计，单个应用每日上限单独限制每个应用。任意数值填 0 都表示不设限，提醒不会断网。")}
                }
                Section {
                    ReadBalance(text:$balance,closeClear:$clear).id("import")
                    field("当前通用流量余额",$balance,"GB")
                    if let b=m.ledger.balance {
                        Text("上次校准  "+b.at.formatted(date:.abbreviated,time:.shortened)+"  ·  "+sizeText(b.initial)).font(.caption).foregroundStyle(.secondary)
                        Toggle("清除校准记录",isOn:$clear)
                    }
                    field("估算余额低于此值时提醒",$warning,"GB")
                    Picker("每月重置日",selection:$prefs.reset){ForEach(1...31,id:\.self){Text("\($0) 日").tag($0)}}
                } header:{Text("手机套餐")} footer:{Text("余额留空保留原记录。仅扣除校准后本机热点用量，无法获知手机或其他设备消耗。新周期需重新校准。")}
                if !focusBalance {
                Section {
                    Picker("统计范围",selection:$prefs.barScope) {
                        Text("跟随当前网络").tag(nil as Scope?)
                        ForEach(Scope.allCases){Text($0.rawValue).tag(Optional($0))}
                    }
                    Picker("显示布局",selection:Binding(get:{prefs.layout},set:{prefs.barLayout=$0})){ForEach(BarLayout.allCases,id:\.self){Text($0.label).tag($0)}}
                    Toggle(prefs.layout == .today && prefs.singleStyle == "metric" ? "在下方显示 TODAY":"显示周期标签",isOn:Binding(get:{!(prefs.compactBar ?? true)},set:{prefs.compactBar = !$0}))
                    if prefs.layout == .today {
                        Picker("今日样式",selection:Binding(get:{prefs.singleStyle},set:{prefs.showGauge=($0 != "plain");prefs.barStyle=$0})){Text("标准数字").tag("metric");Text("圆体数字").tag("plain");Text("数码刻度").tag("digital");Text("进度圆环").tag("ring")}
                        if prefs.singleStyle == "metric" {Toggle("显示收发箭头",isOn:Binding(get:{prefs.barArrows ?? true},set:{prefs.barArrows=$0}))}
                        if prefs.usesProgress && (prefs.menuScope(on:m.currentScope) != prefs.scope || (valid(daily) ?? 0)==0) {Text("每日进度仅在显示手机热点用量且已设置每日上限时可用。").font(.caption).foregroundStyle(.secondary)}
                    }
                    if !prefs.usesProgress || prefs.menuScope(on:m.currentScope) != prefs.scope || (valid(daily) ?? 0)==0 {
                        Picker("字号（磅）",selection:Binding(get:{prefs.textSize},set:{prefs.barTextSize=$0})){ForEach(BarTextSize.allCases,id:\.self){size in Text(num(Double(size.points(paired:prefs.layout.paired)))).tag(size)}}.pickerStyle(.segmented)
                        Picker("数字配色",selection:Binding(get:{prefs.palette},set:{prefs.barPalette=$0})){ForEach(BarPalette.allCases,id:\.self){Text($0.label).tag($0)}}.pickerStyle(.segmented)
                    }
                    BarPreview(ledger:m.ledger,prefs:prefs,limit:valid(daily) ?? 0,current:m.currentScope)
                } header:{Text("菜单栏")} footer:{Text("本周从周一开始，本月从 1 日开始。只统计本机有记录的用量。")}
                Section {
                    Picker("当前网络识别",selection:$prefs.trackMode){Text("自动识别").tag(0);Text("始终当作手机热点").tag(1);Text("始终当作普通网络").tag(2)}
                    Toggle("登录时启动",isOn:$login)
                    if !loginError.isEmpty {Text(loginError).foregroundStyle(.orange)}
                } footer:{Text("自动识别依据 iPhone 热点网段和系统的计费网络标记。手动模式会保持到再次修改。")}
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(dashboardBackground)
            .listRowBackground(panelColor.opacity(0.78))
            .listRowSeparatorTint(line)
            Divider().overlay(theme.accent.opacity(0.16))
            HStack(spacing:10) {
                let ok=[daily,monthly,single,warning].allSatisfy{valid($0) != nil} && (balance.isEmpty || valid(balance) != nil)
                if !ok {Label("请输入有效的非负数字",systemImage:"exclamationmark.triangle.fill").font(.caption).foregroundStyle(.red)}
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("保存"){
                    loginError=""
                    if login != (SMAppService.mainApp.status == .enabled) {do {if login {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()}} catch {loginError="未能修改登录项，已保留其他设置。";login=SMAppService.mainApp.status == .enabled}}
                    prefs.daily=valid(daily) ?? 0;prefs.monthly=valid(monthly) ?? 0;prefs.single=valid(single) ?? 0;prefs.warning=valid(warning) ?? 0
                    m.apply(prefs,balanceGB:clear ? nil:valid(balance),clear:clear)
                    if loginError.isEmpty {dismiss()} else {loginError+=" 再次保存即可关闭。";login=SMAppService.mainApp.status == .enabled}
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(theme.accent).disabled(!ok)
            }.padding(.horizontal,18).padding(.vertical,13).background(panelColor.opacity(0.88))
        }.frame(width:560,height:focusBalance ? 525:min(650,(NSScreen.main?.visibleFrame.height ?? 720)-90)).tint(theme.accent)
    }
}
struct AppLimit:View {
    @ObservedObject var m:Monitor
    let name:String
    @Environment(\.dismiss) var dismiss
    @State var limit:String
    init(m:Monitor,name:String){self.m=m;self.name=name;_limit=State(initialValue:num(m.ledger.prefs.custom[name] ?? m.ledger.prefs.single))}
    var body:some View {
        VStack(alignment:.leading,spacing:15){
            VStack(alignment:.leading,spacing:4) {
                Text("设置应用每日上限").font(.title3.bold())
                Text(name).font(.system(size:12,weight:.medium)).foregroundStyle(.secondary)
            }
            HStack{Text("每日上限");Spacer();TextField("0 = 不设限",text:$limit).frame(width:112).textFieldStyle(.roundedBorder);Text("MB")}
            Text("只统计手机热点的上传与下载合计。填 0 表示此应用不设限，恢复默认会使用全局的 "+num(m.ledger.prefs.single)+" MB。").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Button("恢复默认"){var p=m.ledger.prefs;p.custom.removeValue(forKey:name);m.apply(p,balanceGB:nil);dismiss()}
                Spacer();Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("保存"){var p=m.ledger.prefs;p.custom[name]=valid(limit);m.apply(p,balanceGB:nil);dismiss()}.keyboardShortcut(.defaultAction).disabled(valid(limit)==nil)
            }
        }.padding(24).frame(width:420)
    }
}
struct History:View {
    @Environment(\.gaugeTheme) private var theme
    @ObservedObject var m:Monitor
    @Environment(\.dismiss) var dismiss
    var body:some View {
        VStack(spacing:0) {
            SheetHeader(title:"提醒记录",subtitle:m.ledger.alerts.isEmpty ? "达到额度时会在这里留下记录":"按时间倒序查看最近的提醒",icon:"bell.badge.fill",actionTitle:"完成",action:{dismiss()})
            HStack(spacing:8) {
                Image(systemName:"waveform.path.ecg").foregroundStyle(theme.accent)
                Text(m.ledger.alerts.isEmpty ? "还没有提醒记录":"已记录 \(m.ledger.alerts.count) 条提醒").font(.system(size:12,weight:.medium))
                Spacer()
                if !m.ledger.alerts.isEmpty {Text("最近优先").font(.caption).foregroundStyle(secondaryInk)}
            }.padding(.horizontal,20).padding(.vertical,12).background(theme.accent.opacity(0.045))
            if m.ledger.alerts.isEmpty {
                VStack(spacing:10) {
                    ZStack {Circle().fill(theme.accent.opacity(0.12));Image(systemName:"bell.slash").font(.system(size:22,weight:.medium)).foregroundStyle(theme.accent)}.frame(width:56,height:56)
                    Text("暂时没有提醒").font(.system(size:15,weight:.semibold))
                    Text("达到每日、账单周期或单应用上限后，记录会显示在这里。").font(.system(size:11)).foregroundStyle(secondaryInk).multilineTextAlignment(.center)
                }.frame(maxWidth:.infinity,maxHeight:.infinity).padding(28)
            } else {
                ScrollView {
                    LazyVStack(spacing:0) {
                        ForEach(m.ledger.alerts) { item in
                            HStack(alignment:.top,spacing:12) {
                                RoundedRectangle(cornerRadius:2).fill(theme.accent).frame(width:3,height:40)
                                VStack(alignment:.leading,spacing:5) {
                                    Text(item.at.formatted(date:.abbreviated,time:.shortened)).font(.system(size:10,weight:.medium)).foregroundStyle(theme.accent)
                                    Text(item.message).font(.system(size:13,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                                }
                                Spacer(minLength:6)
                                Image(systemName:"chevron.right").font(.system(size:10,weight:.semibold)).foregroundStyle(secondaryInk.opacity(0.7)).padding(.top,4)
                            }.padding(.horizontal,20).padding(.vertical,12)
                            Divider().padding(.leading,35).opacity(0.45)
                        }
                    }
                }.background(panelColor.opacity(0.42))
            }
        }.frame(width:540,height:420).background(dashboardBackground).tint(theme.accent)
    }
}
struct DailyDetails:View {
    @Environment(\.gaugeTheme) private var theme
    @ObservedObject var m:Monitor
    let scope:Scope,span:Span
    @Environment(\.dismiss) var dismiss
    var days:[Date] {
        let (start,end)=m.ledger.bounds(span,m.currentDate)
        let cal=Calendar.current
        let a=cal.startOfDay(for:start), b=cal.startOfDay(for:end)
        let count=max(0,cal.dateComponents([.day],from:a,to:b).day ?? 0)
        return (0...count).compactMap{cal.date(byAdding:.day,value: -$0,to:b)}
    }
    var body:some View {
        let rows=days.map{($0,m.ledger.bucket(scope,.today,$0).total)}
        let peak=max(1,rows.map{$0.1.sum}.max() ?? 1)
        let total=rows.reduce(0){$0+$1.1.sum}
        let recorded=rows.filter{m.ledger.hot[dayKey($0.0)] != nil || m.ledger.other[dayKey($0.0)] != nil}.count
        VStack(spacing:0) {
            SheetHeader(title:span.rawValue+" · "+scope.rawValue,subtitle:"按自然日拆分下载、上传与合计用量",icon:"chart.bar.xaxis",actionTitle:"完成",action:{dismiss()})
            HStack(spacing:10) {
                SummaryPill(icon:"calendar",label:"记录天数",value:"\(recorded) 天")
                SummaryPill(icon:"arrow.down",label:"区间合计",value:sizeText(total))
                Spacer()
            }.padding(.horizontal,20).padding(.vertical,13)
            Text("横条以区间内用量最高的一天为基准，帮助你快速定位流量峰值。").font(.system(size:11)).foregroundStyle(secondaryInk).padding(.horizontal,20).padding(.bottom,12)
            HStack(spacing:10) {
                Text("日期").frame(width:55,alignment:.leading)
                Text("用量走势").frame(maxWidth:.infinity,alignment:.leading)
                Text("下载").frame(width:78,alignment:.trailing)
                Text("上传").frame(width:78,alignment:.trailing)
                Text("合计").frame(width:78,alignment:.trailing)
            }.font(.system(size:10,weight:.medium)).foregroundStyle(secondaryInk).padding(.horizontal,20).padding(.vertical,8).background(theme.accent.opacity(0.07))
            ScrollView {
                LazyVStack(spacing:0) {
                    ForEach(rows,id:\.0) { row in
                        let key=dayKey(row.0)
                        let known=(m.ledger.hot[key] != nil || m.ledger.other[key] != nil)
                        HStack(spacing:10) {
                            Text(String(key.suffix(5))).font(.system(size:12,weight:.medium,design:.rounded)).frame(width:55,alignment:.leading)
                            GeometryReader { geo in
                                ZStack(alignment:.leading) {
                                    Capsule().fill(line.opacity(0.75))
                                    Capsule().fill(LinearGradient(colors:[theme.downloadBar,theme.accent],startPoint:.leading,endPoint:.trailing)).frame(width:max(5,geo.size.width*row.1.sum/peak))
                                }
                            }.frame(height:7)
                            if known {
                                Text(sizeText(row.1.rx)).frame(width:78,alignment:.trailing)
                                Text(sizeText(row.1.tx)).frame(width:78,alignment:.trailing)
                                Text(sizeText(row.1.sum)).fontWeight(.semibold).frame(width:78,alignment:.trailing)
                            } else {
                                Text("未记录").foregroundStyle(secondaryInk).frame(width:244,alignment:.trailing)
                            }
                        }.font(.system(size:11.5,design:.rounded)).monospacedDigit().padding(.horizontal,20).padding(.vertical,10)
                        Divider().padding(.leading,20).opacity(0.4)
                    }
                }
            }.background(panelColor.opacity(0.36))
            Text("本机从 "+m.ledger.start.formatted(.dateTime.month().day().hour().minute())+" 开始按应用统计，总量包含可核实的系统补计。").font(.caption).foregroundStyle(secondaryInk).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,20).padding(.vertical,12)
        }.frame(width:595,height:450).background(dashboardBackground).tint(theme.accent)
    }
}
private struct SummaryPill:View {
    @Environment(\.gaugeTheme) private var theme
    let icon:String,label:String,value:String
    var body:some View {
        HStack(spacing:7) {Image(systemName:icon).font(.system(size:11,weight:.semibold)).foregroundStyle(theme.accent);VStack(alignment:.leading,spacing:1){Text(label).font(.system(size:9)).foregroundStyle(secondaryInk);Text(value).font(.system(size:12,weight:.semibold)).monospacedDigit()}}
        .padding(.horizontal,10).padding(.vertical,7).background(theme.accent.opacity(0.08),in:RoundedRectangle(cornerRadius:8))
    }
}
