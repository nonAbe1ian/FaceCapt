import Foundation
import CoreGraphics

/// The resting pose must agree with the actual source, not another preview.
/// Composite the real runtime mesh at native scale before any UI resampling.
func compare(_ model:DeniaModel,_ atlas:[CGContext]) throws {
    model.update(Pose())
    let w=1216, h=1293
    let render=bitmap(w,h), mask=bitmap(w,h)
    for i in model.order {
        drawTriangles(model.handle,Int32(i),1240,620,599,Int32(w),Int32(h),
                      atlas[model.pages[i]].data!.assumingMemoryBound(to:UInt8.self),render.data!.assumingMemoryBound(to:UInt8.self),
                      mask.data!.assumingMemoryBound(to:UInt8.self),model.masking.contains(i) ? 1:0)
    }
    let art=Art()
    let a=art.master.data!.assumingMemoryBound(to:UInt8.self)
    let b=render.data!.assumingMemoryBound(to:UInt8.self)
    func compare(_ frame:[Int],_ name:String) -> [String:Any] {
        var sum=0, pixels=0, big=0, exact=0, biggest=0, pos=(0,0)
        for y in frame[1]..<frame[3] {
            for x in frame[0]..<frame[2] {
                let offset=(x+y*w)*4
                var d=0
                for k in 0..<4 {
                    let v=abs(Int(a[offset+k])-Int(b[offset+k]))
                    sum+=v
                    d=max(d,v)
                }
                if d>biggest {biggest=d;pos=(x,y)}
                if d>6 { big+=1 }
                if d==0 { exact+=1 }
                pixels+=1
            }
        }
        let error=Double(sum)/Double(pixels*4)
        print(name, "MAE",String(format:"%.5f",error),"exact \(exact)/\(pixels), >6: \(big), maximum \(biggest) at \(pos)")
        return ["xyxy":frame,"count":pixels,"exact":exact,"differByMoreThanSix":big,"meanAbsoluteRGBAError":error,"max":biggest]
    }
    let stats = [
        "all":compare([0,0,w,h],"Full"),
        "face":compare([430,378,807,696],"Face"),
        "eyes":compare([426,449,796,541],"Eyes"),
        "lips":compare([570,580,670,650],"Lips")]
    let report=try JSONSerialization.data(withJSONObject:stats, options:[.prettyPrinted,.sortedKeys])
    try report.write(to:URL(fileURLWithPath:"Review/Neutral.metrics.json"))
}
