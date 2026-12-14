import Foundation
import CoreGraphics
import CoreText

/// Compare live-solver output with two clearly separated sources. No mood
/// selections are applied to the recorded or the controlled input.
func trackingProof(_ model:DeniaModel,_ atlas:[CGContext]) throws {
    let recognized=try TrackingReplay.load("Recognized")
    let injected=try TrackingReplay.load("FaceSignals")
    let cols=4,w=448,h=388,gap=16,title=58,margin=28,section=75,aa=2
    let row=h+title+gap
    let sheet=bitmap(2*margin+cols*w+3*gap,margin+2*section+3*row+6)
    sheet.setFillColor(rgba(0xf7f6fe))
    sheet.fill(CGRect(x:0,y:0,width:sheet.width,height:sheet.height))
    sheet.interpolationQuality = .high
    let uvs=atlas.map { $0.data!.assumingMemoryBound(to:UInt8.self) }
    func label(_ text:String,_ x:Int,_ top:Int,_ size:CGFloat,_ color:Int,_ align:CGFloat=0) {
        let font=CTFontCreateWithName((size>26 ? "PingFangSC-Semibold":"PingFangSC-Medium") as CFString,size,nil)
        let str=NSAttributedString(string:text,attributes:[
            NSAttributedString.Key(kCTFontAttributeName as String):font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String):rgba(color)])
        let line=CTLineCreateWithAttributedString(str)
        let width=CTLineGetTypographicBounds(line,nil,nil,nil)
        sheet.textPosition=CGPoint(x:CGFloat(x)-align*width,y:CGFloat(sheet.height-top))
        CTLineDraw(line,sheet)
    }
    func sectionTitle(_ main:String,_ detail:String,_ top:Int) {
        label(main,margin,top+44,32,0x382f60)
        label(detail,sheet.width-margin,top+43,23,0x70668e,1)
    }
    sectionTitle("视频识别  /  自动跟随","OpenFace 公开测试片段 · 15 帧/秒 · 未使用表情预设",6)
    sectionTitle("动作分解  /  自动跟随","合成 478 点与 52 项系数 · 同一套实时求解器",section+row+6)
    let real=[(156,"放松"),(187,"说话"),(51,"闭嘴笑"),(261,"张嘴笑")]
    let manual=[(4,"嘴角下撇"),(5,"皱眉"),(6,"眉头内侧抬起"),(7,"单侧上扬"),
                (8,"抿起圆唇"),(9,"抬眉张口"),(10,"单眼闭合"),(11,"双眼闭合")]
    let panels=real.map { (recognized[$0.0],$0.1) }+manual.map { (injected[$0.0],$0.1) }
    for (i,(pose,name)) in panels.enumerated() {
        let x=margin+i%cols*(w+gap)
        let top=6+(i>=cols ? 2:1)*section+(i/cols)*row
        let y=sheet.height-top-h
        model.update(pose)
        let dst=bitmap(w*aa,h*aa),mask=bitmap(w*aa,h*aa)
        for n in model.order {
            drawTriangles(model.handle,Int32(n),Float(1240*aa),Float(w*aa)/2,Float(246*aa),
                Int32(w*aa),Int32(h*aa),uvs[model.pages[n]],
                dst.data!.assumingMemoryBound(to:UInt8.self),mask.data!.assumingMemoryBound(to:UInt8.self),
                model.masking.contains(n) ? 1:0)
        }
        sheet.saveGState()
        sheet.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),
                             cornerWidth:16,cornerHeight:16,transform:nil))
        sheet.clip()
        sheet.draw(dst.makeImage()!,in:CGRect(x:x,y:y,width:w,height:h))
        sheet.restoreGState()
        label(name,x+w/2,top+h+39,25,0x51476f,0.5)
    }
    try savePNG(sheet.makeImage()!,to:URL(fileURLWithPath:"Review/LiveExpressions.png"))
}
