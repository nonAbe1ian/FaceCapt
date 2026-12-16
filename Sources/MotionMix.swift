import Foundation

/// A post-simulation mix for art direction or deterministic A/B inspection.
/// This never changes the head, eyes, lips, brows or cheek pigment. The
/// original solver continues running so unmuting cannot kick a joint.
public enum MovingPart:Int,CaseIterable,Sendable {
    case ahoge, bangs, curls, longHair, ribbon, gems
    public var title:String {
        switch self {
        case .ahoge: return "呆毛"
        case .bangs: return "刘海与鬓发"
        case .curls: return "螺旋卷发"
        case .longHair: return "长发与发梢"
        case .ribbon: return "蝴蝶结与飘带"
        case .gems: return "项坠与水晶"
        }
    }
    public var channels:[Axis] {
        switch self {
        case .ahoge: return [.antenna,.antennaEnd]
        case .bangs: return [.fringe,.fringeR,.fringeL,.templeR,.templeL]
        case .curls: return [.curl,.ringL,.tipR,.tipL]
        case .longHair: return [.rear,.ends,.waveR,.waveL,.flowR,.flowL,.fibreR,.fibreL,.loopR,.loopL]
        case .ribbon: return [.ribbon,.plume,.tail]
        case .gems: return [.pendant,.crystal]
        }
    }
}

public struct MotionMix:Sendable,Equatable {
    public var enabled=true
    private var levels=[MovingPart:Double]()
    public init() {}
    public subscript(_ part:MovingPart)->Double {
        get { levels[part] ?? 1 }
        set {
            let value=newValue.isFinite ? clamp(newValue):1
            if value==1 {levels.removeValue(forKey:part)}
            else {levels[part]=value}
        }
    }

    public func apply(to pose:Pose) -> Pose {
        if enabled && levels.isEmpty {return pose}
        var result=pose
        result.hairBounce *= enabled ? self[.longHair]:0
        for group in MovingPart.allCases {
            let weight=enabled ? self[group]:0
            if weight==1 {continue}
            for a in group.channels {result[a]=pose[a]*weight}
        }
        return result
    }
}
