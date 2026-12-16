import Foundation

/// Names, rests and ranges shared by the mesh authoring tool and the tracking solver.
/// L/R in the model use the character's perspective (L is on the viewer's right).
public enum Axis: String, CaseIterable, Sendable {
    case yaw = "ParamAngleX"
    case pitch = "ParamAngleY"
    case roll = "ParamAngleZ"
    case eyeL = "ParamEyeLOpen"
    case eyeR = "ParamEyeROpen"
    case eyeX = "ParamEyeBallX"
    case eyeY = "ParamEyeBallY"
    case browL = "ParamBrowLY"
    case browR = "ParamBrowRY"
    case open = "ParamMouthOpenY"
    case form = "ParamMouthForm"
    case purse = "ParamMouthPucker"
    case slant = "ParamBrowAngle"
    case smirk = "ParamSmileTilt"
    case blush = "ParamCheek"
    case fringe = "ParamHairFront"
    case curl = "ParamHairSide"
    case ribbon = "ParamRibbon"
    case rear = "ParamHairBack"
    case antenna = "ParamAhoge"
    case antennaEnd = "ParamAhogeTip"
    case plume = "ParamRibbonPetal"
    case ringL = "ParamRingletL"
    case tipL = "ParamRingTipL"
    case tipR = "ParamRingTipR"
    case tail = "ParamRibbonTail"
    case ends = "ParamHairBackEnds"
    case pendant = "ParamPendant"
    case crystal = "ParamCrystal"
    case waveR = "ParamLongHairR"
    case waveL = "ParamLongHairL"
    case flowR = "ParamLongHairTipR"
    case flowL = "ParamLongHairTipL"
    case fibreR = "ParamHairFilamentR"
    case fibreL = "ParamHairFilamentL"
    case loopR = "ParamHairLoopR"
    case loopL = "ParamHairLoopL"
    case fringeR = "ParamFringeR"
    case fringeL = "ParamFringeL"
    case templeR = "ParamTempleR"
    case templeL = "ParamTempleL"
    case signR = "ParamHandSignR"
    case liftR = "ParamArmLiftR"
    case liftL = "ParamArmLiftL"
    case heartLift = "ParamHeartLift"
    case armXR = "ParamArmXR"
    case armYR = "ParamArmYR"
    case signL = "ParamHandSignL"
    case armXL = "ParamArmXL"
    case armYL = "ParamArmYL"
    case heartHands = "ParamHeartHands"
    case heartX = "ParamHeartX"
    case heartY = "ParamHeartY"

    public static let hands:[Axis]=[.signR,.liftR,.armXR,.armYR,.signL,.liftL,.armXL,.armYL,.heartHands,.heartLift,.heartX,.heartY]

    public var keys: [Double] {
        switch self {
        case .yaw, .pitch: return [-30, 0, 30]
        case .roll: return [-30,-20,-10,0,10,20,30]
        case .eyeL, .eyeR: return [0,0.045,0.115,0.38,0.74,1,1.18]
        case .open: return [0, 0.038, 0.09, 0.18, 0.5, 1]
        case .form: return [-1,Pose.relaxedForm,0,0.26,0.54,0.80,1]
        case .purse: return [0,0.36,0.72,1]
        case .blush: return [0,1]
        case .signL,.signR: return [0,1,2,3]
        case .heartHands: return [0,1]
        case .armXR,.armXL: return [-1,-0.5,0,0.5,1]
        case .liftR,.liftL,.heartLift: return [0,0.15,0.33,0.5,0.72,0.88,1]
        default: return [-1, 0, 1]
        }
    }

    public var rest: Double { (self == .eyeL || self == .eyeR) ? 1 : 0 }
    public var range: ClosedRange<Double> { keys.first!...keys.last! }

