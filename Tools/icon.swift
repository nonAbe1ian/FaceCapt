import Foundation
import CoreGraphics
import ImageIO

let space=CGColorSpace(name:CGColorSpace.sRGB)!
func hue(_ rgb:Int,_ opacity:CGFloat=1) -> CGColor {
    CGColor(colorSpace:space,components:[Double((rgb>>16)&255)/255,Double((rgb>>8)&255)/255,Double(rgb&255)/255,opacity])!
}
func draw(_ n:Int) -> CGImage {
    let c=CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,space:space,
                    bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x:Double(n)/1024,y:Double(n)/1024)
    let shape=CGPath(roundedRect:CGRect(x:96,y:96,width:832,height:832),cornerWidth:198,cornerHeight:198,transform:nil)
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:Double(n)*0.018),blur:Double(n)*0.041,color:hue(0x271855,0.32))
    c.addPath(shape); c.setFillColor(hue(0x5149cf)); c.fillPath()
    c.restoreGState()
    c.addPath(shape); c.clip()
    let gradient=CGGradient(colorsSpace:space,colors:[hue(0x8fa4ff),hue(0x7960dc),hue(0x46249b)] as CFArray,
                            locations:[0,0.47,1])!
    c.drawLinearGradient(gradient,start:CGPoint(x:256,y:940),end:CGPoint(x:760,y:40),options:[.drawsAfterEndLocation])
    let blush=CGGradient(colorsSpace:space,colors:[hue(0xffaed4,0.98),hue(0xffaacc,0)] as CFArray,locations:[0,1])!
    let corner=CGPoint(x:864,y:931)
    c.drawRadialGradient(blush,startCenter:corner,startRadius:0,endCenter:corner,endRadius:656,options:[])
    c.addPath(shape); c.setLineWidth(12); c.setStrokeColor(hue(0xffffff,0.24)); c.strokePath()
    c.setStrokeColor(hue(0xffffff))
    c.setLineWidth(51);c.setLineCap(.round);c.setLineJoin(.round)
    for sx in [-1,1] { for sy in [-1,1] {
        if sx==1 && sy==1 {continue}
        c.saveGState(); c.translateBy(x:512,y:512);c.scaleBy(x:CGFloat(sx),y:CGFloat(sy))
        c.move(to:CGPoint(x:266,y:122))
        c.addLine(to:CGPoint(x:266,y:168))
        c.addQuadCurve(to:CGPoint(x:168,y:266),control:CGPoint(x:266,y:266))
        c.addLine(to:CGPoint(x:122,y:266))
        c.strokePath(); c.restoreGState()
    }}
    c.setLineWidth(46)
    for x:CGFloat in [399,625] {
        c.move(to:CGPoint(x:x,y:569)); c.addLine(to:CGPoint(x:x,y:518)); c.strokePath()
    }
    c.move(to:CGPoint(x:414,y:429)); c.addQuadCurve(to:CGPoint(x:610,y:429),control:CGPoint(x:512,y:344)); c.strokePath()
    c.translateBy(x:714,y:716)
    c.move(to:CGPoint(x:0,y:149))
    for _ in 0..<4 {
        c.addCurve(to:CGPoint(x:149,y:0),control1:CGPoint(x:26,y:48),control2:CGPoint(x:43,y:24))
        c.rotate(by:-CGFloat.pi/2)
    }
    c.closePath(); c.setFillColor(hue(0xffebf5)); c.fillPath()
    return c.makeImage()!
}
for size in [16,32,128,256,512] {
    for multiplier in [1,2] {
        let suffix=multiplier==2 ? "@2x":""
        let url=URL(fileURLWithPath:"Build/FaceCapt.iconset/icon_\(size)x\(size)\(suffix).png")
        let writer=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(writer,draw(size*multiplier),nil)
        precondition(CGImageDestinationFinalize(writer))
    }
}
