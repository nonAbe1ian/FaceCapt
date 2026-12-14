import Foundation
import CoreGraphics

func contactSheet(_ model: DeniaModel, _ pixels:[CGContext]) throws {
    let cols=4,rows=10
    let w=344,h=154
    let c=bitmap(w*cols,h*rows)
    let to=[0.0,0.06,0.105,0.18,0.28,0.44,0.59,0.74,1.0,1.18]
    for j in 0..<rows {
        for i in 0..<cols {
            var p=Pose()
            let k=to[j]
            p[.eyeR]=k;p[.eyeL]=k
            p[.form]=[0.0,0.54,1.0,0][i]
            p[.eyeX]=[0.0,0.8,-0.6,-1][i]
            p[.eyeY]=[0.0,-0.5,0.6,1][i]
            p[.open]=min(1,k)
            p[.purse]=[0.0,0.48,1.0,0][i]
            model.update(p)
            let aa=2
            let dst=bitmap(w*aa,h*aa)
            let mask=bitmap(w*aa,h*aa)
            for n in model.order {
                let x=Float([510,518,708,620][i])
                let y=Float([497,497,490,616][i])
                let scale:Float=i==3 ? 3.2:2
                drawTriangles(model.handle,Int32(n),1240*Float(aa)*scale,
                              (Float(w)/2+(620-x)*scale)*Float(aa),(Float(h)/2+(599-y)*scale)*Float(aa),
                              Int32(w*aa),Int32(h*aa),pixels[model.pages[n]].data!.assumingMemoryBound(to:UInt8.self),
                              dst.data!.assumingMemoryBound(to:UInt8.self),mask.data!.assumingMemoryBound(to:UInt8.self),
                              model.masking.contains(n) ? 1:0)
            }
            c.interpolationQuality = .high
            c.draw(dst.makeImage()!,in:CGRect(x:i*w,y:(rows-1-j)*h,width:w,height:h))
        }
    }
    try savePNG(c.makeImage()!,to:URL(fileURLWithPath:"Build/Sweep.png"))
}
