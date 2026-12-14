import Foundation

/// A single sign uses one cel at a time. No frame can show a blend of
/// different sets of fingers. Model R appears at image left.
public enum HandSign:Int,CaseIterable,Sendable {
    case relaxed, peace, tinyHeart, palm, heart
    public var title:String {
        switch self {
        case .relaxed: return "放下"
        case .peace: return "比耶"
        case .tinyHeart: return "指尖心"
        case .palm: return "张掌"
        case .heart: return "双手比心"
        }
    }
}

extension Pose {
    public var handSignR:HandSign {
        if self[.heartHands]>0 {return .heart}
        return sign(.signR)
    }
    public var handSignL:HandSign {
        if self[.heartHands]>0 {return .heart}
        return sign(.signL)
    }
    private func sign(_ axis:Axis)->HandSign {
        HandSign(rawValue:Int(clamp(self[axis],0,3).rounded())) ?? .relaxed
    }
    public mutating func lowerHands() {
        for a in Axis.hands {self[a]=a.rest}
    }
    public mutating func setHands(right:HandSign,left:HandSign) {
        lowerHands()
        if right == .heart || left == .heart {
            self[.heartHands]=1;self[.heartLift]=1
        } else {
            self[.signR]=Double(right.rawValue);self[.signL]=Double(left.rawValue)
            self[.liftR]=right == .relaxed ? 0:1;self[.liftL]=left == .relaxed ? 0:1
        }
    }
}
