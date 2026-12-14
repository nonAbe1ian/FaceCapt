import Foundation
import CoreGraphics
import ImageIO

private let paperW=Int(canvasWidth),paperH=Int(canvasHeight)
private typealias RGBA=SIMD4<UInt8>
private extension Data {
    mutating func word(_ n:Int) {
        var v=UInt16(truncatingIfNeeded:n).bigEndian
        Swift.withUnsafeBytes(of:&v) { append(contentsOf:$0) }
    }
    mutating func long(_ n:Int) {
        var v=UInt32(truncatingIfNeeded:n).bigEndian
        Swift.withUnsafeBytes(of:&v) { append(contentsOf:$0) }
    }
    mutating func ascii(_ t:String) { append(contentsOf:t.utf8) }
    mutating func pad(_ block:Int) { while count%block != 0 {append(0)} }
    mutating func sized(_ bytes:Data) { long(bytes.count); append(bytes) }
    mutating func tagged(_ key:String,_ bytes:Data) {
        ascii("8BIM"+key); sized(bytes)
        if bytes.count%2>0 {append(0)}
    }
}

private struct Cut {
    let mesh:Mesh
    let name:String
    let visible,clipped:Bool
    let bitmap:CGContext
    let file:String
    var patch:Patch {mesh.patch}
    var ink:UnsafeMutablePointer<RGBA> { bitmap.data!.assumingMemoryBound(to:RGBA.self) }

    func appendRecord(_ index:Int,_ data:inout Data,_ layers:inout Data) {
        let p=patch, size=p.w*p.h
        for n in [p.y+marginY,p.x+marginX,p.y+marginY+p.h,p.x+marginX+p.w] { data.long(n) }
        data.word(4)
        for channel in [-1,0,1,2] { data.word(channel);data.long(size+2) }
        data.ascii("8BIMnorm")
        data.append(255)
        data.append(clipped ? 1:0)
        data.append(visible ? 0:2)
        data.append(0)
        var extra=Data()
        extra.long(0);extra.long(0)
        extra.append(UInt8(mesh.id.utf8.count));extra.ascii(mesh.id);extra.pad(4)
        var unicode=Data()
        unicode.long(name.utf16.count)
        for ch in name.utf16 {unicode.word(Int(ch))}
        extra.tagged("luni",unicode)
        var layerID=Data()
        layerID.long(index+1)
        extra.tagged("lyid",layerID)
        data.sized(extra)
        var channelData=[UInt8](repeating:0,count:size)
        let pixels=ink
        for channel in [3,0,1,2] {
            layers.word(0)
            for i in 0..<size {
                let pixel=pixels[i]
                let alpha=Int(pixel.w)
                if channel==3 {channelData[i]=pixel.w}
                else if alpha==0 {channelData[i]=0}
                else {channelData[i]=UInt8(clamping:(Int(pixel[channel])*255+alpha/2)/alpha)}
            }
            layers.append(contentsOf:channelData)
        }
    }
}

private func archivePSD(_ stack:[Cut],_ url:URL) throws {
    var psd=Data(),info=Data(),channels=Data()
    psd.ascii("8BPS"); psd.word(1);psd.append(Data(count:6))
    psd.word(4);psd.long(paperH);psd.long(paperW);psd.word(8);psd.word(3)
    psd.long(0)
    var resources=Data()
    if let profile=srgb.copyICCData() as Data? {
        resources.ascii("8BIM");resources.word(1039);resources.word(0)
        resources.sized(profile);resources.pad(2)
    }
    psd.sized(resources)
    info.word(-stack.count)
    // PSD serializes from the bottom toward the foreground.
    let canvas=bitmap(paperW,paperH)
    for (i,cut) in stack.enumerated() {
        cut.appendRecord(i,&info,&channels)
        if !cut.visible {continue}
        let p=cut.patch
        let box=CGRect(x:p.x+marginX,y:paperH-marginY-p.y-p.h,width:p.w,height:p.h)
        canvas.saveGState()
        if let mask=cut.mesh.mask {
            let base=stack[mask]
            let b=base.patch
            canvas.clip(to:CGRect(x:b.x+marginX,y:paperH-marginY-b.y-b.h,width:b.w,height:b.h),mask:base.bitmap.makeImage()!)
        }
        canvas.draw(cut.bitmap.makeImage()!,in:box)
        canvas.restoreGState()
    }
    info.append(channels);info.pad(2)
    var section=Data()
    section.sized(info);section.long(0)
    psd.sized(section)
    // The compatibility preview is the actual neutral composition of this
    // stack, using Photoshop's white matte for the merged RGB planes.
    psd.word(0)
    let merged=canvas.data!.assumingMemoryBound(to:RGBA.self)
    for k in 0..<4 {
        for i in 0..<(paperW*paperH) {
            let pixel=merged[i]
            psd.append(k==3 ? pixel.w:UInt8(clamping:Int(pixel[k])+255-Int(pixel.w)))
        }
    }
    try psd.write(to:url,options:.atomic)
}

