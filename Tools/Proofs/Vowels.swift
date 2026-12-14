import Foundation
import CoreGraphics

func vowels(_ model:DeniaModel,_ pixels:[CGContext],curves:Bool=false) throws {
    let openings=[0.0,0.038,0.06,0.09,0.14,0.24,0.46,0.77,1.0]
    let rounds=curves ? [-1.0,-0.65,-0.38,-0.18,0.0,0.30,1.0]:[0.0,0.22,0.41,0.56,0.73,1.0]
    let w=202,h=110,aa=2
    let c=bitmap(w*rounds.count,h*openings.count)
    for (j,k) in openings.enumerated() {
        for (i,o) in rounds.enumerated() {
            var p=Pose()
            p[.form]=curves ? o:0.26*(1-o)
            p[.open]=k
            p[.purse]=curves ? 0:o
            model.update(p)
            let dst=bitmap(w*aa,h*aa),mask=bitmap(w*aa,h*aa)
            for n in model.order {
                let scale:Float=2.20
                drawTriangles(model.handle,Int32(n),1240*Float(aa)*scale,Float(w),
                              (Float(h)/2-18*scale)*Float(aa),
                              Int32(w*aa),Int32(h*aa),pixels[model.pages[n]].data!.assumingMemoryBound(to:UInt8.self),
                              dst.data!.assumingMemoryBound(to:UInt8.self),mask.data!.assumingMemoryBound(to:UInt8.self),
                              model.masking.contains(n) ? 1:0)
            }
            c.interpolationQuality = .high
            c.draw(dst.makeImage()!,in:CGRect(x:i*w,y:(openings.count-1-j)*h,width:w,height:h))
        }
    }
    try savePNG(c.makeImage()!,to:URL(fileURLWithPath:curves ? "Build/Curves.png":"Build/Vowels.png"))
}
