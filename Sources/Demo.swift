import Foundation

/// Offline demonstration. Only drives the same model parameters as the camera.
/// No stored landmark recording or camera path is used.
public struct Demo {
    public init() {}
    public static let duration=12.0
    public static let framesPerSecond=30
    public static let frameCount=Int(duration)*framesPerSecond

    /// Recreate the physics history once for random access, storing parameters
    /// only. Scrubbing in reverse therefore gives the same result as playback.
    public static func sequence() -> [Pose] {
        var demo=Demo()
        return (0..<frameCount).map { demo.pose(at:Double($0)/Double(framesPerSecond)) }
    }
    private var hair=HairMotion()
    private var previous=0.0
    private var carriage=VerticalFollow()

    public mutating func pose(at seconds:Double) -> Pose {
        let t=seconds.truncatingRemainder(dividingBy:Self.duration)
        func ease(_ start:Double,_ end:Double) -> Double { smoothstep(start,end,t) }
        func gesture(_ a:Double,_ b:Double,_ c:Double,_ d:Double) -> Double {
            ease(a,b)*(1-ease(c,d))
        }
        func beat(_ time:Double, _ duration:Double, _ open:Double) -> Double {
            gesture(time,time+duration*0.38,time+duration*0.48,time+duration)*open
        }
        let left=gesture(0.18,1.54,2.04,3.62)
        let right=gesture(3.42,5.46,5.87,7.65)
        let delight=gesture(6.85,7.88,9.02,10.28)
        let wink=gesture(1.69,1.84,2.26,2.48)
        let laugh=gesture(7.64,7.79,8.61,8.90)
        let talk=gesture(2.15,2.95,3.92,4.47)
        let oh=gesture(4.70,5.11,5.91,6.45)
        let blink=gesture(0.82,0.904,0.944,1.08)+gesture(4.47,4.55,4.60,4.74)+gesture(10.07,10.16,10.21,10.33)
        let smile=0.88*gesture(0.65,1.78,2.55,3.34)+delight
        let speaking=gesture(2.48,3.10,4.31,4.84)
        let question=gesture(5.96,6.46,6.86,7.43)
        let focus=gesture(9.12,9.48,9.82,10.32)
        let look=gesture(0.21,0.47,1.01,1.68)
        let glance=gesture(3.53,3.84,4.96,5.68)
        var p=Pose()
        p[.yaw] = -18*left+22*right-12*delight+6*gesture(8.9,10.1,10.4,11.72)
        p[.pitch] = 4.9*left-3.8*talk-11*right+9.0*oh+8.5*delight-7.8*gesture(8.4,9.23,9.45,10.24)
        p[.roll] = 17*left-14*right+13*delight-2.2*talk
        p[.eyeX] = -0.57*look+0.61*glance-0.36*right+0.21*delight
        p[.eyeY] = 0.19*look-0.31*glance+0.31*right
        let iris=(1-0.115*smile+0.122*oh)*(1-blink)*(1-laugh)
        p[.eyeL] = iris*(1-wink)
        p[.eyeR] = iris
        p[.form] = clamp(smile+Pose.relaxedForm*speaking-0.88*question-0.8*focus,-1,1)
        p[.smirk] = 0.61*wink
        p[.slant] = -0.90*question+0.86*focus
        p[.blush] = smoothstep(0.16,0.85,smile)
        p[.browL] = 0.31*left+0.30*wink+0.79*oh-0.24*delight+0.67*question-0.8*focus
        p[.browR] = 0.09*left+0.25*talk+0.77*oh-0.12*delight+0.45*question-0.8*focus
        let syllables = beat(2.62,0.43,0.37)+beat(3.00,0.28,0.18)+beat(3.25,0.49,0.54)+beat(3.75,0.50,0.34)
        p[.open] = 0.35*gesture(1.49,1.98,2.08,2.56)+syllables +
                    0.71*gesture(5.09,5.49,5.70,6.21)+beat(6.55,0.44,0.29) +
                    0.58*gesture(7.28,7.92,8.35,9.29)+beat(9.41,0.45,0.24)
        p[.purse] = gesture(4.66,5.04,6.23,6.55)
        // Select one complete painted pose, then move only the arm.
        if (1.08..<2.53).contains(t) {
            p.setHands(right:.peace,left:.relaxed)
            p[.armXR]=0.35*sin(3.8*t);p[.armYR]=0.44*cos(4*t)
        } else if (4.45..<6.25).contains(t) {
            p.setHands(right:.relaxed,left:.tinyHeart)
            p[.armXL] = -0.25+0.38*sin(3*t);p[.armYL] = 0.61*sin(3.4*t)
        } else if (7.22..<9.1).contains(t) {
            p.setHands(right:.heart,left:.heart)
            p[.heartX] = 0.49*sin(3*t);p[.heartY] = -0.02+0.52*cos(3*t)
        } else if (9.88..<11.46).contains(t) {
            p.setHands(right:.palm,left:.relaxed)
            p[.armXR]=0.85*sin(9*t);p[.armYR] = -0.19+0.27*sin(4*t)
        }
        func enter(_ a:Double,_ b:Double) -> Double {gesture(a,a+0.36,b-0.32,b)}
        if p[.signR]>0 {
            let k=t<4 ? enter(1.08,2.53):enter(9.88,11.46)
            p[.liftR]=k;p[.armXR]*=k;p[.armYR]*=k
        }
        if p[.signL]>0 {
            let k=enter(4.45,6.25)
            p[.liftL]=k;p[.armXL]*=k;p[.armYL]*=k
        }
        if p[.heartHands]>0 {
            let k=enter(7.22,9.1)
            p[.heartLift]=k;p[.heartX]*=k;p[.heartY]*=k
        }
        let rise=0.42*left-0.32*talk-0.59*right+0.31*question+0.65*delight-0.41*focus
        let bounce=0.33*beat(7.69,0.68,1)+0.27*beat(8.23,0.59,1)
        carriage.advance(rise+bounce,dt:seconds-previous,pose:&p)
        hair.apply(&p,dt:seconds-previous)
        previous=seconds
        return p
    }
}
