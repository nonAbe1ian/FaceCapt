import Foundation
import CoreGraphics
import CoreText

/// Use identical view, face and lighting to compare the four gesture cels.
func gestureProof(_ model:DeniaModel,_ atlas:[CGContext]) throws {
    let w=514,h=692,aa=2,gap=12
    let sheet=bitmap(w*4+gap*5,h+gap*2+68)
    sheet.setFillColor(rgba(0xfaf9ff))
    sheet.fill(CGRect(x:0,y:0,width:sheet.width,height:sheet.height))
    let poses:[(HandSign,HandSign,String)]=[(.peace,.relaxed,"比耶"),(.relaxed,.tinyHeart,"指尖心"),
                                      (.heart,.heart,"双手比心"),(.palm,.relaxed,"张掌")]
    for (j,signs) in poses.enumerated() {
        var pose=Pose()
        pose[.form]=0.72;pose[.blush]=0.68;pose[.open]=0.13
        pose.setHands(right:signs.0,left:signs.1)
        model.update(pose)
        let dst=bitmap(w*aa,h*aa),mask=bitmap(w*aa,h*aa)
        let k=Float(h*aa)/1748
        for n in model.order {
            drawTriangles(model.handle,Int32(n),1240*k,Float(w*aa)*0.5,695*k,
                    Int32(w*aa),Int32(h*aa),atlas[model.pages[n]].data!.assumingMemoryBound(to:UInt8.self),
                    dst.data!.assumingMemoryBound(to:UInt8.self),mask.data!.assumingMemoryBound(to:UInt8.self),
                    model.masking.contains(n) ? 1:0)
        }
        let x=j*(w+gap)+gap
        let rect=CGRect(x:x,y:68+gap,width:w,height:h)
        sheet.setFillColor(rgba(0xeceaff));sheet.fill(rect)
        sheet.interpolationQuality = .high
        sheet.draw(dst.makeImage()!,in:rect)
        let label=NSAttributedString(string:signs.2,attributes:[
            NSAttributedString.Key(kCTFontAttributeName as String):CTFontCreateWithName("PingFangSC-Medium" as CFString,29,nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String):rgba(0x4a406e)])
        let line=CTLineCreateWithAttributedString(label)
        let width=CTLineGetTypographicBounds(line,nil,nil,nil)
        sheet.textPosition=CGPoint(x:rect.midX-width*0.5,y:28)
        CTLineDraw(line,sheet)
    }
    try savePNG(sheet.makeImage()!,to:URL(fileURLWithPath:"Review/Gestures.png"))
}
