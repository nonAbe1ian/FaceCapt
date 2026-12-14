import Foundation
import simd

/// Metrics normalized by wrist-to-middle-MCP distance, in undistorted pixel
/// coordinates. Sufficient for flat gestures; no attempt to infer finger depth.
private struct Palm {
    let f:HandFrame
    let size:Double
    init?(_ frame:HandFrame) {
        guard frame.valid else {return nil}
        let span=simd_distance(frame.points[0],frame.points[9])
        guard span>max(8,min(frame.width,frame.height)*0.045),span<max(frame.width,frame.height)*0.8,
              frame.confidence[0]>0.22,frame.confidence[9]>0.20 else {return nil}
        f=frame
        size=span
    }
    func length(_ i:Int,_ j:Int) -> Double {simd_distance(f.points[i],f.points[j])/size}
    func sure(_ ids:[Int],_ min:Double) -> Bool {ids.allSatisfy { f.confidence[$0]>=min }}
    // Discard finger positions immediately after classification. A single
    // centroid of the palm drives the entire arm, never the wrist orientation.
    var center:SIMD2<Double> {
        var p=f.points[0]+f.points[9]
        var n=2.0
        for j in [5,13,17] where f.confidence[j]>0.16 {p+=f.points[j];n+=1}
        return (p/n)/SIMD2(f.width,f.height)
    }
    var x:Double {f.points[0].x/f.width}
    func straight(_ m:Int)->Bool {
        let path=length(m,m+1)+length(m+1,m+2)+length(m+2,m+3)
        return sure([m,m+1,m+3],0.16) && length(m,m+3)>0.78*path &&
            length(0,m+3)>length(0,m+1)+0.16 && length(0,m+3)>1.24
    }
    var single:HandSign {
        guard sure([5,8,12,16,20],0.14),length(5,17)>0.18 else {return .relaxed}
        let index=straight(5), middle=straight(9), ring=straight(13), little=straight(17)
        if index && middle {
            // Four exposed fingers on a folded arm can fool Vision into
            // inferring an invisible thumb. Require a plausible thumb for
            // this sign only. Tiny hearts and V signs keep their own tests.
            let small=size<0.075*min(f.width,f.height)
            let thumb=f.confidence[4]>(small ? 0.59:0.38) && f.confidence[3]>0.26
            if ring && little && thumb && length(4,8)>0.49 && length(5,17)>0.38 &&
                length(8,20)>0.54 && length(8,12)>0.17 && length(4,17)>0.91 {return .palm}
            if !ring && !little && length(8,12)>0.32 &&
                length(8,12)>length(6,10)*1.12 && length(0,16)<1.34 && length(0,20)<1.36 {return .peace}
        }
        guard !middle && !ring && !little && sure([3,4,6,8],0.23) else {return .relaxed}
        // A finger heart has two protruding, crossed tips. Closed fingertips
        // alone also occur in a fist; require both to project past the knuckles.
        let a=f.points[4],b=f.points[8],m=f.points[0]
        let axis=simd_normalize(f.points[9]-m)
        let p=simd_dot((a+b)*0.5-m,axis)/size
        let separation=length(4,8)
        let tip=simd_dot((a+b-f.points[3]-f.points[6])*0.5,axis)/size
        let thumbRay=f.points[4]-f.points[2],indexRay=f.points[8]-f.points[5]
        func cross(_ a:SIMD2<Double>,_ b:SIMD2<Double>)->Double {a.x*b.y-a.y*b.x}
        let den=cross(thumbRay,indexRay)
        let origin=f.points[5]-f.points[2]
        let crossing=abs(den)>0.04*size*size &&
            (0.08...1.12).contains(cross(origin,indexRay)/den) &&
            (0.08...1.12).contains(cross(origin,thumbRay)/den)
        let reaches=min(length(0,8),length(0,4))
        let compact=separation<0.55 && reaches>1.18 && length(5,8)>0.39
        let wide=crossing && separation<0.86 && reaches>1.36 && length(2,4)>0.45
        if (compact || wide) && separation>0.025 && p>1.11 && tip>0.055 &&
            length(0,12)<1.37 && length(0,16)<1.28 && length(0,20)<1.24 {return .tinyHeart}
        return .relaxed
    }
    func joined(_ other:Palm) -> Bool {
        guard sure([4,5,8],0.13),other.sure([4,5,8],0.13),
              f.width==other.f.width && f.height==other.f.height,
              min(size,other.size)>0.48*max(size,other.size) else {return false}
        let a=f.points,b=other.f.points
        let span=(size+other.size)*0.5
        let index=simd_distance(a[8],b[8])/span,thumb=simd_distance(a[4],b[4])/span
        let top=(a[8]+b[8])*0.5,bottom=(a[4]+b[4])*0.5
        let width=(b[0].x-a[0].x)/span
        let diff=(bottom-top)/span
        guard (0.86...4.85).contains(width),abs(b[0].y-a[0].y)<1.12*span,
              index<0.62,thumb<0.73,index+thumb<1.08, diff.y>0.31,diff.y<2.05,
              abs(diff.x)<0.7,top.x>a[0].x+0.21*span,top.x<b[0].x-0.21*span else {return false}
        // Prevent adjacent open palms, fingertips touching in prayer, or
        // two fists in contact from arming the pair pose.
        return length(4,8)>0.37 && other.length(4,8)>0.37 &&
            a[5].x<top.x+0.09*span && b[5].x>top.x-0.09*span
    }
}

