import Foundation
#if canImport(FaceCaptKit)
import FaceCaptKit
#endif

/// Synthetic landmark measurements for a controlled animation test.
/// No camera input, reference images, hardcoded Pose or expression preset.
/// Geometry is in a 200 px head-local basis; renderer units are unrelated.
enum Signal:String,CaseIterable {
    case rest, speech, softSmile, smile, lower, knit, innerUp, asymmetric, round, surprised, wink, blink

    func frame(full:Bool=true,amplitude:Double=1,t:Double=0,biased:Bool=false,
               yaw:Double=0,pitch:Double=0,roll:Double=0) -> FaceFrame {
        typealias P=SIMD3<Double>
        var v=[P](repeating:.zero,count:478)
        var scores=[Float](repeating:0,count:52)
        func both(_ index:Int,_ a:Double) {scores[index]=Float(a);scores[index+1]=Float(a)}
        func set(_ index:Int,_ x:Double,_ y:Double,_ z:Double=0) {v[index]=P(x,y,z)}
        let a=amplitude
        let up=(self == .surprised ? 1.0:0)*a
        let knit=(self == .knit ? 1.0:0)*a
        let inner=(self == .innerUp ? 1.0:0)*a
        let twist=(self == .asymmetric ? 1.0:0)*a
        let lower=(self == .lower ? 1.0:(self == .knit ? 0.77:(self == .innerUp ? 0.91:0)))*a
        let grin=(self == .smile ? 1.0:(self == .softSmile ? 0.47:0))*a
        let oh=(self == .round || self == .surprised ? 1.0:0)*a
        let talk=(self == .speech ? 1.0:0)*a
        let jaw=0.84*up+0.46*talk+0.62*grin*grin
        let jiggle=0.16*sin(53*t)
        set(234,-100,0);set(454,100,0);set(127,-97,-24);set(356,97,-24)
        set(10,0,-130);set(152,0,130);set(1,0,10,-33)
        let closed=(self == .blink || self == .wink ? 1.0:0)*a
        for left in [false,true] {
            let side=left ? 1.0 : -1.0
            let x=side*49
            let blink=left || self == .blink ? closed:0
            let eye=5.5*(1-blink)*(1+0.35*up-0.14*knit-0.12*grin)
            set(left ? 263:33,x+21*side,-26)
            set(left ? 362:133,x-21*side,-26)
            set(left ? 473:468,x,-26)
            for i in left ? [386,385,387]:[159,158,160] {set(i,x,-26-eye)}
            for i in left ? [374,380,373]:[145,153,144] {set(i,x,-26+eye)}
            let high=11*up+5*inner-7*knit+jiggle
            let tilt=5.0*knit-5.0*inner
            set(left ? 336:107,x-22*side,-60-high+tilt)
            set(left ? 296:66,x-8*side,-60-high+tilt*0.4)
            set(left ? 334:105,x+8*side,-60-high-tilt*0.4)
            set(left ? 293:63,x+22*side,-60-high-tilt)
            scores[left ? 9:10]=Float(0.025+0.94*blink)
        }
        both(1,0.06+0.63*knit);scores[3]=Float(0.037+0.77*inner+0.63*up)
        both(4,0.08+0.65*up);both(19,0.12+0.32*knit+0.53*grin*grin)
        both(21,0.02+0.60*up)
        let halfWidth=(biased ? 47.0:38.0)+11*grin-10.5*oh+5*talk
        let gap=0.7+42*jaw
        let middle=54.0+0.17*gap
        let y=middle+(biased ? -6.9:1.7)-7.6*grin+7.0*lower+1.7*talk+jiggle
        set(61,-halfWidth,y-4.7*twist)
        set(78,-halfWidth+3,y-4.3*twist)
        set(291,halfWidth,y+4.6*twist)
        set(308,halfWidth-3,y+4.5*twist)
        for i in [13,82,312] {set(i,0,54-0.09*gap)}
        for i in [14,87,317] {set(i,0,54+0.91*gap)}
        scores[25]=Float(0.007+0.61*jaw)
        both(30,0.004+0.032*lower)
        both(36,0.035+0.20*knit)
        scores[38]=Float(0.008+0.83*oh)
        both(44,min(1,(biased ? 0.51:0.045)+0.91*grin+0.054*talk+0.015*cos(42*t)))
        scores[45]+=Float(0.34*twist)
        both(46,0.011+0.44*talk)
        if yaw != 0 || pitch != 0 || roll != 0 {
            let x=pitch*Double.pi/180,y=yaw*Double.pi/180,z=roll*Double.pi/180
            v=v.map {q in
                let p=P(q.x,q.y*cos(x)-q.z*sin(x),q.y*sin(x)+q.z*cos(x))
                let r=P(p.x*cos(y)-p.z*sin(y),p.y,p.x*sin(y)+p.z*cos(y))
                return P(r.x*cos(z)-r.y*sin(z),r.x*sin(z)+r.y*cos(z),r.z)
            }
        }
        return FaceFrame(points:v,scores:full ? scores:[])
    }
}
