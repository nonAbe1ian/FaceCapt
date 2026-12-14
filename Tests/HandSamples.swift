import Foundation
#if canImport(FaceCaptKit)
import FaceCaptKit
#endif

/// Public validation images or the model author's own drawings only.
/// No capture session, camera input or recorded motion is used in these tests.
struct HandSamples {
    private struct Row:Decodable {
        let fixture:String
        let width,height:Double
        let points:[[Double]]
        var hand:HandFrame {
            HandFrame(points:points.map{[$0[0],$0[1]]},confidence:points.map{$0[2]},width:width,height:height)
        }
    }
    private let byName:[String:[HandFrame]]
    init() throws {
        let file=URL(fileURLWithPath:"Build/HandInputs.json")
        let data=try JSONDecoder().decode([Row].self,from:Data(contentsOf:file))
        byName=Dictionary(grouping:data,by:\.fixture).mapValues{$0.map(\.hand)}
    }
    subscript(_ name:String)->[HandFrame] {byName[name] ?? []}
    typealias Point=SIMD2<Double>
    /// Translate measured palms in the camera plane to exercise the live
    /// binding and the gesture filter. Preserve all finger proportions.
    func at(_ name:String,_ x:Double,_ y:Double,flip:Bool=false)->[HandFrame] {
        let original=self[name]
        precondition(!original.isEmpty,name)
        let centers=original.map {hand in
            [0,5,9,13,17].map {hand.points[$0]}.reduce(Point.zero,+)/5
        }
        let pivot=centers.reduce(Point.zero,+)/Double(centers.count)
        let aim=Point(x*640,y*480)
        let first=original[0].points
        let span=first[9]-first[0]
        let scale=(original.count>1 ? 59.0:76.0)/hypot(span.x,span.y)
        let factor=Point(flip ? -scale:scale,scale)
        return original.map { hand in
            let cloud=hand.points.map{aim+($0-pivot)*factor}
            return HandFrame(points:cloud,confidence:hand.confidence,width:640,height:480)
        }
    }
    func script(at t:Double)->[HandFrame] {
        let wave=Double.pi*2
        switch t {
        case 0.18..<3.75:
            let phase=wave*(t-0.45)/3.0
            return at("victory.jpg",0.341-0.228*cos(phase),0.545-0.208*sin(phase))
        case 3.75..<5.55:
            let phase=wave*(t-4.20)/0.89
            return at("PalmR.png",0.226+0.134*sin(phase),0.469+0.063*cos(phase))
        case 6.37..<8.51:
            let phase=wave*(t-6.44)/2.5
            return at("FingerHeartR.png",0.762+0.123*sin(phase),0.527+0.183*cos(phase),flip:true)
        case 8.51..<11.06:
            let phase=wave*(t-9.09)/2.38
            return at("HeartHands.png",0.5+0.113*sin(phase),0.62-0.113*cos(phase))
        default:return []
        }
    }
    func animation(fps:Int,readingFPS:Int)->[Pose] {
        var solver=HandSolver()
        var due=0.0
        return (0..<(fps*12)).map {i in
            let t=Double(i)/Double(fps)
            if t+0.00001>=due {
                solver.observe(script(at:t),now:t)
                due+=1/Double(readingFPS)
            }
            var p=Pose()
            solver.apply(&p,now:t)
            return p
        }
    }
}