public struct HandPair:Sendable {
    public let right,left:HandSign
    public var joined:Bool {right == .heart && left == .heart}
    public init(right:HandSign = .relaxed,left:HandSign = .relaxed) {
        self.right=right;self.left=left
    }
}

/// Only the category and the palm centre survive the analysis queue.
struct GestureReading:Sendable {
    var right=HandSign.relaxed,left=HandSign.relaxed
    var a=SIMD2<Double>.zero,b=SIMD2<Double>.zero
    var joined:Bool {right == .heart && left == .heart}
}

private struct TrackedArm {
    private var candidate=HandSign.relaxed
    private var hits=0
    private var lastHit = -1.0e5,lastSeen = -1.0e5
    var active=HandSign.relaxed
    var value=SIMD2<Double>.zero
    mutating func observe(_ sign:HandSign,_ goal:SIMD2<Double>?,_ now:Double) {
        if let goal {lastSeen=now;value=goal}
        guard sign != .relaxed else {candidate = .relaxed;hits=0;return}
        hits=candidate == sign ? min(2,hits+1):1
        candidate=sign
        guard hits==2 || sign==active else {return}
        active=sign;lastHit=now
    }
    mutating func expire(_ time:Double) {
        // A few ambiguous finger frames while moving should not freeze the
        // arm or lower it. True disappearance recovers quickly.
        if time-lastSeen>0.31 || time-lastHit>0.57 {active = .relaxed}
    }
}

/// An optional single-arm lock. The chosen drawing follows the palm,
/// irrespective of the finger configuration. Coordinates use the preview,
/// after mirroring, so "imageLeft" always addresses the same visible arm.
public struct HandBinding:Equatable,Sendable {
    public let imageLeft:Bool
    public let sign:HandSign
    public init?(imageLeft:Bool,sign:HandSign) {
        guard sign != .heart,sign != .relaxed else {return nil}
        self.imageLeft=imageLeft;self.sign=sign
    }
}

/// Fresh observations select a cel after two readings. Tick at render rate
/// to smooth only the shoulder and elbow. A lost hand returns to rest.
public struct HandSolver {
    public init(binding:HandBinding?=nil) {self.binding=binding}
    private var binding:HandBinding?
    private var lastPalm = -1.0e5
    private var origin:Double?
    public mutating func bind(_ next:HandBinding?) {
        guard binding != next else {return}
        // Retain the in-flight lift and its velocity across a mode change.
        if next?.imageLeft != binding?.imageLeft {origin=nil;previousPoint=nil}
        binding=next
        a=TrackedArm();b=TrackedArm();pair=TrackedArm()
    }
    private var a=TrackedArm(),b=TrackedArm(),pair=TrackedArm()
    private var motion=ArmMotion()
    private var previousPoint:SIMD2<Double>?
    private var last:Double?
    private var sample:Double?
    private var previousSide=true

    private static func estimate(_ raw:[HandFrame],_ wasRight:Bool)->(Palm?,Palm?,Bool) {
        let palms=raw.compactMap(Palm.init).sorted { $0.x<$1.x }
        if palms.count>1 {
            let l=palms.first!,r=palms.last!
            return (l,r,l.joined(r))
        }
        guard let palm=palms.first else {return (nil,nil,false)}
        let right=palm.x<(wasRight ? 0.54:0.46)
        return right ? (palm,nil,false):(nil,palm,false)
    }
    public static func recognize(_ hands:[HandFrame]) -> HandPair {
        let (l,r,together)=estimate(hands,true)
        return together ? HandPair(right:.heart,left:.heart):HandPair(right:l?.single ?? .relaxed,left:r?.single ?? .relaxed)
    }

