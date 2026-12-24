import SwiftUI
import AppKit
import ServiceManagement
private let accent=Color(red:0.025,green:0.47,blue:0.48)
private let teal=Color(red:0.32,green:0.92,blue:0.81)
private let navy=Color(red:0.055,green:0.16,blue:0.21)
private let card=Color(nsColor:.controlBackgroundColor)
private let line=Color.primary.opacity(0.08)
func valid(_ s:String)->Double? {
    guard let d=Double(s.trimmingCharacters(in:.whitespacesAndNewlines).replacingOccurrences(of:",",with:".")), d.isFinite,d>=0,d<=10000000 else{return nil}
    return d
}
struct Spark:View {
    var data:[Double]
    var body:some View {
        Canvas {context,size in
            guard data.count>1 else{return}
            let peak=max(1,data.max() ?? 0)
            var path=Path()
            for (i,v) in data.enumerated(){
                let p=CGPoint(x:CGFloat(i)*size.width/CGFloat(data.count-1),y:size.height*(1-0.9*sqrt(v/peak)))
                if i==0 {path.move(to:p)} else {path.addLine(to:p)}
            }
            context.stroke(path,with:.color(teal.opacity(0.85)),lineWidth:1.6)
            path.addLine(to:CGPoint(x:size.width,y:size.height));path.addLine(to:CGPoint(x:0,y:size.height));path.closeSubpath()
            context.fill(path,with:.linearGradient(Gradient(colors:[teal.opacity(0.22),teal.opacity(0.01)]),startPoint:.zero,endPoint:CGPoint(x:0,y:size.height)))
        }
    }
}
enum Panel:Identifiable {case settings,balance,history,details,app(String)
    var id:String {switch self {case .details:return "details";case .balance:return "balance";case .settings:return "settings";case .history:return "history";case .app(let name):return "app"+name}}
}
struct Dashboard:View {
    @ObservedObject var m:Monitor
    @State var scope:Scope = .hot
    @State var span:Span = .today
    @State var order:Order = .sum
    @State var panel:Panel?
    @State var filter=""
    @State var maxRows=10
    var body:some View {
        let b=m.ledger.bucket(scope,span,m.currentDate)
        let (first,last)=m.ledger.bounds(span,m.currentDate)
        let rows=ranked(b.apps,order).filter{filter.isEmpty || $0.key.localizedCaseInsensitiveContains(filter)}
        let extra=b.recovered ?? Bytes()
        let rest=b.total-b.apps.values.reduce(Bytes(),+)-extra
        VStack(spacing:16) {
            HStack(spacing:10){
                Image(systemName:"waveform.path.ecg").font(.title2.bold()).foregroundStyle(accent)
                Text("流量表").font(.system(size:21,weight:.bold))
                Circle().fill(m.live==nil ? Color.gray:Color.green).frame(width:7,height:7).padding(.leading,6)
                Text(m.live?.rawValue ?? "离线").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button {panel = .history} label:{Label("提醒记录",systemImage:"clock.arrow.circlepath")}
                Button {panel = .settings} label:{Label("预警设置",systemImage:"slider.horizontal.3")}
                    .buttonStyle(.borderedProminent).tint(accent).keyboardShortcut(",",modifiers:.command)
            }.controlSize(.large)
            HStack {
                Picker("范围",selection:$scope){forScope}.labelsHidden().pickerStyle(.segmented).frame(width:275)
                Spacer()
                Picker("时间",selection:$span){ForEach(Span.allCases){Text($0.rawValue).tag($0)}}.labelsHidden().pickerStyle(.segmented).frame(width:392)
            }
            summary(b,first,last)
            VStack(spacing:0){
                HStack(spacing:10){
                    Text("应用排行").font(.system(size:16,weight:.semibold))
                    Text("\(b.apps.count)").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer()
                    TextField("搜索应用",text:$filter).textFieldStyle(.roundedBorder).frame(width:125).overlay(alignment:.trailing){if !filter.isEmpty {Button{filter=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)}.buttonStyle(.plain).padding(.trailing,6)}}
                    Picker("排序",selection:$order){ForEach(Order.allCases){Text($0.rawValue).tag($0)}}.labelsHidden().pickerStyle(.segmented).frame(width:184)
                }.padding(14)
                HStack(spacing:10){
                    Text("应用").frame(maxWidth:.infinity,alignment:.leading)
                    ForEach(["下载","上传","合计"],id:\.self){t in Text(t).frame(width:87,alignment:.trailing)}
                    Text("预警").frame(width:43)
                }.font(.caption).foregroundStyle(.secondary).padding(.leading,16).padding(.trailing,30).padding(.vertical,7).background(line.opacity(0.55))
                ScrollView {
                    LazyVStack(spacing:0){
                        if rows.isEmpty {Text(filter.isEmpty ? (m.live != scope && scope != .all ? "这段时间还没有该网络的应用记录":"正在等待应用传输数据…"):"没有匹配的应用").foregroundStyle(.secondary).padding(.vertical,30)}
                        ForEach(Array(rows.prefix(maxRows).enumerated()),id:\.element.key){i,row in
                            AppRow(name:row.key,n:row.value,index:i+1,path:m.ledger.paths[row.key],fraction:order.value(row.value)/max(1,order.value(rows.first?.value ?? Bytes())),custom:m.ledger.prefs.custom[row.key] != nil,open:{panel = .app(row.key)})
                            Divider().padding(.leading,16)
                        }
                        if rows.count>maxRows {Button("再显示 \(min(30,rows.count-maxRows)) 个应用"){maxRows+=30}.buttonStyle(.link).padding(12)}
                        if extra.sum>0 && filter.isEmpty {
                            AppRow(name:"系统补计（未分配到应用）",n:extra,index:0,path:nil,fraction:0,custom:false,open:{}).help("实体网卡记录中可核实的启动前或短暂断连用量，已计入总量。")
                        }
                        if rest.sum>0 && filter.isEmpty {
                            AppRow(name:"未归属及网络开销",n:rest,index:0,path:nil,fraction:0,custom:false,open:{}).help("网卡总量中无法可靠分配给应用的部分，包括协议开销和部分短连接。")
                        }
                    }
                }
            }.background(card,in:RoundedRectangle(cornerRadius:15)).clipShape(RoundedRectangle(cornerRadius:15)).overlay(RoundedRectangle(cornerRadius:15).stroke(line))
            HStack {
                Text(m.problem.isEmpty ? "应用自 "+m.ledger.start.formatted(.dateTime.month().day().hour().minute())+" 起估算"+(extra.sum>0 ? "  ·  总量含系统补计 "+sizeText(extra.sum):"  ·  含本地网络传输"):m.problem).foregroundStyle(m.problem.isEmpty ? Color.secondary:Color.orange).lineLimit(1)
                Spacer()
                Text("提醒范围 · "+m.ledger.prefs.scope.rawValue).foregroundStyle(.secondary)
                Button("退出"){NSApp.terminate(nil)}.buttonStyle(.link).help("退出后停止统计。关闭窗口可保留菜单栏监控。")
            }.font(.caption)
        }.padding(20).frame(minWidth:730,idealWidth:788,minHeight:620,idealHeight:710)
        .background(Color(nsColor:.windowBackgroundColor))
        .sheet(item:$panel){item in
            switch item {
            case .balance:SettingsView(m:m,focusBalance:true)
            case .settings:SettingsView(m:m)
            case .details:DailyDetails(m:m,scope:scope,span:span)
            case .history:History(m:m)
            case .app(let name):AppLimit(m:m,name:name)
            }
        }
    }
    func summary(_ b:Bucket,_ first:Date,_ last:Date)->some View {
        let label=scope.rawValue+"  /  "+span.rawValue
        let range="  ·  "+String(dayKey(first).suffix(5))+" 至 "+String(dayKey(last).suffix(5))
        let title=dayKey(first)==dayKey(last) ? label:label+range
        return
            HStack(spacing:14){
                VStack(alignment:.leading,spacing:9){
                    HStack {
                        Text(title).font(.callout).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer()
                        Text("实时  "+sizeText(m.speed.sum)+"/s").font(.system(size:11,weight:.medium,design:.rounded)).foregroundStyle(teal).help("当前连接的实时总速率，与历史筛选无关")
                    }
                    HStack(alignment:.bottom,spacing:14){
                        Text(sizeText(b.total.sum)).font(.system(size:34,weight:.semibold,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength:0)
                        Spark(data:m.samples).frame(width:122,height:35).help("当前连接最近两分钟的速率趋势")
                    }
                    HStack(spacing:15) {
                        Label(sizeText(b.total.rx),systemImage:"arrow.down").foregroundStyle(teal)
                        Label(sizeText(b.total.tx),systemImage:"arrow.up").foregroundStyle(Color(red:1,green:0.80,blue:0.50))
                        Spacer(minLength:2)
                        Button {panel = .details} label:{Label("每日明细",systemImage:"chart.bar.xaxis").font(.callout).foregroundStyle(.white.opacity(0.95))}.buttonStyle(.plain)
                    }.font(.system(size:13,weight:.medium,design:.rounded)).monospacedDigit()
                }.padding(20).frame(maxWidth:.infinity,maxHeight:.infinity).foregroundStyle(.white).background(LinearGradient(colors:[navy,Color(red:0.04,green:0.25,blue:0.29)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
                VStack(alignment:.leading,spacing:9){
                    HStack {
                        Text("通用流量余额").font(.headline)
                        Spacer()
                        Button(m.ledger.activeBalance(m.currentDate)==nil ? "导入或填写":"校准"){panel = .balance}.buttonStyle(.link)
                    }
                    if let bal=m.ledger.activeBalance(m.currentDate) {
                        Text("约 "+sizeText(bal.left)).font(.system(size:23,weight:.semibold,design:.rounded)).monospacedDigit()
                        ProgressView(value:min(1,bal.left/max(1,bal.initial))).tint(accent)
                        Text("仅扣除校准后本机热点用量").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(m.ledger.balance==nil ? "等待填写":"新周期待校准").font(.system(size:20,weight:.semibold)).foregroundStyle(.secondary)
                        Text("可导入运营商截图，按这台 Mac 的热点用量估算。").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                }.padding(17).frame(width:245).frame(maxHeight:.infinity).background(card,in:RoundedRectangle(cornerRadius:16)).overlay(RoundedRectangle(cornerRadius:16).stroke(line))
            }.frame(height:138)
    }
    @ViewBuilder var forScope:some View {ForEach(Scope.allCases){Text($0.rawValue).tag($0)}}
}
struct AppRow:View {
    var name:String,n:Bytes,index:Int,path:String?,fraction:Double,custom:Bool,open:()->Void
    var body:some View {
        HStack(spacing:10){
            Text(index>0 ? String(index):"–").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width:19)
            if let path {
                Image(nsImage:NSWorkspace.shared.icon(forFile:path)).resizable().frame(width:26,height:26)
            } else { Image(systemName:index>0 ? "app.dashed":"circle.dotted").foregroundStyle(.secondary).font(.title2).frame(width:26) }
            VStack(alignment:.leading,spacing:5) {
                Text(name).font(.system(size:13,weight:.medium)).lineLimit(1).help(name)
                if index>0 {
                    GeometryReader {geo in
                        Capsule().fill(line).overlay(alignment:.leading){Capsule().fill(accent.opacity(index==1 ? 1:0.60)).frame(width:max(2,geo.size.width*fraction))}
                    }.frame(height:4)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
            Text(sizeText(n.rx)).frame(width:87,alignment:.trailing).foregroundStyle(.secondary)
            Text(sizeText(n.tx)).frame(width:87,alignment:.trailing).foregroundStyle(.secondary)
            Text(sizeText(n.sum)).fontWeight(.semibold).frame(width:87,alignment:.trailing)
            if index>0 {Button(action:open){Image(systemName:custom ? "bell.fill":"bell").foregroundStyle(custom ? accent:Color.secondary).frame(width:43,height:26)}.buttonStyle(.plain).help("为"+name+"自定义每日提醒").accessibilityLabel("设置"+name+"的提醒")}
            else {Spacer().frame(width:43)}
        }.font(.system(size:12,design:.rounded)).monospacedDigit().padding(.horizontal,16).frame(height:48)
    }
}
struct BarPreview:View {
    let ledger:Ledger, prefs:Prefs, limit:Double
    var body:some View {
        let gauge:MenuGauge = {
            var p=prefs;p.daily=limit
            return BarUsage(ledger,p).gauge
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
struct SettingsView:View {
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
        HStack{Text(title);Spacer();TextField("",text:text).labelsHidden().accessibilityLabel(title).textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).frame(width:95);Text(unit).foregroundStyle(.secondary).frame(width:29,alignment:.leading)}
    }
    var body:some View {
        VStack(spacing:0) {
            HStack{Text(focusBalance ? "校准通用流量余额":"预警设置").font(.title2.bold());Spacer();if !focusBalance {Button("测试提醒"){m.alert(["测试成功 · 达到设定用量时会在桌面弹出提醒。"])}}}.padding(20)
            Form {
                if !focusBalance {
                Section {
                    Picker("提醒范围",selection:$prefs.scope){ForEach(Scope.allCases){Text($0.rawValue).tag($0)}}
                    field("每天总量",$daily,"GB")
                    field("每个账单周期总量",$monthly,"GB")
                    field("每个应用每天用量",$single,"MB")
                    Picker("提前提醒",selection:$prefs.early){
                        Text("只在达到上限时提醒").tag(0)
                        ForEach([50,60,70,75,80,85,90,95],id:\.self){Text("\($0)% 和 100%").tag($0)}
                    }
                } header:{Text("用量上限")} footer:{Text("填 0 关闭对应的提醒。点应用旁的铃铛可单独设限。提醒不会断网。")}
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
                    Picker("统计范围",selection:Binding(get:{prefs.barScope ?? .hot},set:{prefs.barScope=$0})){
                        ForEach(Scope.allCases){Text($0.rawValue).tag($0)}
                    }
                    Picker("显示布局",selection:Binding(get:{prefs.layout},set:{prefs.barLayout=$0})){
                        ForEach(BarLayout.allCases,id:\.self){Text($0.label).tag($0)}
                    }
                    Toggle(prefs.layout == .today && prefs.singleStyle == "metric" ? "在下方显示 TODAY":"显示周期标签",isOn:Binding(get:{!(prefs.compactBar ?? true)},set:{prefs.compactBar = !$0}))
                    if prefs.layout == .today {
                        Picker("今日样式",selection:Binding(get:{prefs.singleStyle},set:{prefs.showGauge=($0 != "plain");prefs.barStyle=$0})){
                            Text("标准数字").tag("metric")
                            Text("圆体数字").tag("plain")
                            Text("数码刻度").tag("digital")
                            Text("进度圆环").tag("ring")
                        }
                        if prefs.singleStyle == "metric" {
                            Toggle("显示收发箭头",isOn:Binding(get:{prefs.barArrows ?? true},set:{prefs.barArrows=$0}))
                        }
                        if prefs.usesProgress && ((prefs.barScope ?? .hot) != prefs.scope || (valid(daily) ?? 0)==0) {
                            Text("要显示每日进度，请设置每天总量，并让统计范围和提醒范围保持一致。").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if !prefs.usesProgress || (prefs.barScope ?? .hot) != prefs.scope || (valid(daily) ?? 0)==0 {
                        Picker("字号（磅）",selection:Binding(get:{prefs.textSize},set:{prefs.barTextSize=$0})){
                            ForEach(BarTextSize.allCases,id:\.self){size in
                                Text(num(Double(size.points(paired:prefs.layout.paired)))).tag(size)
                            }
                        }.pickerStyle(.segmented)
                        Picker("数字配色",selection:Binding(get:{prefs.palette},set:{prefs.barPalette=$0})){
                            ForEach(BarPalette.allCases,id:\.self){Text($0.label).tag($0)}
                        }.pickerStyle(.segmented)
                    }
                    BarPreview(ledger:m.ledger,prefs:prefs,limit:valid(daily) ?? 0)
                } header:{Text("菜单栏")} footer:{Text("本周从周一开始，本月从 1 日开始。只统计本机有记录的用量。")}
                Section {
                    Picker("当前网络识别",selection:$prefs.trackMode){
                        Text("自动识别").tag(0);Text("始终当作手机热点").tag(1);Text("始终当作普通网络").tag(2)
                    }
                    Toggle("登录时启动",isOn:$login)
                    if !loginError.isEmpty {Text(loginError).foregroundStyle(.orange)}
                } footer:{Text("自动识别依据 iPhone 热点网段和系统的计费网络标记。手动模式会保持到再次修改。")}
                }
            }.formStyle(.grouped)
            Divider()
            HStack {
                let ok=[daily,monthly,single,warning].allSatisfy{valid($0) != nil} && (balance.isEmpty || valid(balance) != nil)
                if !ok {Text("请输入有效的非负数字").foregroundStyle(.red)}
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("保存"){
                    loginError=""
                    if login != (SMAppService.mainApp.status == .enabled) {
                        do { if login {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()} }
                        catch {loginError="未能修改登录项，已保留其他设置。";login=SMAppService.mainApp.status == .enabled}
                    }
                    prefs.daily=valid(daily) ?? 0;prefs.monthly=valid(monthly) ?? 0;prefs.single=valid(single) ?? 0;prefs.warning=valid(warning) ?? 0
                    m.apply(prefs,balanceGB:clear ? nil:valid(balance),clear:clear)
                    if loginError.isEmpty {dismiss()} else {loginError+=" 再次保存即可关闭。";login=SMAppService.mainApp.status == .enabled}
                }.keyboardShortcut(.defaultAction).disabled(!ok)
            }.padding(16)
        }.frame(width:515,height:focusBalance ? 505:610).tint(accent)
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
            Text(name+" · 每日预警").font(.title3.bold())
            HStack{Text("上传与下载合计");Spacer();TextField("上限",text:$limit).frame(width:100).textFieldStyle(.roundedBorder);Text("MB")}
            Text("适用于"+m.ledger.prefs.scope.rawValue+"。填 0 不提醒此应用。默认上限为 "+num(m.ledger.prefs.single)+" MB。").font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("恢复默认"){var p=m.ledger.prefs;p.custom.removeValue(forKey:name);m.apply(p,balanceGB:nil);dismiss()}
                Spacer();Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("保存"){var p=m.ledger.prefs;p.custom[name]=valid(limit);m.apply(p,balanceGB:nil);dismiss()}.keyboardShortcut(.defaultAction).disabled(valid(limit)==nil)
            }
        }.padding(24).frame(width:420)
    }
}
struct History:View {
    @ObservedObject var m:Monitor
    @Environment(\.dismiss) var dismiss
    var body:some View {
        VStack{
            HStack {Text("提醒记录").font(.title2.bold());Spacer();Button("完成"){dismiss()}.keyboardShortcut(.defaultAction)}.padding(16)
            if m.ledger.alerts.isEmpty {Spacer();Text("还没有触发提醒").foregroundStyle(.secondary);Spacer()}
            else {List(m.ledger.alerts){item in VStack(alignment:.leading,spacing:4){Text(item.at.formatted(date:.abbreviated,time:.shortened)).foregroundStyle(.secondary).font(.caption);Text(item.message)}.padding(.vertical,5)}}
        }.frame(width:510,height:375)
    }
}
struct DailyDetails:View {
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
        VStack(alignment:.leading,spacing:12) {
            HStack {Text(span.rawValue+" · "+scope.rawValue).font(.title2.bold());Spacer();Button("完成"){dismiss()}.keyboardShortcut(.defaultAction)}
            Text("每日明细按自然日统计，横条长度以所选时段用量最高的一天为准。").font(.callout).foregroundStyle(.secondary)
            HStack{Text("日期").frame(maxWidth:.infinity,alignment:.leading);ForEach(["下载","上传","合计"],id:\.self){s in Text(s).frame(width:92,alignment:.trailing)}}.font(.caption).foregroundStyle(.secondary)
            Divider()
            ScrollView {
                VStack(spacing:12){
                    ForEach(rows,id:\.0){row in
                        let key=dayKey(row.0)
                        let known=(m.ledger.hot[key] != nil || m.ledger.other[key] != nil)
                        HStack {
                            Text(String(key.suffix(5))).frame(width:52,alignment:.leading)
                            GeometryReader {geo in
                                Capsule().fill(line).overlay(alignment:.leading){Capsule().fill(accent).frame(width:geo.size.width*row.1.sum/peak)}
                            }.frame(height:6)
                            if known {
                                Text(sizeText(row.1.rx)).frame(width:92,alignment:.trailing)
                                Text(sizeText(row.1.tx)).frame(width:92,alignment:.trailing)
                                Text(sizeText(row.1.sum)).fontWeight(.semibold).frame(width:92,alignment:.trailing)
                            } else {Text("未记录").foregroundStyle(.secondary).frame(width:292,alignment:.trailing)}
                        }.font(.system(size:12,design:.rounded)).monospacedDigit()
                    }
                }
            }
            Text("本机从 "+m.ledger.start.formatted(.dateTime.month().day().hour().minute())+" 开始按应用统计，总量包含可核实的系统补计。").font(.caption).foregroundStyle(.secondary)
        }.padding(22).frame(width:565,height:400)
    }
}
