import Foundation
import CoreGraphics
import CoreText

/// Look at the center, four extremes and the in-flight cells. These are
/// rendered directly from the production rig and the runtime texture pages.
func elbowProof(_ model:DeniaModel,_ atlas:[CGContext]) throws {
    let w=410,h=515,g=12,aa=2
    let sheet=bitmap((w+g)*5+g,(h+g)*3+g)
    sheet.setFillColor(rgba(0xfcfaff))
    sheet.fill(CGRect(x:0,y:0,width:sheet.width,height:sheet.height))
    for j in 0..<3 {
        for i in 0..<5 {
            let offsets:[V]=[[-1,-1],[-1,1],[0,0],[1,-1],[1,1]]
            let k=j==1 ? [0.33,0.50,0.70,0.87,1.0][i]:1
            let shift=j==1 ? V(0.72,-0.31)*k:offsets[i]
            var pose=Pose()
            pose.setHands(right:j==2 ? .heart:.peace,left:.relaxed)
            if j==2 {
                pose[.heartX]=shift.x;pose[.heartY]=shift.y
            } else {
                pose[.armXR]=shift.x;pose[.armYR]=shift.y;pose[.liftR]=k
            }
            model.update(pose)
            let dst=bitmap(w*aa,h*aa),mask=bitmap(w*aa,h*aa)
            let zoom=Float(aa)*(j==2 ? 0.336:0.433)
            let ox=Float(w*aa)/2+(j==2 ? 0:318*zoom)
            let oy=Float(h*aa)-1053*zoom
            for n in model.order {
                drawTriangles(model.handle,Int32(n),1240*zoom,ox,oy,Int32(w*aa),Int32(h*aa),
                    atlas[model.pages[n]].data!.assumingMemoryBound(to:UInt8.self),
                    dst.data!.assumingMemoryBound(to:UInt8.self),mask.data!.assumingMemoryBound(to:UInt8.self),
                    model.masking.contains(n) ? 1:0)
            }
            let rect=CGRect(x:i*(w+g)+g,y:(2-j)*(h+g)+g,width:w,height:h)
            sheet.setFillColor(rgba(0xe9e8ff));sheet.fill(rect)
            sheet.interpolationQuality = .high
            sheet.draw(dst.makeImage()!,in:rect)
        }
    }
    try savePNG(sheet.makeImage()!,to:URL(fileURLWithPath:"Review/Elbows.png"))
}
