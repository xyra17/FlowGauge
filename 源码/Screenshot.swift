import AppKit
import SwiftUI
import Vision
import UniformTypeIdentifiers
import ImageIO

struct OptionGB:Identifiable {
    let id=UUID()
    let value:Double
    let original:String
    let label:String
    let score:Int
}
enum Reader {
    static func extract(_ lines:[String])->[OptionGB] {
        // Keep context local. Never infer a data balance from a bare number.
        let rx=try! NSRegularExpression(pattern:#"(?i)(?<![0-9.])([0-9]{1,6}(?:[.,][0-9]{1,5})?)\s*(GB|MB|KB|G|M|K)(?![a-z])"#)
        let clean=lines.map{$0.applyingTransform(.fullwidthToHalfwidth,reverse:false) ?? $0}
        var result=[OptionGB]()
        for (i,t) in clean.enumerated() {
            let matches=rx.matches(in:t,range:NSRange(t.startIndex...,in:t))
            for m in matches {
                let range=Range(m.range,in:t)!
                let raw=String(t[Range(m.range(at:1),in:t)!])
                let unit=String(t[Range(m.range(at:2),in:t)!]).uppercased()
                guard let n=Double(raw.replacingOccurrences(of:",",with:".")) else{continue}
                let amount=n/(unit.hasPrefix("M") ? 1000:unit.hasPrefix("K") ? 1000000:1)
                let before=String(t[..<range.lowerBound].suffix(12)),after=String(t[range.upperBound...].prefix(6))
                let prev=i>0 ? clean[i-1]:"", next=i+1<clean.count ? clean[i+1]:""
                let near=before+after
                let context=near.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? String(prev.suffix(16))+" "+String(next.prefix(13)):near
                func has(_ text:String,_ words:[String])->Bool {words.contains(where:{text.contains($0)})}
                let flow=["流量","通用","剩余","余量","套餐","定向","可用","全国","国内","已用","剩下","结转"]
                guard has(context+prev+next,flow) else{continue}
                if (unit=="G" || unit=="M") && (raw=="5" || raw=="4") && (after.hasPrefix("网") || after.hasPrefix("套餐") || after.hasPrefix("服务")) {continue}
                var score=0
                if has(context,["通用","国内通用","全国通用"]) {score+=5}
                if has(context,["剩余","余量","可用","剩下","还剩"]) {score+=5}
                if has(context,["定向","专属","夜间","闲时","已用","已使用","合计","总量","上限","已消耗"]) {score-=12}
                if has(context,["流量表","预警","每天","预估","估算","重置","校准","今天","本周期"]) {score-=12}
                let label=context.replacingOccurrences(of:"[0-9]{5,}",with:"•••",options:.regularExpression).trimmingCharacters(in:.whitespacesAndNewlines)
                result.append(OptionGB(value:amount,original:String(t[range]),label:label.isEmpty ? "请核对截图中的项目":label,score:score))
            }
        }
        return result.sorted{$0.score > $1.score}
    }
    static func recognize(_ data:Data)throws->[OptionGB] {
        guard let src=CGImageSourceCreateWithData(data as CFData,nil),
              let img=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:3500] as CFDictionary) else {throw CocoaError(.fileReadCorruptFile)}
        let req=VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.recognitionLanguages=["zh-Hans","en-US"]
        req.usesLanguageCorrection=true
        try VNImageRequestHandler(cgImage:img,options:[:]).perform([req])
        let items=(req.results ?? []).compactMap { x -> (CGRect,String)? in
            guard let text=x.topCandidates(1).first?.string else{return nil}
            return (x.boundingBox,text)
        }.sorted{$0.0.midY > $1.0.midY}
        var groups=[[(CGRect,String)]]()
        for row in items {
            if let last=groups.last?.first,abs(row.0.midY-last.0.midY)<max(0.004,min(row.0.height,last.0.height)*0.52) {groups[groups.count-1].append(row)}
            else {groups.append([row])}
        }
        let lines=groups.map { $0.sorted{$0.0.minX<$1.0.minX}.map{$0.1}.joined(separator:" ") }
        let text=lines.joined()
        if text.contains("预警设置") && (text.contains("每天总量") || text.contains("测试提醒")) {return []}
        var merged=[String]()
        for line in lines {
            if ["GB","MB","G","M"].contains(line.uppercased()),let prev=merged.last,prev.last?.isNumber==true {merged[merged.count-1]+=line}
            else {merged.append(line)}
        }
        return extract(merged)
    }
}
struct ReadBalance:View {
    @Binding var text:String
    @Binding var closeClear:Bool
    @State private var busy=false
    @State private var options=[OptionGB]()
    @State private var hint="仅读取所选图片，在本机识别，不保存原图。"
    @State private var selected:UUID?
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Button{pick()}label:{Label("导入截图",systemImage:"photo.on.rectangle")}.disabled(busy)
                Button{paste()}label:{Label("粘贴截图",systemImage:"doc.on.clipboard")}.disabled(busy)
                if busy {ProgressView().controlSize(.small)}
            }
            Text(hint).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if !options.isEmpty {
                ForEach(options){ o in
                    Button{
                        text=num(o.value);closeClear=false;selected=o.id
                        hint="已填入 "+text+" GB，请核对数值并点「保存」。"
                    } label:{
                        HStack {
                            Image(systemName:selected==o.id ? "checkmark.circle.fill":"circle").foregroundStyle(Color.accentColor)
                            Text(o.label).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer()
                            Text(o.original).fontWeight(.semibold).monospacedDigit()
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.vertical,2)
                }
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    func pick(){
        let p=NSOpenPanel()
        p.allowedContentTypes=[.image];p.allowsMultipleSelection=false;p.canChooseDirectories=false;p.prompt="识别余额"
        guard p.runModal() == .OK,let url=p.url else{return}
        load(try? Data(contentsOf:url,options:.mappedIfSafe))
    }
    func paste(){
        let pb=NSPasteboard.general
        if let image=pb.data(forType:.png) ?? pb.data(forType:.tiff){load(image);return}
        if let url=(pb.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL])?.first,
           let type=UTType(filenameExtension:url.pathExtension),type.conforms(to:.image){load(try? Data(contentsOf:url,options:.mappedIfSafe));return}
        hint="剪贴板中没有图片。请复制截图或选「导入截图」。"
    }
    func load(_ data:Data?) {
        selected=nil;options=[]
        guard let data,!data.isEmpty else{hint="无法读取这张图片，请换一张。";return}
        busy=true;hint="正在本机识别流量数值…"
        DispatchQueue.global(qos:.userInitiated).async {
            let results=try? Reader.recognize(data)
            DispatchQueue.main.async {
                busy=false;options=results ?? []
                hint=options.isEmpty ? "没找到带单位的流量余额，请截取「通用流量剩余」区域或手动填写。":"请点选通用流量剩余值，排除已用、定向和套餐总量。MB 按 1000 进位换算。"
            }
        }
    }
}
