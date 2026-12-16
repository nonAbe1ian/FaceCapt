import Foundation
import simd

/// Measurements are in a head-local basis to decouple a nod or tilt from
/// blinking and speech. MediaPipe's positive Z is away from the lens.
struct Measurements {
    var values = Pose()
    var blinkL = 0.0, blinkR = 0.0
    var brightL = 0.0, brightR = 0.0
    var smile = 0.0, jaw = 0.0, round = 0.0, frown = 0.0
    var upL = 0.0, upR = 0.0
    var down = 0.0, inner = 0.0, outer = 0.0
    var squintL = 0.0, squintR = 0.0
    var pull = 0.0, press = 0.0, stretch = 0.0
    var lookX = 0.0, lookY = 0.0
    var wide = 0.39
    var templeY=0.0, faceHeight=0.0
    var full = false

    init() {
        values[.eyeL]=0.27; values[.eyeR]=0.27
        values[.browL]=0.16; values[.browR]=0.16
        values[.form] = -0.005
        values[.open]=0.006
    }

    init?(_ frame: FaceFrame) {
        self.init()
        let p=frame.points
        guard p.count == 478, frame.confidence >= 0.62, frame.confidence.isFinite,
              p.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }) else {return nil}
        let cheeks=p[454]-p[234], eyes=p[263]-p[33], vertical=p[152]-p[10]
        let width=simd_length(cheeks), height=simd_length(vertical)
        guard width>8, height>8, simd_length(eyes)>4 else { return nil }
        let x=simd_normalize(eyes*1.8+cheeks+(p[356]-p[127])*0.65)
        let y=simd_normalize(vertical-x*simd_dot(x,vertical))
        let inPlane=hypot(x.x,x.y)
        guard inPlane>0.4, y.y>0.13 else { return nil }
        // The paired temporal landmarks sit near the pitch pivot. Neither
        // jaw opening nor eye movement changes the observed vertical centre.
        templeY=(p[234].y+p[454].y+p[127].y+p[356].y)*0.25
        faceHeight=height
        let deg = 180.0/Double.pi
        let x2 = FacePoint(x.x/inPlane,x.y/inPlane,0)
        let y2 = FacePoint(-x2.y,x2.x,0)
        let yaw = atan2(x.z,inPlane)*deg
        let lift = simd_dot((p[10]+p[152])*0.5-p[1],y2)/height
        let pitch = -atan2(y.z,simd_dot(y,y2))*deg
        values[.yaw] = yaw
        values[.pitch] = pitch*0.79 + (lift+0.055)*33
        values[.roll] = -atan2(x.y,x.x)*deg

        func axisY(_ d:FacePoint) -> Double { simd_dot(d,y2) }
        func aperture(_ bottom:Int, _ top:Int) -> Double { axisY(p[bottom]-p[top]) }
        let leftCenter = (p[362]+p[263])*0.5, rightCenter = (p[33]+p[133])*0.5
        let wl = max(1,simd_length(p[263]-p[362]))
        let wr = max(1,simd_length(p[133]-p[33]))
        let foreshortening = max(0.82,simd_dot(y,y2))
        let lGap = aperture(374,386)*0.50+aperture(380,385)*0.27+aperture(373,387)*0.23
        let rGap = aperture(145,159)*0.50+aperture(153,158)*0.27+aperture(144,160)*0.23
        values[.eyeL] = clamp(lGap/(wl*foreshortening),0,0.7)
        values[.eyeR] = clamp(rGap/(wr*foreshortening),0,0.7)
        let browL = (p[293]+p[334]+p[296]+p[336])*0.25
        let browR = (p[63]+p[105]+p[66]+p[107])*0.25
        values[.browL] = simd_dot(leftCenter-browL,y)/height
        values[.browR] = simd_dot(rightCenter-browR,y)/height
        // Inner brow relative to the outer half. This distinguishes a
        // scowl from lifting both eyebrows or pitching the whole head.
        let medial=(p[336]+p[107])*0.5
        let lateral=(p[293]+p[63])*0.5
        values[.slant] = simd_dot(medial-lateral,y)/height

        let gazeL=simd_dot(p[473]-leftCenter,x2)/wl, gazeR=simd_dot(p[468]-rightCenter,x2)/wr
        let riseL=axisY((p[386]+p[374])*0.5-p[473])/wl
        let riseR=axisY((p[159]+p[145])*0.5-p[468])/wr
        let wL=smoothstep(0.06,0.18,values[.eyeL]), wR=smoothstep(0.06,0.18,values[.eyeR])
        values[.eyeX] = (gazeL*wL+gazeR*wR)/max(0.1,wL+wR)
        values[.eyeY] = (riseL*wL+riseR*wR)/max(0.1,wL+wR)

        wide = simd_length(p[291]-p[61])/width
        let center = p[13]*0.74+p[14]*0.26
        // Average outer and inner commissures in the local head plane.
        // x increases towards the actor's left, y down. Positive tilt
        // lowers the on-screen right corner (when unmirrored).
        let left=p[291]*0.69+p[308]*0.31, right=p[61]*0.69+p[78]*0.31
        values[.form] = simd_dot(center-(left+right)*0.5,y)/width
        values[.smirk] = simd_dot(left-right,y)/width
        let gap = aperture(14,13)*0.6+aperture(87,82)*0.2+aperture(317,312)*0.2
        values[.open] = max(0,gap/(width*foreshortening))

        // Blendshape names are ordered as defined in face_blendshapes_graph.cc.
        guard frame.scores.count == 52,frame.scores.allSatisfy(\.isFinite) else {return}
        full = true
        func s(_ i:Int) -> Double { clamp(Double(frame.scores[i])) }
        blinkL=s(9); blinkR=s(10)
        brightL=s(21); brightR=s(22)
        lookX=(s(15)-s(13)+s(14)-s(16))*0.5
        lookY=(s(17)-s(11)+s(18)-s(12))*0.5
        down=0.5*(s(1)+s(2)); inner=s(3); outer=0.5*(s(4)+s(5))
        squintL=s(19); squintR=s(20)
        upL=0.6*s(4)+0.52*s(3)-0.68*s(1)
        upR=0.6*s(5)+0.52*s(3)-0.68*s(2)
        jaw=s(25)*(1-s(27))
        smile=(s(44)+s(45))*0.5
        frown=(s(30)+s(31))*0.5
        round=max(s(38),s(32)*0.94)
        pull=(s(45)-s(44))+(s(30)-s(31))
        press=0.5*(s(36)+s(37))
        stretch=0.5*(s(46)+s(47))
    }

    static func neutral(_ samples:[Self]) -> Self {
        precondition(!samples.isEmpty)
        func median(_ f:(Self)->Double) -> Double {
            let v=samples.map(f).sorted()
            return v[v.count/2]
        }
        var n = Measurements()
        for a in [Axis.yaw,.pitch,.roll,.eyeX,.eyeY,.browL,.browR,.slant,.smirk,.open,.form] {
            n.values[a] = median { $0.values[a] }
        }
        for a in [Axis.eyeL,.eyeR] {
            let ratios = samples.map { $0.values[a] }.sorted()
            n.values[a]=clamp(ratios[ratios.count*2/3],0.115,0.48)
        }
        // Use the user's own arc and mouth width, including a naturally
        // upturned lip. A universal cap causes permanent false positives.
        n.values[.open] = min(0.013,n.values[.open])
        n.templeY=median { $0.templeY }
        n.faceHeight=median { $0.faceHeight }
        n.wide=median { $0.wide }
        n.blinkL=min(0.44,median { $0.blinkL })
        n.blinkR=min(0.44,median { $0.blinkR })
        n.brightL=median { $0.brightL }; n.brightR=median { $0.brightR }
        n.upL=median { $0.upL }; n.upR=median { $0.upR }
        n.lookX=median { $0.lookX }; n.lookY=median { $0.lookY }
        n.full=samples.contains { $0.full }
        n.down=median { $0.down }; n.inner=median { $0.inner }; n.outer=median { $0.outer }
        n.squintL=median { $0.squintL }; n.squintR=median { $0.squintR }
        n.pull=median { $0.pull }; n.press=median { $0.press }; n.stretch=median { $0.stretch }
        n.smile=median { $0.smile }; n.round=median { $0.round }
        n.frown = median { $0.frown }; n.jaw = min(0.08,median { $0.jaw })
        return n
    }
}
