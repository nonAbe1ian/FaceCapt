import Foundation
import CoreGraphics
import CoreText

func showTurns(_ model:DeniaModel,_ atlas:[CGContext]) throws {
    let w=499,h=460,aa=2
    let sheet=bitmap(5*w,2*h+66)
    sheet.setFillColor(rgba(0xf9f7ff));sheet.fill(CGRect(x:0,y:0,width:sheet.width,height:sheet.height))
    let poses=[-30.0,-15.0,0,15.0,30.0]
    for (j,a) in poses.enumerated() {
        let label=NSAttributedString(string:(a>0 ? "+":"")+String(Int(a))+"°",attributes:[
            NSAttributedString.Key(kCTFontAttributeName as String):CTFontCreateWithName("HelveticaNeue-Medium" as CFString,26,nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String):rgba(0x4a406e)])
        let line=CTLineCreateWithAttributedString(label)
        let width=CTLineGetTypographicBounds(line,nil,nil,nil)
        sheet.textPosition=CGPoint(x:CGFloat(j*w)+CGFloat(w)/2-width/2,y:24)
        CTLineDraw(line,sheet)
        for row in 0...1 {
            var p=Pose()
            p[.yaw]=a
            if row==1 {
                p[.eyeX]=a/39;p[.open]=0.44;p[.form]=0.8;p[.roll] = -a*0.46
                p[.pitch] = -a*0.28;p[.blush]=0.74
                p[.eyeL]=0.74;p[.eyeR]=0.74
            }
            model.update(p)
            let dst=bitmap(w*aa,h*aa),mask=bitmap(w*aa,h*aa)
            for n in model.order {
                drawTriangles(model.handle,Int32(n),Float(1240*aa),Float(w),Float(313*aa),
                         Int32(w*aa),Int32(h*aa),atlas[model.pages[n]].data!.assumingMemoryBound(to:UInt8.self),
                         dst.data!.assumingMemoryBound(to:UInt8.self),mask.data!.assumingMemoryBound(to:UInt8.self),
                         model.masking.contains(n) ? 1:0)
            }
            let rect=CGRect(x:j*w+3,y:66+(1-row)*h,width:w-6,height:h-6)
            sheet.interpolationQuality = .high
            sheet.draw(dst.makeImage()!,in:rect)
        }
    }
    try savePNG(sheet.makeImage()!,to:URL(fileURLWithPath:"Review/Profile.png"))
}
