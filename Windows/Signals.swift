// Test only. Generate a sparse JSON fixture from the same synthetic landmarks
// as ExpressionCheck, plus FaceCaptKit's expected first 15 pose channels.
import Foundation
import FaceCaptKit

@main enum CheckSignals {
    static func main() throws {
        var result=[[String:Any]]()
        for full in [false,true] {
            for rate in [15,20,30] {
                var solver=Solver(),frames=[[String:Any]]()
                func add(_ frame:FaceFrame?,mirror:Bool=false) {
                    let now=Double(frames.count)/Double(rate)
                    let p=solver.advance(frame,now:now,mirror:mirror)
                    var row:[String:Any]=["now":now*1000,"mirror":mirror,
                        "goal":Axis.allCases.prefix(15).map{p[$0]}]
                    if let f=frame {
                        row["scores"]=f.scores
                        row["sparse"]=f.points.enumerated().compactMap { i,q -> [Double]? in
                            q == .zero ? nil : [Double(i),q.x,q.y,q.z]
                        }
                    }
                    frames.append(row)
                }
                for _ in 0..<rate*2 {add(Signal.rest.frame(full:full))}
                for signal in Signal.allCases {
                    for j in 0..<rate {
                        add(signal.frame(full:full,amplitude:min(1,Double(j)*6/Double(rate)),t:Double(j)/Double(rate)),mirror:j%2==0)
                    }
                    for _ in 0..<rate {add(Signal.rest.frame(full:full))}
                }
                for j in 0..<rate {
                    add(Signal.rest.frame(full:full,yaw:24*sin(Double(j)*0.14),pitch:10,roll:9),mirror:j%2==0)
                }
                for _ in 0..<rate {add(nil)}
                result.append(["rate":rate,"full":full,"samples":frames])
            }
        }
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:result))
    }
}
