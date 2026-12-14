import Foundation
import simd

/// A replacement cel only changes below the crop. The paths of the two
/// elbows have separate integrators and the paired gesture owns both.
private struct Lift {
    var sign=HandSign.relaxed
    var height=0.0
    var position=SIMD2<Double>.zero,velocity=SIMD2<Double>.zero
    var amount:Double {smoothstep(0,1,height)}

    mutating func seed(_ pose:Pose,sign:HandSign,axes:(Axis,Axis,Axis)) {
        self.sign=sign
        let t=clamp(pose[axes.0])
        // Pin the endpoints exactly: a nonzero residual at rest would
        // prevent a two-hand heart from being the very first gesture.
        height=sign == .relaxed || t<=0 ? 0:(t>=1 ? 1:0.5-sin(asin(1-2*t)/3))
        position=t>0.001 ? SIMD2(pose[axes.1],pose[axes.2])/t:.zero
        velocity = .zero
    }
    mutating func tick(_ next:HandSign,_ xy:SIMD2<Double>,_ dt:Double,_ switching:Bool,_ target:Double=1) {
        if next != sign && sign != .relaxed {
            height=max(0,height-dt/(switching ? 0.285:0.355))
            if height<0.00001 {height=0;sign = .relaxed;velocity = .zero}
            return
        }
        guard next != .relaxed else {return}
        if sign == .relaxed {sign=next;position=xy}
        let goal=target<=0 ? 0:(target>=1 ? 1:0.5-sin(asin(1-2*target)/3))
        if height<goal {height=min(goal,height+dt/(next == .heart ? 0.42:0.385))}
        else {height=max(goal,height-dt/0.355)}
        // Closed-form critically damped spring. No step-size dependent
        // oscillation under uneven camera cadence or dropped detections.
        let difference=position-xy
        let w=21.0+min(11,simd_length(difference)*20)
        let e=exp(-w*dt)
        let z=(velocity+difference*w)*dt
        velocity=(velocity-z*w)*e
        position=(difference+z)*e+xy
    }
}

public struct ArmMotion {
    private var r=Lift(),l=Lift(),both=Lift()
    public init(from pose:Pose=Pose()) {
        if pose[.heartHands]>0 {
            both.seed(pose,sign:.heart,axes:(.heartLift,.heartX,.heartY))
        } else {
            r.seed(pose,sign:pose.handSignR,axes:(.liftR,.armXR,.armYR))
            l.seed(pose,sign:pose.handSignL,axes:(.liftL,.armXL,.armYL))
        }
    }

    public mutating func apply(_ pose:inout Pose,dt:Double,matchHeight:Bool=false) {
        let step=dt.isFinite ? clamp(dt,0,0.12):0
        let joined=pose[.heartHands]>0
        let singles=pose.handSignR != .relaxed || pose.handSignL != .relaxed
        let mayJoin=r.height==0 && l.height==0
        func target(_ key:Axis)->Double {matchHeight ? clamp(pose[key]):1}
        func point(_ x:Axis,_ y:Axis,_ k:Axis)->SIMD2<Double> {
            let t=target(k)
            return t>0.001 ? SIMD2(pose[x],pose[y])/t:.zero
        }
        both.tick(joined && mayJoin ? .heart:.relaxed,point(.heartX,.heartY,.heartLift),
                  step,!joined && singles,target(.heartLift))
        let separate = !joined && both.height==0
        r.tick(separate ? pose.handSignR:.relaxed,point(.armXR,.armYR,.liftR),step,
               joined || pose.handSignR != .relaxed,target(.liftR))
        l.tick(separate ? pose.handSignL:.relaxed,point(.armXL,.armYL,.liftL),step,
               joined || pose.handSignL != .relaxed,target(.liftL))
        pose.lowerHands()
        if both.height>0 {
            pose[.heartHands]=1;pose[.heartLift]=both.amount
            pose[.heartX]=clamp(both.position.x,-1,1)*both.amount
            pose[.heartY]=clamp(both.position.y,-1,1)*both.amount
        } else {
            for (v,right) in [(r,true),(l,false)] where v.height>0 {
                pose[right ? .signR:.signL]=Double(v.sign.rawValue)
                pose[right ? .liftR:.liftL]=v.amount
                pose[right ? .armXR:.armXL]=clamp(v.position.x,-1,1)*v.amount
                pose[right ? .armYR:.armYL]=clamp(v.position.y,-1,1)*v.amount
            }
        }
    }
}
