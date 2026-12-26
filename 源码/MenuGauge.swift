import Cocoa
import CoreText

extension BarPalette {
    func ink(today:Bool,dark:Bool)->NSColor {
        let pair:(Int,Int)
        switch self {
        case .lagoon:pair=dark ? (0x8DC7FF,0x56E8C1):(0x135DA4,0x006850)
        case .iris:pair=dark ? (0xC3ACFF,0xFF9AC9):(0x6143A9,0xA32163)
        case .sunset:pair=dark ? (0xFFCF80,0xFF9078):(0x855000,0xAB3621)
        case .mono:return dark ? .white:.black
        }
        let c=today ? pair.1:pair.0
        return NSColor(srgbRed:CGFloat(c>>16)/255,green:CGFloat((c>>8)&255)/255,blue:CGFloat(c&255)/255,alpha:1)
    }
}

struct UsageReadout:Equatable {
    let palette:BarPalette
    let pointSize:CGFloat
    let topIsToday:Bool
    let metric:Bool
    let arrows:Bool
    let caption:String?
    let top:String
    let bottom:String?
    init(layout:BarLayout,primary:Double,today:Double,compact:Bool,palette:BarPalette = .lagoon,textSize:BarTextSize = .standard,metric:Bool=false,arrows:Bool=true) {
        self.metric=metric && layout == .today
        self.arrows=self.metric && arrows
        caption=self.metric && !compact ? "TODAY":nil
        pointSize=textSize.points(paired:layout.paired)
        self.palette=palette
        topIsToday=layout.first == .today
        let prefix=layout.first == .today ? "日" : (layout.first == .calendarWeek ? "周" : "月")
        top=(compact || caption != nil ? "" : prefix+" ")+barText(primary,compact:true)
        bottom=layout.paired ? (compact ? "" : "日 ")+barText(today,compact:true) : nil
    }
    private var font:NSFont {
        let size=pointSize
        if metric {return .monospacedDigitSystemFont(ofSize:size,weight:.semibold)}
        let base=NSFont.monospacedDigitSystemFont(ofSize:size,weight:.medium)
        return NSFont(descriptor:base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor,size:size) ?? base
    }
    private func line(_ value:String,_ ink:NSColor)->CTLine {
        let s=NSMutableAttributedString(string:value,attributes:[.font:font,.foregroundColor:ink])
        if metric {
            s.addAttribute(.kern,value:-0.12,range:NSRange(location:0,length:s.length-1))
        } else if value.hasSuffix("G") {
            let g=NSRange(location:s.length-1,length:1)
            let small=NSFont(descriptor:font.fontDescriptor,size:font.pointSize-1.25) ?? font
            s.addAttributes([.font:small,.foregroundColor:ink.withAlphaComponent(0.88),.baselineOffset:0.25],range:g)
            s.addAttribute(.kern,value:0.5,range:NSRange(location:g.location-1,length:1))
        }
        return CTLineCreateWithAttributedString(s)
    }
    private var captionFont:NSFont { .systemFont(ofSize:7.5,weight:.semibold) }
    private func captionLine(_ value:String,_ ink:NSColor)->CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string:value,attributes:[.font:captionFont,.foregroundColor:ink,.kern:0.16]))
    }
    private var leading:CGFloat {arrows ? 11:0}
    var width:CGFloat {textWidth+leading}
    private var textWidth:CGFloat {
        if let caption {
            let upper=CTLineGetTypographicBounds(line(top,.black),nil,nil,nil)
            let lower=CTLineGetTypographicBounds(captionLine(caption,.black),nil,nil,nil)
            return ceil(max(upper,lower))+1
        }
        return ceil(([top]+[bottom].compactMap{$0}).map{CGFloat(CTLineGetTypographicBounds(line($0,.black),nil,nil,nil))}.max() ?? 0)+2
    }
    private func drawTransfer(in rect:NSRect,ink:NSColor) {
        let p=NSBezierPath()
        p.lineWidth=1.15
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        for (x,sign) in [(CGFloat(2.5),CGFloat(1)),(7,-1)] {
            let tip=NSPoint(x:rect.minX+x,y:rect.midY+sign*4)
            p.move(to:NSPoint(x:tip.x,y:rect.midY-sign*2.5))
            p.line(to:tip)
            p.move(to:NSPoint(x:tip.x-1.75,y:tip.y-sign*2))
            p.line(to:tip)
            p.line(to:NSPoint(x:tip.x+1.75,y:tip.y-sign*2))
        }
        ink.setStroke()
        p.stroke()
    }
    func draw(in rect:NSRect,dark:Bool) {
        guard let cg=NSGraphicsContext.current?.cgContext else{return}
        cg.saveGState();defer{cg.restoreGState()}
        cg.textMatrix = .identity
        if metric {
            let ink=palette.ink(today:true,dark:dark)
            if arrows {drawTransfer(in:rect,ink:ink)}
            func centered(_ text:CTLine,_ baseline:CGFloat) {
                let bounds=CTLineGetBoundsWithOptions(text,.useGlyphPathBounds)
                let x=((rect.midX+leading/2-bounds.midX)*2).rounded()/2
                cg.textPosition=CGPoint(x:x,y:rect.minY+baseline)
                CTLineDraw(text,cg)
            }
            let value=line(top,ink)
            if let caption {
                centered(value,10)
                centered(captionLine(caption,ink.withAlphaComponent(0.96)),1.5)
            } else {
                let bounds=CTLineGetBoundsWithOptions(value,.useGlyphPathBounds)
                centered(value,((rect.height/2-bounds.midY)*2).rounded()/2)
            }
            return
        }
        func row(_ value:String,_ center:CGFloat,today:Bool) {
            let ink=palette.ink(today:today,dark:dark)
            let parts=value.split(separator:" ")
            let text=line(String(parts.last!),ink)
            let w=CGFloat(CTLineGetTypographicBounds(text,nil,nil,nil))
            let baseline=((center-font.capHeight/2)*2).rounded()/2
            if parts.count==2 {
                cg.textPosition=CGPoint(x:rect.minX+1,y:baseline)
                CTLineDraw(line(String(parts[0]),ink),cg)
            }
            cg.textPosition=CGPoint(x:rect.maxX-1-w,y:baseline)
            CTLineDraw(text,cg)
        }
        row(top,rect.midY+(bottom == nil ? 0:5),today:topIsToday)
        if let bottom {row(bottom,rect.midY-5,today:true)}
    }
    func image(dark:Bool,preview:Bool=false)->NSImage {
        let result=NSImage(size:NSSize(width:width,height:21),flipped:false){box in
            draw(in:box,dark:dark);return true
        }
        result.isTemplate=palette == .mono && !preview
        return result
    }
}

