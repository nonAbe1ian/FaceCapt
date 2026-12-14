import Foundation
#if canImport(FaceCaptKit)
import FaceCaptKit
#endif

@main struct ExpressionCheck {
    static func main() throws {
        var modes=[[String:Any]]()
        var signals=[[Double]]()
        for fps in [15,20,30] {
            for full in [false,true] {
                let dt=1/Double(fps)
                var solver=Solver(), t=0.0, count=0
                func step(_ face:FaceFrame?,_ mirror:Bool=false)->Pose {
                    let pose=solver.advance(face,now:t,mirror:mirror)
                    for key in Axis.allCases {precondition(key.range.contains(pose[key]),"out of range \(key)")}
                    count+=1;t+=dt
                    return pose
                }
                // Calibrate with an interrupted start, a blink and speech.
                for i in 0..<fps*2 {
                    let input:Signal=i==4 ? .blink:(i==6 ? .speech:.rest)
                    _=step(i==2 ? nil:input.frame(full:full,t:t))
                }
                precondition(!solver.calibrating)
                var values=[Signal:Pose]()
                var neutralPeak=0.0,settle=0.0
                for action in Signal.allCases {
                    var p=Pose()
                    for i in 0...fps {
                        p=step(action.frame(full:full,amplitude:min(1,Double(i)*dt/0.18),t:t))
                        if action == .rest || action == .speech {neutralPeak=max(neutralPeak,abs(p.cornerLift))}
                    }
                    values[action]=p
                    if full && fps==20 {
                        print(action.rawValue,[p.cornerLift,p[.open],p[.purse],p[.smirk],p[.slant],p[.browL],p[.eyeL]].map{String(format:"%.2f",$0)}.joined(separator:" "))
                        signals.append(Axis.allCases.map {p[$0]})
                    }
                    for _ in 0...fps {p=step(Signal.rest.frame(full:full,t:t))}
                    settle=max(settle,abs(p.cornerLift),abs(p[.smirk]),abs(p[.slant]))
                }
                let quiet=values[.rest]!,speaking=values[.speech]!,smile=values[.smile]!
                let mild=values[.softSmile]!,frown=values[.lower]!,scowl=values[.knit]!
                let raised=values[.innerUp]!,side=values[.asymmetric]!,wide=values[.surprised]!
                precondition(abs(quiet.cornerLift)<0.02 && neutralPeak<0.08)
                precondition(speaking[.open]>0.30 && abs(speaking.cornerLift)<0.05)
                precondition(smile.cornerLift>0.83 && mild.cornerLift>0.23 && mild.cornerLift<smile.cornerLift-0.12)
                precondition(frown.cornerLift < -0.70 && frown[.open]<0.05)
                precondition(scowl[.slant]>0.68 && scowl[.browL] < -0.41 && scowl.cornerLift < -0.37)
                precondition(raised[.slant] < -0.60 && raised[.browR]>0.22 && raised.cornerLift < -0.5)
                precondition(side[.smirk]>0.76 && side.reflected()[.smirk] < -0.76)
                precondition(wide[.purse]>0.85 && wide[.open]>0.59 && wide[.eyeL]>1.08)
                precondition(values[.round]![.purse]>0.85 && values[.round]![.open]==0)
                precondition(values[.wink]![.eyeL]==0 && values[.wink]![.eyeR]>0.90)
                precondition(values[.blink]![.eyeR]==0 && settle<0.015)
                let strong=mild.adjustingExpressionSensitivity(1.8)
                let weak=mild.adjustingExpressionSensitivity(0.5)
                precondition(strong.cornerLift>weak.cornerLift)
                for a in [Axis.open,.eyeL,.eyeR,.yaw,.pitch,.roll,.eyeX,.eyeY]+Axis.hands {
                    precondition(strong[a]==weak[a])
                }
                for gain in [0.5,1.0,1.8] {
                    for p in values.values {
                        let x=p.adjustingExpressionSensitivity(gain)
                        precondition(Axis.allCases.allSatisfy { $0.range.contains(x[$0]) })
                    }
                }
                // Recalibrate on a naturally elevated resting arc and biased
                // coefficients. Rigid pose sweeps must not look like smiles.
                solver.calibrate()
                for _ in 0..<(fps*2) {_=step(Signal.rest.frame(full:full,t:t,biased:true))}
                precondition(!solver.calibrating)
                var motionPeak=0.0
                for _ in 0..<(fps*4) {
                    let x=Signal.rest.frame(full:full,t:t,biased:true,yaw:27*sin(2*t),pitch:18*cos(3*t),roll:23*sin(4*t))
                    let p=step(x)
                    motionPeak=max(motionPeak,abs(p.cornerLift),abs(p[.smirk]))
                }
                precondition(motionPeak<0.04)
                var mirror=Pose()
                for _ in 0..<fps {mirror=step(Signal.asymmetric.frame(full:full,t:t,biased:true),true)}
                precondition(mirror[.smirk] < -0.76)
                let returned=step(nil,true)
                precondition(abs(mirror[.smirk]-returned[.smirk])<0.04)
                let bad=FaceFrame(points:Array(repeating:SIMD3<Double>(.nan,0,0),count:478))
                var end=Pose()
                for _ in 0..<(fps*2) {end=step(bad)}
                precondition(Axis.allCases.allSatisfy {abs(end[$0]-$0.rest)<0.02})
                let result:[String:Any]=["fps":fps,"scores":full ? 52:0,"inputFrames":count,
                    "peakCornerAtRestOrTalking":neutralPeak,"peakOnRigidMotion":motionPeak,
                    "softSmile":mild.cornerLift,"smile":smile.cornerLift,"downturned":frown.cornerLift,
                    "frownAngle":scowl[.slant],"innerBrowAngle":raised[.slant],"asymmetry":side[.smirk],
                    "returnedToRestMax":settle,"pass":true]
                modes.append(result)
            }
        }
        let info:[String:Any]=["type":"Synthetic 478-point input, with and without 52 scores",
            "cases":Signal.allCases.map(\.rawValue),"modes":modes,"physicalCamera":false]
        try JSONSerialization.data(withJSONObject:info,options:[.prettyPrinted,.sortedKeys])
            .write(to:URL(fileURLWithPath:"Review/ExpressionControls.json"),options:.atomic)
        try JSONEncoder().encode(signals).write(to:URL(fileURLWithPath:"Build/FaceSignals.json"),options:.atomic)
        print(modes.count,"modes PASS")
    }
}