extension Puppet {
    func layerArchive(_ art:Art,at path:URL) throws {
        let fm=FileManager.default
        try fm.createDirectory(at:path.appendingPathComponent("Layers"),withIntermediateDirectories:true)
        var stack=[Cut](), manifest=[[String:Any]]()
        for (index,m) in meshes.enumerated() {
            let p=m.patch
            let c=bitmap(p.w,p.h)
            let buf=c.data!.assumingMemoryBound(to:RGBA.self)
            let eye=eyes.first {m.id=="Sclera"+$0.side}
            art.pixels(p) { i,j,x,y in
                let b=(j-p.y)*p.w+i-p.x
                buf[b]=RGBA(art.sample(p,i,j))
            }
            let neutral=m.keys.keys.firstIndex { pose in m.keys.axes.allSatisfy { pose[$0]==$0.rest } }!
            let visible=m.opacity[neutral]>0.5
            let name=m.id
            let filename="Layers/"+name+".png"
            try savePNG(c.makeImage()!,to:path.appendingPathComponent(filename))
            if let eye {
                // In the atlas the two-pixel bleed is hidden by the ArtMesh.
                // In a PSD its neutral aperture becomes the clipping base.
                art.pixels(p) {i,j,x,y in
                    let d=min(x-eye.x0,eye.x1-x,y-guide(eye.top,x)+0.65,guide(eye.bottom,x)+0.65-y)
                    let b=(j-p.y)*p.w+i-p.x
                    if d<0.5 {buf[b]=RGBA((Ink(buf[b])*clamp(d+0.5)).rounded(.toNearestOrAwayFromZero))}
                }
            }
            stack.append(Cut(mesh:m,name:name,visible:visible,clipped:m.mask != nil,bitmap:c,file:filename))
            let parent=m.parent<0 ? "Canvas":(m.parent==0 ? "Tilt":warps[m.parent-1].id)
            var desc:[String:Any]=["id":m.id,"z":index,"file":filename,"part":m.group.rawValue,"visible":visible,
                "x":p.x+marginX,"y":p.y+marginY,"texture":p.page,"width":p.w,"height":p.h,"parent":parent,
                "parameters":m.keys.axes.map(\.rawValue)]
            if let mask=m.mask {desc["clippedTo"]=meshes[mask].id}
            manifest.append(desc)
        }
        let meta:[String:Any]=["width":paperW,"height":paperH,"origin":"top-left","order":"back-to-front",
                               "layers":manifest,"deformers":warps.map(\.id)]
        let json=try JSONSerialization.data(withJSONObject:meta,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
        try json.write(to:path.appendingPathComponent("layers.json"),options:.atomic)
        try archivePSD(stack,path.appendingPathComponent("Denia.psd"))
    }

    /// Optional project-local PNG overrides. Missing files retain their authored
    /// cuts. Refuse accidental cropping instead of silently scaling the painting.
    func applyEdits(_ art:Art,directory:URL) throws {
        var changed=0
        for m in meshes {
            let p=m.patch
            let url=directory.appendingPathComponent(m.id+".png")
            guard FileManager.default.fileExists(atPath:url.path) else {continue}
            guard let source=CGImageSourceCreateWithURL(url as CFURL,nil),
                  let img=CGImageSourceCreateImageAtIndex(source,0,nil),img.width==p.w,img.height==p.h else {
                throw NSError(domain:"FaceCapt",code:1,userInfo:[NSLocalizedDescriptionKey:
                   "Expected a \(p.w) × \(p.h) PNG for \(m.id)"])
            }
            let c=bitmap(p.w,p.h)
            c.draw(img,in:CGRect(x:0,y:0,width:p.w,height:p.h))
            let data=c.data!.assumingMemoryBound(to:RGBA.self)
            art.pixels(p) {i,j,_,_ in art.place(p,i,j,Ink(data[(j-p.y)*p.w+i-p.x]))}
            changed+=1
        }
        if changed==0 {throw CocoaError(.fileReadNoSuchFile)}
        print("Loaded \(changed) PNG overrides")
    }
}
