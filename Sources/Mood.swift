import Foundation

/// An additive expression uses the original eyelids, irises, blush, brows
/// and lips. The camera retains head, hair, hands, gaze, blinking and speech.
public enum Mood:Int,CaseIterable,Sendable {
    case natural,shy,proud,worried,annoyed,drowsy,surprised,grin,wink,pout
    public var title:String {
        switch self {
        case .natural:return "自然"
        case .shy:return "害羞"
        case .proud:return "得意"
        case .worried:return "委屈"
        case .annoyed:return "生气"
        case .drowsy:return "困倦"
        case .surprised:return "惊讶"
        case .grin:return "大笑"
        case .wink:return "眨眼"
        case .pout:return "嘟嘴"
        }
    }
    private var values:Pose {
        var p=Pose()
        switch self {
        case .natural:break
        case .shy:
            p[.blush]=1;p[.form]=0.58;p[.eyeL]=0.73;p[.eyeR]=0.73
            p[.eyeX] = -0.74;p[.eyeY] = -0.64;p[.slant] = -0.4
        case .proud:
            p[.browL] = -0.68;p[.browR]=0.95;p[.smirk] = -1;p[.form]=0.76
            p[.eyeL]=0.55;p[.eyeR]=0.86;p[.eyeX]=0.63;p[.eyeY]=0.24;p[.slant]=0.43
        case .worried:
            p[.slant] = -1;p[.browL]=0.73;p[.browR]=0.8;p[.eyeY]=0.75
            p[.blush]=0.78;p[.form] = -1;p[.eyeL]=1.08;p[.eyeR]=1.08
        case .annoyed:
            p[.slant]=1;p[.browL] = -1;p[.browR] = -1;p[.form] = -1
            p[.eyeL]=0.69;p[.eyeR]=0.69;p[.eyeY]=0.37;p[.blush]=0.49
        case .drowsy:
            p[.eyeL]=0.47;p[.eyeR]=0.46;p[.slant] = -0.38;p[.eyeY] = -0.8
            p[.open]=0.24;p[.purse]=0.95;p[.browL] = -0.55;p[.browR] = -0.55
        case .surprised:
            p[.eyeL]=1.18;p[.eyeR]=1.18;p[.browL]=1;p[.browR]=1
            p[.purse]=1;p[.open]=0.98;p[.slant] = -0.17
        case .grin:
            p[.eyeL]=0;p[.eyeR]=0;p[.form]=1;p[.blush]=0.94;p[.open]=0.88
            p[.browL]=0.45;p[.browR]=0.45
        case .wink:
            p[.eyeL]=0;p[.form]=0.87;p[.blush]=0.76;p[.smirk]=0.65
            p[.browR]=0.63;p[.eyeX]=0.28;p[.open]=0.34
        case .pout:
            p[.purse]=0.92;p[.form] = -0.98;p[.smirk]=0.1;p[.slant]=0.35
            p[.eyeX]=0.93;p[.eyeY]=0.41;p[.browL] = -0.7;p[.browR] = -0.8;p[.blush]=0.9
        }
        return p
    }
    static let channels:[Axis]=[.eyeL,.eyeR,.eyeX,.eyeY,.browL,.browR,.slant,.open,.form,.purse,.smirk,.blush]
    public func apply(to input:Pose,amount:Double=1,live:Bool=false) -> Pose {
        if self == .natural || amount<=0 {return input}
        let preset=values
        var out=input
        for key in Self.channels {
            let original=input[key],v=preset[key]
            var target=v
            switch key {
            case .eyeL,.eyeR:target=v*original
            case .eyeX,.eyeY:target=v+original*(1-abs(v)*0.65)
            case .open:target=live ? original:v+(1-v)*original
            case .purse:target=live ? v*(1-0.75*original)+original:v
            case .blush:target=max(original,v)
            default:target=v+original*0.28
            }
            let k=clamp(amount),r=key.range
            out[key]=original+k*(clamp(target,r.lowerBound,r.upperBound)-original)
        }
        return out
    }
}

/// Fade expression controls, without dissolving the actual illustration.
/// If interrupted, the next change starts from the current mix.
public struct MoodMotion {
    private var from=[Mood:Double]()
    private var start = -1e6
    public private(set) var selected=Mood.natural
    public var strength:Double=1
    public init() {}
    public mutating func select(_ mood:Mood,now:Double) {
        guard now.isFinite else {return}
        from=weights(now)
        start=now;selected=mood
    }
    public func changing(_ now:Double)->Bool {now-start<0.25}
    private func weights(_ now:Double)->[Mood:Double] {
        let k=smoothstep(0,0.245,now-start)
        if k>=1 {return selected == .natural ? [:]:[selected:1]}
        var w=from.mapValues { $0*(1-k) }
        if selected != .natural {w[selected,default:0]+=k}
        return w.filter { $0.value>0.00001 }
    }
    public func apply(to pose:Pose,now:Double,live:Bool=false)->Pose {
        if selected == .natural && !changing(now) {return pose}
        var result=pose
        for (m,k) in weights(now) {
            let target=m.apply(to:pose,amount:strength,live:live)
            for key in Mood.channels {result[key]+=(target[key]-pose[key])*k}
        }
        return result
    }
}
