import AppKit
@main enum ImportChecks {
    static func main() throws {
        let rows=["中国移动","国内通用流量剩余 12.58 GB","定向流量剩余 28.6 GB","已用流量 6.35 GB","全国通用流量剩余 825 MB"]
        let values=Reader.extract(rows)
        precondition(values.count==4 && values.first!.score>0 && values.contains{$0.value==0.825})
        precondition(Reader.extract(["本机时间 12:00","余额 38.56 元"]).isEmpty)
        let w=880,h=530
        let bmp=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bmp)
        NSColor.white.setFill();NSRect(x:0,y:0,width:w,height:h).fill()
        for (i,t) in rows.enumerated(){
            (t as NSString).draw(at:NSPoint(x:40,y:430-i*93),withAttributes:[.foregroundColor:NSColor.black,.font:NSFont.systemFont(ofSize:40)])
        }
        NSGraphicsContext.restoreGraphicsState()
        let o=try Reader.recognize(bmp.representation(using:.png,properties:[:])!)
        print("OCR",o.map{$0.value},o.map{$0.score});fflush(stdout)
        precondition(o.contains{abs($0.value-12.58)<0.001} && o.contains{abs($0.value-0.825)<0.001} && o[0].score>0)
        if CommandLine.arguments.count>1 {
            let neg=try Reader.recognize(Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
            print("Preferences screenshot candidates",neg.count);fflush(stdout)
            precondition(neg.isEmpty)
        }
        let d=ISO8601DateFormatter().date(from:"2026-12-23T01:00:00Z")!
        var book=Ledger();book.prefs.reset=15
        let data=Bucket(total:Bytes(rx:100,tx:50))
        for n in [0,-2,-3,-7,-15,-23] {book.record(data,hotspot:true,date:d.addingTimeInterval(Double(n)*86400))}
        precondition(book.bucket(.hot,.calendarWeek,d).total.sum==300)
        precondition(book.bucket(.hot,.week,d).total.sum==450)
        precondition(book.bucket(.hot,.month,d).total.sum==600)
        precondition(book.bucket(.hot,.calendarMonth,d).total.sum==750)
        print("Week, month, rolling seven days and bill cycle checked.")
    }
}
