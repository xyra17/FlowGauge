import AppKit
let folder=CommandLine.arguments[1]
for s in [16,32,128,256,512] {
 for z in [1,2] {
    let n=s*z
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
    let ctx=NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
    let plate=NSBezierPath(roundedRect:NSRect(x:88,y:88,width:848,height:848),xRadius:201,yRadius:201)
    NSGradient(starting:NSColor(srgbRed:0.02,green:0.17,blue:0.22,alpha:1),ending:NSColor(srgbRed:0.04,green:0.4,blue:0.42,alpha:1))!.draw(in:plate,angle:60)
    let path=NSBezierPath();path.lineWidth=67;path.lineCapStyle = .round;path.lineJoinStyle = .round
    path.move(to:CGPoint(x:212,y:499))
    for (x,y) in [(339,499),(438,717),(572,318),(668,520),(811,520)] {path.line(to:NSPoint(x:x,y:y))}
    NSColor(srgbRed:0.56,green:1,blue:0.87,alpha:1).setStroke();path.stroke()
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:folder+"/icon_\(s)x\(s)"+(z==2 ? "@2x":"")+".png"))
 }
}