    public var title: String {
        switch self {
        case .yaw: return "左右转头"
        case .pitch: return "抬头与低头"
        case .roll: return "侧倾"
        case .eyeL: return "左眼开合"
        case .eyeR: return "右眼开合"
        case .eyeX: return "视线 · 水平"
        case .eyeY: return "视线 · 垂直"
        case .browL: return "左眉"
        case .browR: return "右眉"
        case .open: return "张口"
        case .form: return "嘴角"
        case .purse: return "圆唇"
        case .slant: return "眉眼倾角"
        case .smirk: return "单侧嘴角"
        case .blush: return "脸颊"
        case .fringe: return "额发"
        case .curl: return "右侧卷发"
        case .ribbon: return "蝴蝶结"
        case .rear: return "后发"
        case .antenna: return "呆毛弧段"
        case .antennaEnd: return "呆毛尖端"
        case .plume: return "蝴蝶结花瓣"
        case .ringL: return "左侧卷发"
        case .tipL: return "左卷发梢"
        case .tipR: return "右卷发梢"
        case .tail: return "飘带末梢"
        case .ends: return "后发末梢"
        case .pendant: return "星形项坠"
        case .crystal: return "胸前水晶"
        case .waveR: return "右侧波浪"
        case .waveL: return "左侧波浪"
        case .flowR: return "右长发末梢"
        case .flowL: return "左长发末梢"
        case .fibreR: return "右侧散发"
        case .fibreL: return "左侧散发"
        case .loopR: return "右侧回卷"
        case .loopL: return "左侧回卷"
        case .fringeR: return "右侧刘海"
        case .fringeL: return "左侧刘海"
        case .templeR: return "右鬓发梢"
        case .templeL: return "左鬓发梢"
        case .signR: return "右手手势"
        case .signL: return "左手手势"
        case .liftR: return "右臂抬起"
        case .liftL: return "左臂抬起"
        case .heartLift: return "双手抬起"
        case .armXR: return "右臂水平"
        case .armXL: return "左臂水平"
        case .armYR: return "右臂高度"
        case .armYL: return "左臂高度"
        case .heartHands: return "双手比心"
        case .heartX: return "双手水平"
        case .heartY: return "双手高度"
        }
    }
}

