import Foundation
import AppKit
import CoreGraphics
import ImageIO
import Metal
#if canImport(FaceCaptKit)
import FaceCaptKit
#endif

private func storeImage(_ image:CGImage,_ name:String) {
    let f=URL(fileURLWithPath:"Review/"+name+".png")
    let d=CGImageDestinationCreateWithURL(f as CFURL,"public.png" as CFString,1,nil)!
    CGImageDestinationAddImage(d,image,nil)
    precondition(CGImageDestinationFinalize(d))
}

private func getImage(_ path:String)->CGImage {
    let r=CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil)!
    return CGImageSourceCreateImageAtIndex(r,0,nil)!
}
private let ink=NSColor(0x302842),violet=NSColor(0x7454ba),soft=NSColor(0x716987)
private struct Canvas {
    let w,h:Int
    let c:CGContext
    init(_ width:Int,_ height:Int,_ title:String,_ sub:String) {
        w=width;h=height
        c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                    space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x:0,y:CGFloat(h));c.scaleBy(x:1,y:-1)
        c.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(cgContext:c,flipped:true)
        NSColor(0xfaf9ff).setFill();CGRect(x:0,y:0,width:w,height:h).fill()
        textLine("FACECAPT   /   DENIA",CGRect(x:48,y:24,width:810,height:28),16,.bold,violet,.left,spacing:2.2)
        textLine(title,CGRect(x:45,y:52,width:CGFloat(w)*0.51,height:70),40,.bold,ink)
        textLine(sub,CGRect(x:CGFloat(w)*0.43,y:66,width:CGFloat(w)*0.57-49,height:48),19,.medium,soft,.right)
    }
    func place(_ img:CGImage,_ box:CGRect) {
        c.saveGState()
        let path=NSBezierPath(roundedRect:box,xRadius:14,yRadius:14)
        path.addClip()
        NSColor(0xe8e5fa).setFill();box.fill()
        c.translateBy(x:box.minX,y:box.maxY);c.scaleBy(x:1,y:-1)
        c.draw(img,in:CGRect(origin:.zero,size:box.size))
        c.restoreGState()
    }
    func end(_ name:String) {
        NSGraphicsContext.restoreGraphicsState()
        storeImage(c.makeImage()!,name)
    }
}

private func finishBoard() {
    let canvas=Canvas(1620,1118,"立绘去噪对照","gpt-anime-denoise   /   80%  ·  L0 0.0006   /   局部保护")
    for (i,path) in ["Artwork/Original/Denia.png","Artwork/Denia.png"].enumerated() {
        let img=getImage(path)
        let x=48.0+774*Double(i)
        textLine(i==0 ? "原始立绘":"模型用图",CGRect(x:x,y:132,width:345,height:36),23,.semibold,i==0 ? ink:violet)
        for (id,y) in [180.0,623.0].enumerated() {
            let area=id==0 ? CGRect(x:362,y:317,width:523,height:302):CGRect(x:129,y:910,width:523,height:302)
            let clip=img.cropping(to:area)!
            canvas.place(clip,CGRect(x:x,y:y,width:750,height:432))
        }
    }
    textLine("保留透明边缘、虹膜高光、腮红排线和针织纹理。两列使用相同裁切和比例。",CGRect(x:48,y:1064,width:1520,height:38),18,.medium,soft)
    canvas.end("Denoise")
}

@main struct Continuity {
    static func main() throws {
        finishBoard()
        let engine=try MetalRenderer(directory:URL(fileURLWithPath:"Model/Denia"))
        let w=1216,h=1293
        let tex=try engine.target(w,h)
        let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                        space:CGColorSpace(name:CGColorSpace.sRGB)!,
                        bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue)!
        let rows=[("眨眼",[24,25,26,27,30]),("单眼笑",[50,52,53,54,56]),("圆唇",[151,155,158,161,165]),("笑眼",[229,231,232,233,236])]
        let all=Set(rows.flatMap{$0.1})
        var clips=[Int:CGImage]()
        var minHead=255,minChest=255,headHoles=0,chestHoles=0,total=0
        var head=[SIMD2<Double>]()
        for y in stride(from:428,through:665,by:2) { for x in stride(from:496,through:740,by:2) {
            let xx=Double(x),yy=Double(y)
            let ellipse=pow((xx-618)/120,2)+pow((yy-531)/102,2)
            if ellipse<=1 || (x>=590 && x<=647 && y>=590) {head.append([xx,yy])}
        }}
        let seq=Demo.sequence()
        for (index,p) in seq.enumerated() {
            try autoreleasepool {
                let cmd=try engine.render(p,to:tex,framing:.reference)
                cmd.waitUntilCompleted()
                if let err=cmd.error {throw err}
                engine.read(tex,into:c.data!)
                let a = -p[.roll]*0.52*Double.pi/180
                let cs=cos(a),sn=sin(a)
                func project(_ pt:SIMD2<Double>)->(Int,Int) {
                    let x=pt.x-620+26*p[.yaw]/30,y=pt.y-658-14*p[.pitch]/30
                    return (Int((620+cs*x-sn*y).rounded()),Int((658+sn*x+cs*y).rounded()))
                }
                let pixels=c.data!.assumingMemoryBound(to:SIMD4<UInt8>.self)
                for pin in head {
                    let (x,y)=project(pin)
                    let alpha=Int(pixels[y*w+x].w)
                    minHead=min(minHead,alpha);total+=1
                    if alpha<190 {headHoles+=1}
                }
                for y in stride(from:838,to:1288,by:3) { for x in stride(from:361,to:873,by:3) {
                    let alpha=Int(pixels[y*w+x].w)
                    minChest=min(minChest,alpha);total+=1
                    if alpha<190 {chestHoles+=1}
                }}
                if all.contains(index) {
                    let (x,y)=project([620,536])
                    let region=CGRect(x:x-210,y:y-162,width:420,height:324)
                    clips[index]=c.makeImage()!.cropping(to:region)!
                }
            }
        }
        // Build a contact sheet of real output pixels. Frame numbers match
        // the one-based transport. Nothing is interpolated for this board.
        let canvas=Canvas(2070,1630,"中间帧检查","四段表情    ·    下方数字对应应用演示帧号    ·    30 FPS")
        for (i,row) in rows.enumerated() {
            let y=143.0+Double(i)*368
            for (j,number) in row.1.enumerated() {
                let x=48.0+Double(j)*398
                canvas.place(clips[number]!,CGRect(x:x,y:y,width:382,height:295))
                textLine(row.0,CGRect(x:x+6,y:y+302,width:222,height:39),20,.semibold,ink)
                textLine(String(format:"%03d / 360",number+1),CGRect(x:x+226,y:y+302,width:150,height:39),
                         18,.medium,violet,.right,digits:true)
            }
        }
        canvas.end("Inbetweens")
        let report:[String:Any]=["frames":seq.count,"samples":total,
             "minimumAlphaFace":minHead,"minimumAlphaTorso":minChest,
             "alphaBelow190Face":headHoles,"alphaBelow190Torso":chestHoles,
             "contactSheetFrames":all.map{$0+1}.sorted()]
        print(report)
        let json=try JSONSerialization.data(withJSONObject:report,options:[.sortedKeys,.prettyPrinted])
        try json.write(to:URL(fileURLWithPath:"Review/Frames.json"))
        if headHoles>0 || chestHoles>0 {exit(2)}
    }
}