    static func read(_ input:[HandFrame],wasRight:Bool=true) -> GestureReading {
        let (l,r,together)=estimate(input,wasRight)
        return GestureReading(right:together ? .heart:l?.single ?? .relaxed,
                              left:together ? .heart:r?.single ?? .relaxed,
                              a:l?.center ?? .zero,b:r?.center ?? .zero)
    }
    public mutating func observe(_ input:[HandFrame],now:Double) {
        observe(Self.read(input,wasRight:previousSide),now:now)
    }
    mutating func observe(_ reading:GestureReading,now:Double) {
        guard now.isFinite else {return}
        if let sample {
            if now<=sample {return}
            if now-sample>0.38 {a=TrackedArm();b=TrackedArm();pair=TrackedArm();previousPoint=nil}
        }
        sample=now
        var reading=reading
        if now-lastPalm>0.31 {previousPoint=nil;origin=nil}
        if let binding {
            let near=previousPoint ?? SIMD2<Double>(binding.imageLeft ? 0.275:0.725,0.53)
            let points=[reading.a,reading.b].filter{$0 != .zero}
            guard let point=points.min(by:{simd_distance($0,near)<simd_distance($1,near)}) else {
                a.observe(.relaxed,nil,now);b.observe(.relaxed,nil,now);return
            }
            // Reacquiring a different palm cannot strand a manually bound
            // arm at its limit. Follow the reference only beyond saturation,
            // so movement back toward the body immediately moves the arm.
            if let old=previousPoint,simd_distance(old,point)>0.34 {origin=nil}
            let reference=clamp(origin ?? point.x,point.x-0.25,point.x+0.25)
            origin=reference;previousPoint=point;lastPalm=now
            let goal=SIMD2<Double>(clamp((point.x-reference)*4.0,-1,1),clamp((point.y-0.53)*3.15,-1,1))
            if binding.imageLeft {a.observe(binding.sign,goal,now)}
            else {b.observe(binding.sign,goal,now)}
            return
        }
        if reading.a != .zero || reading.b != .zero {lastPalm=now}
        if (reading.a == .zero) != (reading.b == .zero) {
            let point=reading.a == .zero ? reading.b:reading.a
            if let old=previousPoint, simd_distance(point,old)<0.27 {
                // Bind the continuous track to its original shoulder even
                // when a single palm moves across the middle of the frame.
                if (reading.a != .zero) != previousSide {
                    swap(&reading.a,&reading.b);swap(&reading.right,&reading.left)
                }
            }
            previousPoint=point;previousSide=reading.a != .zero
        } else if reading.a != .zero {previousPoint=nil}
        func drive(_ h:SIMD2<Double>,_ side:Double) -> SIMD2<Double>? {
            if h == .zero {return nil}
            return [clamp((h.x-side)*4.2,-1,1),clamp((h.y-0.53)*3.15,-1,1)]
        }
        if reading.joined {
            let h=(reading.a+reading.b)*0.5
            pair.observe(.heart,[clamp((h.x-0.5)*4.0,-1,1),clamp((h.y-0.62)*4,-1,1)],now)
            a.observe(.relaxed,nil,now);b.observe(.relaxed,nil,now)
            if pair.active == .heart {a=TrackedArm();b=TrackedArm()}
        } else {
            pair.observe(.relaxed,nil,now)
            a.observe(reading.right,drive(reading.a,0.275),now)
            b.observe(reading.left,drive(reading.b,0.725),now)
            if a.active != .relaxed || b.active != .relaxed {pair=TrackedArm()}
        }
    }
    public mutating func apply(_ pose:inout Pose,now:Double) {
        pose.lowerHands()
        guard now.isFinite else {self=HandSolver(binding:binding);return}
        if let last,now<last || now-last>0.5 {self=HandSolver(binding:binding);return}
        let dt=clamp(now-(last ?? now-0.0333),0,0.12)
        last=now
        a.expire(now);b.expire(now);pair.expire(now)
        if pair.active == .heart {
            pose[.heartHands]=1;pose[.heartX]=pair.value.x;pose[.heartY]=pair.value.y
        } else {
            for (arm,right) in [(a,true),(b,false)] where arm.active != .relaxed {
                pose[right ? .signR:.signL]=Double(arm.active.rawValue)
                pose[right ? .armXR:.armXL]=arm.value.x
                pose[right ? .armYR:.armYL]=arm.value.y
            }
        }
        motion.apply(&pose,dt:dt)
    }
}
