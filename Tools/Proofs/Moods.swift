import Foundation
import CoreGraphics
import CoreText

/// Each panel is a fresh render from the runtime MOC and atlases. No source
/// drawing or retouching is used for these contact sheets.
func moodProof(_ model:DeniaModel,_ atlas:[CGContext]) throws {
    let w=448,h=400,gap=14,title=62,aa=2
    let sheet=bitmap(5*(w+gap)+gap,2*(h+title+gap)+gap)
    let menu=bitmap(216*3,132*3)
    menu.interpolationQuality = .high
    sheet.setFillColor(rgba(0xf8f7ff))
    sheet.fill(CGRect(x:0,y:0,width:sheet.width,height:sheet.height))
    let atlasPixels=atlas.map { $0.data!.assumingMemoryBound(to:UInt8.self) }
    for m in Mood.allCases {
        let i=m.rawValue
        let x=gap+i%5*(w+gap),y=gap+(1-i/5)*(h+title+gap)
        model.update(m.apply(to:Pose()))
        let dst=bitmap(w*aa,h*aa),mask=bitmap(w*aa,h*aa)
        for n in model.order {
            drawTriangles(model.handle,Int32(n),Float(1240*aa),Float(w*aa)/2,Float(255*aa),
                Int32(w*aa),Int32(h*aa),atlasPixels[model.pages[n]],
                dst.data!.assumingMemoryBound(to:UInt8.self),mask.data!.assumingMemoryBound(to:UInt8.self),
                model.masking.contains(n) ? 1:0)
        }
        if i>0 {
            let clip=dst.makeImage()!.cropping(to:CGRect(x:8*aa,y:56*aa,width:432*aa,height:264*aa))!
            menu.draw(clip,in:CGRect(x:(i-1)%3*216,y:(2-(i-1)/3)*132,width:216,height:132))
        }
        sheet.saveGState()
        sheet.addPath(CGPath(roundedRect:CGRect(x:x,y:y+title,width:w,height:h),
                             cornerWidth:14,cornerHeight:14,transform:nil))
        sheet.clip()
        sheet.interpolationQuality = .high
        sheet.draw(dst.makeImage()!,in:CGRect(x:x,y:y+title,width:w,height:h))
        sheet.restoreGState()
        let label=NSAttributedString(string:m.title+"    ⌘"+String(i),attributes:[
            NSAttributedString.Key(kCTFontAttributeName as String):CTFontCreateWithName("PingFangSC-Medium" as CFString,26,nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String):rgba(0x49416d)])
        let line=CTLineCreateWithAttributedString(label)
        let width=CTLineGetTypographicBounds(line,nil,nil,nil)
        sheet.textPosition=CGPoint(x:CGFloat(x+w/2)-width/2,y:CGFloat(y+18))
        CTLineDraw(line,sheet)
    }
    try savePNG(sheet.makeImage()!,to:URL(fileURLWithPath:"Review/Expressions.png"))
    try savePNG(menu.makeImage()!,to:URL(fileURLWithPath:"Resources/MoodStrip.png"))
}