@inline(__always) func clamp(_ x: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double {
    min(hi, max(lo, x))
}

@inline(__always) func smoothstep(_ a: Double, _ b: Double, _ t: Double) -> Double {
    let x = clamp((t-a)/(b-a))
    return x*x*(3-2*x)
}

public struct Pose: Sendable {
    /// The illustration at ParamMouthForm = 0 has a small upwards arc.
    /// The camera instead starts at a distinct relaxed key. Keep the
    /// original standby painting and existing motion files pixel-aligned.
    public static let relaxedForm = -0.38
    /// Signed corner movement relative to a relaxed mouth. In the tracker
    /// this is independent of jaw opening and the rounded vowel control.
    public var cornerLift: Double {
        get {
            let delta=self[.form]-Self.relaxedForm
            return clamp(delta/(delta<0 ? 1+Self.relaxedForm:1-Self.relaxedForm),-1,1)
        }
        set {
            let a=clamp(newValue,-1,1)
            self[.form]=Self.relaxedForm+a*(a<0 ? 1+Self.relaxedForm:1-Self.relaxedForm)
        }
    }
    public init() {}
    /// A shared playhead for optional companion motions. Zero is the
    /// imported model's exact rest pose. This is not a tracking input.
    public var companionTime:Double=0
    /// Positive means rising in the camera frame. Neither field is an angle.
    /// Keeping these outside the built-in axis list preserves older models.
    public var bodyLift:Double=0
    public var hairBounce:Double=0
    public static func companionStandby(seconds:Double,restOpening:Double)->Self {
        var p=Self()
        let t=seconds.isFinite ? max(0,seconds):0
        p.companionTime=t
        p.cornerLift=0
        p[.open]=clamp(restOpening)
        let v=t.truncatingRemainder(dividingBy:12)
        func blink(_ when:Double)->Double {
            smoothstep(when-0.105,when,v)*smoothstep(when+0.16,when+0.035,v)
        }
        let closing=blink(2.31)+blink(6.35)+blink(6.78)+blink(10.52)
        p[.eyeR]=1-closing
        p[.eyeL]=1-closing
        let w=v*Double.pi/6
        p[.pitch]=0.65*sin(3*w)
        p[.roll]=1.05*sin(2*w)
        p[.yaw]=1.34*sin(w)
        p[.eyeX]=0.065*sin(2*w)+0.19*smoothstep(3.15,3.33,v)*smoothstep(4.76,4.57,v)
        p[.eyeY]=0.031*sin(2*w)+0.14*smoothstep(3.14,3.32,v)*smoothstep(4.73,4.56,v)
        p[.rear]=0.043*sin(w*3)
        p[.waveR]=0.065*sin(w*2)
        p[.waveL]=0.048*sin(w*3)
        p[.tipL]=0.10*sin(w*2)
        p[.tipR]=0.13*sin(w*2)
        p.bodyLift=0.105*sin(2*w)-0.055*sin(4*w)
        p.hairBounce=0.053*sin(3*w)-0.029*sin(5*w)
        p[.fringe]=0.155*sin(w*3)
        p[.fringeR]=0.12*sin(3*w)+0.042*sin(5*w)
        p[.fringeL]=0.14*sin(3*w)-0.036*sin(4*w)
        p[.templeR]=0.16*sin(2*w)+0.093*sin(3*w)
        p[.templeL]=0.21*sin(2*w)-0.047*sin(4*w)
        p[.curl]=0.089*sin(2*w)
        p[.ringL]=0.075*sin(2*w)+0.037*sin(3*w)
        p[.fibreR]=0.082*sin(w*3)
        p[.fibreL]=0.063*sin(w*3)
        p[.loopR]=0.071*sin(w*2)
        p[.loopL]=0.081*sin(w*2)
        p[.tail]=0.112*sin(w*3)
        p[.pendant]=0.093*sin(w*3)
        p[.crystal]=0.11*sin(w*4)
        return p
    }
    /// Tune the live expressive range without changing speech, blinking,
    /// gaze, head, hair or hand motion. Apply before manual expressions.
    public func adjustingExpressionSensitivity(_ gain:Double) -> Self {
        guard gain.isFinite && gain != 1 else {return self}
        let amount=clamp(gain,0.50,1.80)
        var result=self
        result.cornerLift=cornerLift*amount
        for a in [Axis.smirk,.slant,.browL,.browR] {result[a]=clamp(self[a]*amount,-1,1)}
        result[.purse]=clamp(self[.purse]*(1+0.5*(amount-1)))
        result[.blush]=clamp(self[.blush]*amount)
        return result
    }
    private var values = [Axis:Double]()
    public subscript(_ key: Axis) -> Double {
        get { values[key] ?? key.rest }
        set {
            var value = newValue.isFinite ? newValue : key.rest
            // Enforce discrete replacement cels even for clients writing fractions.
            switch key {
            case .signR,.signL: value=clamp(value,0,3).rounded()
            case .heartHands: value=clamp(value).rounded()
            default: break
            }
            values[key]=value
        }
    }
}

// Shared by Metal and the generated Windows runtime. Older Cubism exporters
// spell the same IDs as PARAM_ANGLE_X, PARAM_EYE_L_OPEN, etc.
extension Axis {
    static func normalizedID(_ id:String) -> String {
        id.lowercased().filter{$0 != "_" && $0 != "-" && $0 != " "}
    }
    static let externalBindings:[String:(Axis,String)] = {
        var map=[String:(Axis,String)]()
        for a in Axis.allCases {
            let mode:String
            switch a {
            case .yaw,.pitch,.roll: mode="angle"
            case .eyeL,.eyeR: mode="eye"
            case .open,.purse,.blush: mode="unit"
            case .form: mode="mouth"
            default: mode=Axis.hands.contains(a) ? "direct":"signed"
            }
            map[normalizedID(a.rawValue)]=(a,mode)
        }
        for (suffix,a) in [("X",Axis.yaw),("Y",.pitch),("Z",.roll)] {
            map[normalizedID("ParamBodyAngle"+suffix)]=(a,"body")
        }
        for side in ["l","r"] {
            map["parameye"+side+"smile"]=(.form,"smile")
            map["parambrow"+side+"angle"]=(.slant,"signed")
            map["parambrow"+side+"form"]=(.slant,"signed")
        }
        map["parammouthopen"]=(.open,"unit")
        map["parameyeopen"]=(.eyeL,"both")
        return map
    }()
}
