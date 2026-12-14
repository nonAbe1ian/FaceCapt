import CoreML
import Foundation
import QuartzCore

@main struct Inspect {
    static func main() throws {
        let folder = URL(fileURLWithPath:"Build")
        let fixture = try Fixture()
        let w = CVPixelBufferGetWidth(fixture.frame), h = CVPixelBufferGetHeight(fixture.frame)
        let shapes = try Expressions(directory:folder,units:.cpuOnly)
        let fromTruth = try shapes.predict(fixture.truth)
        let shapeDiff = zip(fromTruth,fixture.scores).map { abs(Double($0.0)-$0.1) }
        print("Input",w,h,"Reference shape mean/max errors:",shapeDiff.reduce(0,+)/52,shapeDiff.max()!)
        for i in [1,2,9,10,25,38,44,45] { print(i,fromTruth[i],fixture.scores[i]) }
        let modes: [(MLComputeUnits,MLComputeUnits,Bool)] = [
            (.cpuAndNeuralEngine,.cpuOnly,true),(.cpuAndNeuralEngine,.cpuOnly,false),
            (.cpuAndNeuralEngine,.cpuAndNeuralEngine,true),(.all,.all,true),(.cpuOnly,.cpuOnly,true)
        ]
        for setting in modes {
            try autoreleasepool {
                let start = CACurrentMediaTime()
                let track = try Tracker(directory:folder,full:setting.2,meshUnits:setting.0,expressionUnits:setting.1)
                let initTime = CACurrentMediaTime()-start
                var times = [Double](), last: FaceFrame?
                for k in 0..<64 {
                    let t0 = CACurrentMediaTime()
                    let data = try autoreleasepool { try track.analyze(fixture.frame,now:Double(k)/20) }
                    let dt = (CACurrentMediaTime()-t0)*1000
                    if k>5 { times.append(dt) }
                    if k==0 { print(String(format:"Init %.3f s, first frame %.2f ms",initTime,dt),track.region as Any) }
                    last = data
                }
                guard let item = last else { print("No face found"); return }
                times.sort()
                let errors = zip(item.points,fixture.truth).map { hypot($0.0.x-$0.1.x,$0.0.y-$0.1.y) }
                let f = zip(item.scores,fixture.scores).map { abs(Double($0.0)-$0.1) }
                print("Mode",setting.0.rawValue,setting.1.rawValue,setting.2,"acquisitions",track.acquisitions,
                      String(format:"mean/p95 %.3f/%.3f ms, points mean/max %.2f/%.2f px, scores mean/max %.4f/%.4f",
                       times.reduce(0,+)/Double(times.count),times[Int(Double(times.count)*0.95)],
                       errors.reduce(0,+)/478,errors.max()!,f.reduce(0,+)/52,f.max() ?? 0))
                if setting.0 == .cpuAndNeuralEngine && setting.1 == .cpuOnly && setting.2 {
                    for i in [1,2,9,10,25,38,44,45] { print(i,item.scores[i]) }
                    for i in [10,33,263,234,454,1,13,14,152] { print(i,item.points[i]) }
                }
            }
        }
    }
}