struct BarUsage {
    let today:Bytes, primary:Bytes
    let gauge:MenuGauge
    let scope:Scope
    init(_ ledger:Ledger,_ prefs:Prefs,_ now:Date=Date(),current:Scope) {
        scope=prefs.menuScope(on:current)
        today=ledger.barTotal(scope,.today,now)
        primary=prefs.layout.first == .today ? today:ledger.barTotal(scope,prefs.layout.first,now)
        gauge=MenuGauge(bytes:today.sum,prefs:prefs,primary:primary.sum,current:current)
    }
}

/// The gauge follows the daily rule, never the carrier balance or a different network.
struct MenuGauge: Equatable {
    enum Tone { case normal, near, reached }
    let text:String
    let percent:Int?
    let tone:Tone
    let showsRing:Bool
    let digital:Bool
    let readout:UsageReadout?
    init(bytes:Double, prefs:Prefs,primary:Double?=nil,current:Scope = .hot) {
        let decoration=prefs.usesProgress && prefs.daily>0 && prefs.menuScope(on:current)==prefs.scope ? prefs.singleStyle:"plain"
        digital=decoration=="digital"
        readout=decoration=="plain" ? UsageReadout(layout:prefs.layout,primary:primary ?? bytes,today:bytes,compact:prefs.compactBar ?? true,palette:prefs.palette,textSize:prefs.textSize,metric:prefs.singleStyle=="metric",arrows:prefs.barArrows ?? true):nil
        text=barText(bytes,compact:prefs.compactBar ?? true)
        guard prefs.daily>0, prefs.menuScope(on:current)==prefs.scope else {
            percent=nil; tone = .normal; showsRing=false;return
        }
        let ratio=bytes/(prefs.daily*GB)
        percent=Int(min(100_000, max(0,ratio*100)).rounded(.down))
        if bytes >= prefs.daily*GB {tone = .reached}
        else if prefs.early>0 && bytes >= prefs.daily*GB*Double(prefs.early)/100 {tone = .near}
        else {tone = .normal}
        showsRing=decoration != "plain"
    }
    var title:NSAttributedString {
        let base=NSFont.monospacedDigitSystemFont(ofSize:10,weight:.regular)
        let rounded=NSFont(descriptor:base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor,size:10) ?? base
        let s=NSMutableAttributedString(string:text,attributes:[.font:rounded])
        let unit=NSRange(location:s.length-1,length:1)
        s.addAttributes([.font:NSFont.systemFont(ofSize:9,weight:.regular),.baselineOffset:0.35],range:unit)
        s.addAttribute(.kern,value:0.7,range:NSRange(location:s.length-2,length:1))
        return s
    }
    var ring:NSImage? {
        guard showsRing,let percent else{return nil}
        let color:NSColor
        switch tone {
        case .normal:color = .black
        case .near:color = NSColor(srgbRed:1,green:0.65,blue:0.08,alpha:1)
        case .reached:color = NSColor(srgbRed:1,green:0.29,blue:0.24,alpha:1)
        }
        let image=NSImage(size:NSSize(width:14,height:16),flipped:false){ _ in
            let track=NSBezierPath(ovalIn:NSRect(x:1.25,y:2.25,width:11.5,height:11.5))
            track.lineWidth=2.1
            color.withAlphaComponent(0.28).setStroke();track.stroke()
            color.setStroke()
            if percent>=100 {
                track.stroke()
                color.setFill()
                NSBezierPath(ovalIn:NSRect(x:5.5,y:6.5,width:3,height:3)).fill()
            } else if percent>0 {
                let arc=NSBezierPath()
                arc.appendArc(withCenter:NSPoint(x:7,y:8),radius:5.75,startAngle:90,endAngle:90-CGFloat(percent)*3.6,clockwise:true)
                arc.lineCapStyle = .round;arc.lineWidth=2.1;arc.stroke()
            }
            return true
        }
        image.isTemplate=tone == .normal
        return image
    }
}

