import AppKit
import ServiceManagement
import SwiftUI

struct Banner:View {
    let messages:[String],close:()->Void,show:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:9){
            HStack{Image(systemName:"bell.badge.fill").foregroundStyle(.orange);Text("流量表 · 用量提醒").font(.headline);Spacer();Button(action:close){Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)}
            ForEach(Array(messages.prefix(3)),id:\.self){s in Text(s).font(.system(size:13)).fixedSize(horizontal:false,vertical:true)}
            HStack {if messages.count>3 {Text("另有 \(messages.count-3) 条提醒").font(.caption)};Spacer();Button("查看用量",action:show)}
        }.padding(17).frame(width:345).background(.regularMaterial,in:RoundedRectangle(cornerRadius:16))
    }
}
class AppDelegate:NSObject,NSApplicationDelegate,NSWindowDelegate {
    let m=Monitor()
    var item:NSStatusItem!
    var lastGauge:MenuGauge?
    var lastBarDark:Bool?
    let scaleView=MeterScaleView()
    var window:NSWindow!
    var note:NSPanel?
    var expiry:Timer?
    func applicationDidFinishLaunching(_ notification:Notification){
        if let id=Bundle.main.bundleIdentifier,let other=NSRunningApplication.runningApplications(withBundleIdentifier:id).first(where:{$0.processIdentifier != ProcessInfo.processInfo.processIdentifier}) {
            other.activate(options:.activateAllWindows);NSApp.terminate(nil);return
        }
        let menu=NSMenu()
        let app=NSMenuItem();menu.addItem(app)
        app.submenu=NSMenu()
        app.submenu?.addItem(withTitle:"退出流量表",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let file=NSMenuItem();menu.addItem(file);file.submenu=NSMenu(title:"窗口")
        file.submenu?.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        let edit=NSMenuItem();menu.addItem(edit);edit.submenu=NSMenu(title:"编辑")
        for (s,a,k) in [("剪切","cut:","x"),("拷贝","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.submenu?.addItem(withTitle:s,action:Selector(a),keyEquivalent:k)
        }
        NSApp.mainMenu=menu
        item=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.action = #selector(show);item.button?.target=self
        item.autosaveName="FlowGaugeStatusGB"
        item.isVisible=true
        item.button?.imagePosition = .noImage
        item.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium)
        if let b=item.button {
            scaleView.frame=b.bounds;scaleView.autoresizingMask=[.width,.height]
            b.addSubview(scaleView)
        }
        m.alert={ [weak self] notes in self?.notify(notes) }
        m.statusChanged={ [weak self] in self?.refresh() }
        m.start();refresh()
        let view=NSHostingController(rootView:Dashboard(m:m))
        window=NSWindow(contentViewController:view)
        window.title="流量表";window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true
        window.styleMask=[.titled,.closable,.miniaturizable,.resizable]
        window.backgroundColor=NSColor(dashboardBackground);window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed=false
        window.setContentSize(NSSize(width:820,height:530))
        window.center();window.delegate=self
        if !window.setFrameAutosaveName("FlowGauge.main"){window.center()}
        // Keep the dashboard compact on launch, even if an older frame was saved.
        window.setContentSize(NSSize(width:820,height:530));window.center()
        if !CommandLine.arguments.contains("--background") {show()}
        #if DEBUGBAR
        DispatchQueue.main.asyncAfter(deadline:.now()+4) { [weak self] in
            guard CommandLine.arguments.contains("--verify-bar"),let self, let b=self.item.button,let w=b.window else {return}
            let visible=NSScreen.screens.contains{$0.frame.intersects(w.frame)}
            let data="loaded=\(!self.m.failedLoad) login=\(SMAppService.mainApp.status.rawValue) arrows=\(self.lastGauge?.readout?.arrows ?? false) caption=\(self.lastGauge?.readout?.caption ?? "-") size=\(self.lastGauge?.readout?.pointSize ?? 0) palette=\(self.m.ledger.prefs.palette.rawValue) dark=\(self.lastBarDark ?? false) template=\(b.image?.isTemplate ?? false) layout=\(self.m.ledger.prefs.layout.rawValue) top=\(self.lastGauge?.readout?.top ?? "-") bottom=\(self.lastGauge?.readout?.bottom ?? "-") title=\(self.lastGauge?.text ?? "") digital=\(!self.scaleView.isHidden) image=\(b.image?.size ?? .zero) scale=\(self.scaleView.bounds.size) enabled=\(self.item.isVisible) onScreen=\(visible) frame=\(w.frame) fits=\(b.fittingSize.width<=b.bounds.width+1)"
            try? data.write(to:self.m.file.deletingLastPathComponent().appendingPathComponent("bar-test.txt"),atomically:true,encoding:.utf8)
        }
        #endif
    }
    @objc func show(){
        m.refreshConnection()
        m.openDashboard()
        if window?.isMiniaturized == true {window?.deminiaturize(nil)}
        NSApp.activate(ignoringOtherApps:true);window?.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {show();return true}
    func applicationWillTerminate(_ n:Notification){if item != nil {m.stop()}}
    func windowWillClose(_ n:Notification){m.save()}
    func refresh(){
        let prefs=m.ledger.prefs
        let usage=BarUsage(m.ledger,prefs,current:m.currentScope)
        let scope=usage.scope
        let total=usage.today, gauge=usage.gauge
        guard let button=item.button else{return}
        // A translucent menu bar can have a different appearance than the main window.
        let dark=button.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        if gauge != lastGauge || lastBarDark != dark {
            lastBarDark=dark
            let digital=gauge.digital && gauge.showsRing
            if let readout=gauge.readout {
                scaleView.readout=nil
                button.title="";button.imagePosition = .imageOnly
                button.imageScaling = .scaleNone
                button.image=readout.image(dark:dark)
            } else if digital {
                let dial=DigitalReadout(gauge:gauge)
                button.title="";button.imagePosition = .imageOnly
                button.imageScaling = .scaleNone
                button.image=dial.image
                scaleView.readout=dial
            } else {
                scaleView.readout=nil
                button.image=gauge.ring
                button.imagePosition=gauge.showsRing ? .imageLeading:.noImage
                button.attributedTitle=gauge.title
            }
            scaleView.isHidden = !digital
            scaleView.frame=button.bounds
            lastGauge=gauge
        }
        var lines=[String]()
        if prefs.layout.first != .today {
            lines.append(prefs.layout.first.rawValue+scope.rawValue+" · "+sizeText(usage.primary.sum))
        }
        lines.append("今日"+scope.rawValue+" · "+sizeText(total.sum))
        if let percent=gauge.percent {
            let delta=prefs.daily*GB-total.sum
            let remaining=delta>=0 ? "还可用 "+sizeText(delta):"已超出 "+sizeText(-delta)
            lines.append("每日上限 "+num(prefs.daily)+" GB · 已用 "+String(percent)+"% · "+remaining)
        }
        lines.append("今日 ↓ 下载 "+sizeText(total.rx)+"    ↑ 上传 "+sizeText(total.tx))
        lines.append("当前"+(m.live?.rawValue ?? "离线")+"，点按查看排行")
        button.toolTip=lines.joined(separator:"\n")
        button.setAccessibilityLabel(lines.prefix(2).joined(separator:"，"))
    }
    func notify(_ messages:[String]){
        note?.orderOut(nil);expiry?.invalidate()
        let v=NSHostingView(rootView:Banner(messages:messages,close:{[weak self] in self?.note?.orderOut(nil)},show:{[weak self] in self?.note?.orderOut(nil);self?.show()}))
        let panel=NSPanel(contentRect:NSRect(origin:.zero,size:v.fittingSize),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isFloatingPanel=true;panel.hidesOnDeactivate=false;panel.level = .floating
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=true;panel.contentView=v
        if let screen=NSScreen.main?.visibleFrame {panel.setFrameTopLeftPoint(NSPoint(x:screen.maxX-v.fittingSize.width-16,y:screen.maxY-14))}
        panel.orderFrontRegardless();note=panel
        expiry=Timer.scheduledTimer(withTimeInterval:16,repeats:false){ [weak self] _ in self?.note?.orderOut(nil) }
    }
}
let app=NSApplication.shared
let delegate=AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate=delegate
app.run()
