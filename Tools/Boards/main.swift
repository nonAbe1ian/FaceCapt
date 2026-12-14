import AppKit
import CoreGraphics
import ImageIO

let scale=1.5
let w=1456.0,h=984.0
let context=CGContext(data:nil,width:Int(w*scale),height:Int(h*scale),bitsPerComponent:8,bytesPerRow:Int(w*scale)*4,
    space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
context.translateBy(x:0,y:h*scale)
context.scaleBy(x:scale,y:-scale)
context.interpolationQuality = .high
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current=NSGraphicsContext(cgContext:context,flipped:true)

func read(_ path:String)->CGImage {
    let s=CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil)!
    return CGImageSourceCreateImageAtIndex(s,0,nil)!
}
func draw(_ image:CGImage,_ box:CGRect) {
    context.saveGState()
    context.translateBy(x:box.minX,y:box.maxY); context.scaleBy(x:1,y:-1)
    context.draw(image,in:CGRect(origin:.zero,size:box.size))
    context.restoreGState()
}
func trimmed(_ id:String) -> CGImage {
    let img=read("Editable/Layers/"+id+".png")
    let a=CGContext(data:nil,width:img.width,height:img.height,bitsPerComponent:8,bytesPerRow:img.width*4,
                    space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    a.draw(img,in:CGRect(x:0,y:0,width:img.width,height:img.height))
    let data=a.data!.assumingMemoryBound(to:SIMD4<UInt8>.self)
    var l=img.width,t=img.height,r=0,b=0
    for y in 0..<img.height {for x in 0..<img.width where data[y*img.width+x].w>30 {
        l=min(l,x); t=min(t,y);r=max(r,x);b=max(b,y)
    }}
    return img.cropping(to:CGRect(x:l,y:t,width:r-l+1,height:b-t+1))!
}
let white=NSColor(0xfbfaff)
let ink=NSColor(0x322948),violet=NSColor(0x7356c2),accent=NSColor(0xd45c94)
let faint=NSColor(0x7b728f)
white.setFill();CGRect(x:0,y:0,width:w,height:h).fill()
let panel=CGRect(x:0,y:0,width:594,height:h)
context.saveGState();context.clip(to:panel)
StageArt.sky(context,panel)
StageArt.star(context,CGPoint(x:54,y:58),14,violet.cgColor)
StageArt.star(context,CGPoint(x:66,y:49),6.5,accent.cgColor)
textLine("FACECAPT   /   DENIA",CGRect(x:86,y:39,width:409,height:40),14,.bold,violet,.left,spacing:2.8)
textLine("达妮娅",CGRect(x:39,y:92,width:223,height:67),52,.bold,ink,.left,spacing:4.8)
textLine("蓝铃午梦",CGRect(x:243,y:111,width:182,height:40),22,.medium,violet,.left,spacing:5)
let art=read("Artwork/Denia.png")
let width=764.0
let height=width*1293/1216
draw(art,CGRect(x:(panel.width-width)/2,y:h-height,width:width,height:height))
context.restoreGState()
let x=636.0
textLine("头发与饰品分层",CGRect(x:x,y:31,width:434,height:52),32,.bold,ink,.left,spacing:1.1)
textLine("原画裁片节选",CGRect(x:1130,y:44,width:281,height:30),15,.medium,faint,.right,spacing:1.2)
let count=try FileManager.default.contentsOfDirectory(atPath:"Editable/Layers").filter { $0.hasSuffix(".png") }.count
textLine("全模型共 \(count) 层    ·    \(Axis.allCases.count) 个参数    ·    2 张 2048 × 2048 贴图",
         CGRect(x:x,y:84,width:728,height:30),16,.medium,faint)
func row(_ n:Int,_ name:String,_ y:Double,_ height:Double,_ items:[(String,String)]) {
    let length=776.0
    textLine(String(format:"%02d",n),CGRect(x:x,y:y,width:38,height:28),15,.bold,violet,.left,digits:true)
    textLine(name,CGRect(x:x+33,y:y,width:188,height:28),18,.semibold,ink,.left,spacing:0.35)
    let offset=36+Double(name.count)*18.6+14
    segment(CGPoint(x:x+offset,y:y+15),CGPoint(x:x+length,y:y+15),NSColor(0xe3dff0),1)
    let slot=(length+12)/Double(items.count)
    for (i,item) in items.enumerated() {
        let box=CGRect(x:x+Double(i)*slot,y:y+42,width:slot-12,height:height)
        rounded(box,16,NSColor(n==2 ? 0xf1ebf7:0xecebf8))
        let img=trimmed(item.0)
        let k=min((box.width-28)/Double(img.width),(box.height-54)/Double(img.height))
        let iw=Double(img.width)*k,ih=Double(img.height)*k
        draw(img,CGRect(x:box.midX-iw/2,y:box.midY-14-ih/2,width:iw,height:ih))
        textLine(item.1,CGRect(x:box.minX,y:box.maxY-38,width:box.width,height:27),15,.medium,ink,.center)
    }
}
row(1,"呆毛与发饰",146,163,[("AhogeRoot","发根"),("AhogeArc","弧段"),("AhogeTip","发尖"),("BluebellPin","星形发夹"),("RibbonKnot","结心")])
row(2,"额发与鬓发",382,190,[("FringeR","右刘海"),("Forelock","中央刘海"),("FringeL","左刘海"),("CheekLockL","脸侧发梢"),("FlyawayHigh","外侧细发")])
row(3,"长发与卷发",644,242,[("LongWaveR","主波浪"),("LongTipR","长发末梢"),("ReturnLoopL","后方回卷"),("FilamentR","细发丝"),("RingletL","螺旋上段"),("SpiralTipL","螺旋发梢")])
textLine("左右按角色自身区分。裁片分别放大，保留透明背景。",CGRect(x:x,y:940,width:764,height:24),13,.medium,faint)
NSGraphicsContext.restoreGraphicsState()
let dest=CGImageDestinationCreateWithURL(URL(fileURLWithPath:"Review/Layers.png") as CFURL,"public.png" as CFString,1,nil)!
CGImageDestinationAddImage(dest,context.makeImage()!,nil)
precondition(CGImageDestinationFinalize(dest))