/// Small fixed-width numerals cut to a 0.5 pt grid. The scale sits beneath them
/// so daily usage takes the same horizontal space as plain text.
struct DigitalReadout {
    let gauge:MenuGauge
    var numeric:String { String(gauge.text.filter { $0.isNumber || $0 == "." }) }
    var prefix:Bool {gauge.text.hasPrefix("今日")}
    private let scale:CGFloat=0.78
    var width:CGFloat { ceil((CGFloat(numeric.count-1)*9.5 + 4 + 8.5 + (prefix ? 23 : 0))*scale) }
    var image:NSImage {
        let img=NSImage(size:NSSize(width:width,height:20),flipped:false){rect in
            drawNumbers(in:rect,ink:.black)
            return true
        }
        img.isTemplate=true
        return img
    }
    var preview:NSImage {
        NSImage(size:NSSize(width:width,height:20),flipped:false){rect in
            drawNumbers(in:rect,ink:.labelColor)
            drawScale(in:rect,dark:NSAppearance.currentDrawing().bestMatch(from:[.darkAqua,.aqua]) == .darkAqua)
            return true
        }
    }
    func drawNumbers(in rect:NSRect,ink:NSColor) {
        guard let context=NSGraphicsContext.current?.cgContext else{return}
        context.saveGState();defer{context.restoreGState()}
        context.translateBy(x:rect.minX,y:rect.minY+2.5)
        context.scaleBy(x:scale,y:scale)
        var x:CGFloat=1
        let y:CGFloat=6
        if prefix {
            ("今日" as NSString).draw(at:NSPoint(x:x,y:y-1),withAttributes:[.font:NSFont.systemFont(ofSize:10,weight:.medium),.foregroundColor:ink])
            x+=23
        }
        // Each pair is (x,y), using y=0 for the baseline.
        let strokes:[Character:[[CGFloat]]]=[
            "0":[[1.5,0,0,1.5,0,8.5,1.5,10,5,10,6.5,8.5,6.5,1.5,5,0]],
            "1":[[1,8,3.5,10,3.5,0],[1,0,6,0]],
            "2":[[0,8,0,8.5,1.5,10,5,10,6.5,8.5,6.5,6.5,5,5,1.5,5,0,3.5,0,0,6.5,0]],
            "3":[[0,10,5,10,6.5,8.5,6.5,6.5,5,5,2,5],[5,5,6.5,3.5,6.5,1.5,5,0,0,0]],
            "4":[[5,0,5,10,0,4.5,0,3,6.5,3]],
            "5":[[6.5,10,0,10,0,5.5,5,5.5,6.5,4,6.5,1.5,5,0,0,0]],
            "6":[[5.5,10,1.5,10,0,8.5,0,1.5,1.5,0,5,0,6.5,1.5,6.5,4,5,5.5,0,5.5]],
            "7":[[0,8,0,10,6.5,10,6.5,8.5,2,0]],
            "8":[[1.5,5,0,6.5,0,8.5,1.5,10,5,10,6.5,8.5,6.5,6.5,5,5,1.5,5,0,3.5,0,1.5,1.5,0,5,0,6.5,1.5,6.5,3.5,5,5]],
            "9":[[1,0,5,0,6.5,1.5,6.5,8.5,5,10,1.5,10,0,8.5,0,6,1.5,4.5,6.5,4.5]],
            "G":[[5.5,6.5,4.5,7.5,1,7.5,0,6.5,0,1,1,0,5.5,0,5.5,3.5,3,3.5]]
        ]
        ink.setFill();ink.setStroke()
        for char in numeric+"G" {
            if char=="." {
                NSBezierPath(roundedRect:NSRect(x:x-0.5,y:y-0.75,width:2.2,height:2.2),xRadius:0.35,yRadius:0.35).fill()
                x+=4; continue
            }
            for values in strokes[char] ?? [] {
                let path=NSBezierPath()
                path.lineWidth=char=="G" ? 1.45:1.75;path.lineJoinStyle = .round;path.lineCapStyle = .square
                for k in stride(from:0,to:values.count,by:2){
                    let p=NSPoint(x:x+values[k],y:y+values[k+1])
                    if k==0 {path.move(to:p)} else {path.line(to:p)}
                }
                if char=="0" { path.close() }
                path.stroke()
            }
            x+=9.5
        }
    }
    func drawScale(in rect:NSRect,dark:Bool) {
        guard let pc=gauge.percent else{return}
        let color:NSColor
        switch gauge.tone {
        case .normal:color=dark ? NSColor(srgbRed:0.19,green:0.92,blue:0.86,alpha:1):NSColor(srgbRed:0,green:0.45,blue:0.46,alpha:1)
        case .near:color=dark ? .systemOrange:NSColor(srgbRed:0.85,green:0.42,blue:0.01,alpha:1)
        case .reached:color = .systemRed
        }
        let slots=10, pitch=(rect.width-0.5)/CGFloat(slots)
        let y=rect.minY+1.0
        for i in 0..<slots {
            let x=rect.minX+CGFloat(i)*pitch
            let p=NSBezierPath()
            p.move(to:NSPoint(x:x,y:y))
            p.line(to:NSPoint(x:x+pitch-1,y:y))
            p.line(to:NSPoint(x:x+pitch,y:y+2.5))
            p.line(to:NSPoint(x:x+1,y:y+2.5));p.close()
            (dark ? NSColor.white:NSColor.black).withAlphaComponent(0.23).setFill();p.fill()
            let fraction=min(1,max(0,CGFloat(pc)/10-CGFloat(i)))
            if fraction>0 {
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(rect:NSRect(x:x,y:y,width:pitch*fraction,height:2.5)).addClip()
                color.setFill();p.fill()
                NSGraphicsContext.restoreGraphicsState()
            }
        }
    }
}
final class MeterScaleView:NSView {
    var readout:DigitalReadout? {didSet {needsDisplay=true}}
    override func hitTest(_ point:NSPoint)->NSView? { nil }
    override func viewDidChangeEffectiveAppearance(){super.viewDidChangeEffectiveAppearance();needsDisplay=true}
    override func draw(_ rect:NSRect){
        guard let readout else{return}
        let dark=effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        readout.drawScale(in:NSRect(x:round((bounds.width-readout.width)/2),y:round((bounds.height-20)/2),width:readout.width,height:20),dark:dark)
    }
}
