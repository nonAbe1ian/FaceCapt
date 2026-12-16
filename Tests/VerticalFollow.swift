import Foundation
#if canImport(FaceCaptKit)
import FaceCaptKit
#endif

// Use the production solver and synthetic 478-point landmark frames. Camera
// coordinates have positive y down. Model lift is positive when seated higher.
@main struct TestHeight {
    static func main() throws {
        let rest=Signal.rest.frame()
        var baseline=[Double]()
        var crossPlatform=[[String:Double]]()
        for rate in [15,20,24,30,60,120] {
            var solver=Solver()
            var time=0.0
            func tick(_ dy:Double,_ frame:FaceFrame?=nil,_ confidence:Double=1)->Pose {
                let f=frame ?? rest
                let translated=f.points.map{$0+SIMD3<Double>(640,360+dy,0)}
                let input=FaceFrame(points:translated,scores:f.scores,confidence:confidence)
                time+=1/Double(rate)
                let p=solver.advance(input,now:time,mirror:rate%2==1)
                precondition(abs(p.bodyLift)<=1 && abs(p.hairBounce)<=1)
                let mirror=p.reflected()
                precondition(p.bodyLift==mirror.bodyLift && p.hairBounce==mirror.hairBounce)
                if rate==30 {
                    crossPlatform.append(["t":time,"dy":dy,"lift":p.bodyLift,"bounce":p.hairBounce,
                                          "lost":confidence<0.62 ? 1:0])
                }
                return p
            }
            var p=Pose()
            for _ in 0..<(rate*2) {p=tick(0)}
            precondition(!solver.calibrating && abs(p.bodyLift)<0.0001)
            for i in 0..<rate {p=tick(i%2==0 ? 2.9:-2.9)}
            precondition(abs(p.bodyLift)<0.0001 && abs(p.hairBounce)<0.0001)
            var peak=0.0,reverse=0.0,trace=[Double]()
            for i in 1...(rate*2) {
                p=tick(-35)
                peak=max(peak,p.hairBounce)
                reverse=min(reverse,p.hairBounce)
                if i==1 { precondition(p.bodyLift>0 && p.bodyLift<0.20) }
                if i*5%rate==0 {trace += [p.bodyLift,p.hairBounce]}
            }
            precondition(p.bodyLift>0.48 && p.bodyLift<0.50 && abs(p.hairBounce)<0.001)
            precondition(peak>0.23 && reverse < -0.005)
            if rate%5==0 {
                if baseline.isEmpty {baseline=trace}
                precondition(zip(baseline,trace).allSatisfy{abs($0-$1)<0.000001})
            }
            let crest=p.bodyLift
            for _ in 0..<(rate*2) {p=tick(35)}
            precondition(abs(p.bodyLift+crest)<0.001 && abs(p.hairBounce)<0.001)
            p=tick(0,nil,0.2)
            precondition(abs(p.bodyLift+crest)<0.001)
            for _ in 0..<(rate*2) {p=tick(-100,nil,0.1)}
            precondition(abs(p.bodyLift)<0.001 && abs(p.hairBounce)<0.001)
            for _ in 0..<rate {p=tick(49)}
            precondition(p.bodyLift < -0.62)
            solver.calibrate()
            if rate==30 {crossPlatform.append(["recenter":1])}
            for _ in 0..<(rate*2) {p=tick(49)}
            precondition(!solver.calibrating && abs(p.bodyLift)<0.001 && abs(p.hairBounce)<0.001)
            for _ in 0..<rate {p=tick(49,Signal.speech.frame(yaw:15,pitch:14,roll:8))}
            precondition(abs(p.bodyLift)<0.03 && abs(p[.pitch])>8)
            print(String(format:"%3d fps  lift %.4f   peak lag %.4f   rebound %.4f   nod leakage %.4f",rate,crest,peak,reverse,p.bodyLift))
        }
        if CommandLine.arguments.count>1 {
            let data:[String:Any]=["frames":crossPlatform.dropLast(30).map{$0},
                                   "points":rest.points.map{[$0.x,$0.y,$0.z]},"scores":rest.scores]
            try JSONSerialization.data(withJSONObject:data).write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
        }
        print("Jitter, step, settle, loss, mirror, recalibration and head pitch passed.")
    }
}
