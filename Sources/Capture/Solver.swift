import Foundation

/// Per-session state. Calibration retains only medians of scalar measurements.
public struct Solver {
    public init() {}
    private var zero = Measurements()
    private var readings = [Measurements]()
    private var calibrationStart: Double?
    public private(set) var calibrating = true
    private var last: Double?
    private var lastSeen: Double?
    private var filtered = Pose()
    private var hair = HairMotion()
    private var carriage=VerticalFollow()
    private var elevation=0.0
    private var didCloseL = false, didCloseR = false

    public mutating func calibrate() {
        readings.removeAll(keepingCapacity:true)
        calibrationStart = nil
        elevation=0
        calibrating = true
    }

    private mutating func sample(_ m: Measurements, _ t: Double) {
        if calibrationStart == nil { calibrationStart=t }
        if min(m.values[.eyeL],m.values[.eyeR]) > 0.082 && max(m.blinkL,m.blinkR) < 0.68 {
            readings.append(m)
            if readings.count>96 {readings.removeFirst()}
        }
        let elapsed=t-(calibrationStart ?? t)
        guard elapsed>=0.72 && readings.count>=7 || elapsed>=2.2 && readings.count>=3 else {return}
        // Skip syllables during setup. If someone is talking throughout,
        // use the least open third rather than zeroing on a wide vowel.
        let steady=readings.filter {
            $0.values[.open]<0.027 && $0.jaw<0.14 && $0.round<0.5 && $0.smile<0.68
        }
        if steady.count>=6 {
            zero=Measurements.neutral(steady)
        } else if elapsed>=1.75 {
            let best=readings.sorted { $0.values[.open]<$1.values[.open] }
            zero=Measurements.neutral(Array(best.prefix(max(3,best.count/3))))
        } else {return}
        readings.removeAll(keepingCapacity:false)
        calibrating=false
    }

    private static func opening(_ ratio:Double,blink:Double,wide:Double,full:Bool,closed:inout Bool) -> Double {
        let level = smoothstep(0.23,0.97,ratio)
        let known = full ? smoothstep(0.16,0.81,blink) : 0
        let shut = max(1-level,known)
        closed = shut > (closed ? 0.61:0.86) || ratio < 0.32
        if closed { return 0 }
        // A smile can lower the upper eyelids without fully closing them.
        let squint = full ? level*0.64+(1-known)*0.36:level
        let widen = max(smoothstep(1.12,1.54,ratio),smoothstep(0.12,0.60,wide))
        return clamp(squint+0.16*widen,0.14,1.16)
    }

    mutating func solve(_ m:Measurements) -> Pose {
        let v=m.values, n=zero.values
        func delta(_ a: Axis) -> Double { v[a]-n[a] }
        func quiet(_ x: Double, _ band:Double) -> Double { copysign(max(0,abs(x)-band),x) }
        func relative(_ current:Double, _ rest:Double) -> Double { (current-rest)/max(0.26,1-rest) }
        var p = Pose()
        p[.yaw]=clamp(quiet(delta(.yaw),0.48)*1.22,-30,30)
        p[.pitch]=clamp(quiet(delta(.pitch),0.65)*1.32,-27,27)
        p[.roll]=clamp(quiet(delta(.roll),0.35)*1.48,-30,30)
        p[.eyeL] = Self.opening(v[.eyeL]/n[.eyeL],blink:relative(m.blinkL,zero.blinkL),
                                wide:m.brightL-zero.brightL,full:m.full,closed:&didCloseL)
        p[.eyeR] = Self.opening(v[.eyeR]/n[.eyeR],blink:relative(m.blinkR,zero.blinkR),
                                wide:m.brightR-zero.brightR,full:m.full,closed:&didCloseR)
        // Couple only when close. A deliberate wink must keep its other eye.
        let gap=abs(p[.eyeL]-p[.eyeR])
        if gap<0.30 {
            let a = (p[.eyeL]+p[.eyeR])*0.5
            p[.eyeL]=0.18*p[.eyeL]+0.82*a; p[.eyeR]=0.18*p[.eyeR]+0.82*a
        }
        if max(p[.eyeL],p[.eyeR]) < 0.38 {
            p[.eyeX]=filtered[.eyeX]; p[.eyeY]=filtered[.eyeY]
        } else {
            let gx = delta(.eyeX)*6.2, gy = delta(.eyeY)*10.3
            let x = m.full ? 0.67*gx+0.70*(m.lookX-zero.lookX):gx
            let y = m.full ? 0.56*gy+0.75*(m.lookY-zero.lookY):gy
            p[.eyeX]=clamp(quiet(x,0.065),-0.94,0.94)
            p[.eyeY]=clamp(quiet(y,0.092),-0.80,0.80)
        }
        // The landmark mesh only approximates depth near the mouth. At
        // oblique angles expand the dead zone instead of amplifying a nod
        // into a smile or converting a turn into a one-sided expression.
        let turn=smoothstep(8,32,abs(delta(.yaw)))
        let nod=smoothstep(5,26,abs(delta(.pitch)))
        let oblique=max(turn,nod)
        let full=m.full && zero.full
        let distance=max(0,delta(.open)-0.005)
        let jaw=full ? max(0,m.jaw-zero.jaw-0.016):0
        let opening=full ? distance*4.15+jaw*0.39:distance*4.85
        p[.open]=clamp(opening*smoothstep(0.001,0.013,distance))
        let speech=smoothstep(0.003,0.042,distance)
        let narrow=smoothstep(0.018,0.100,zero.wide-m.wide)
        let round=full ? relative(m.round,zero.round):0
        let purse=full ? 0.60*narrow+1.06*round:1.20*narrow
        p[.purse]=clamp(purse-0.095-oblique*0.09)

        // A stretched vowel and a lowered jaw can both move the lip
        // corners. Neither is sufficient to produce a smile. Measure up
        // and down separately: frown scores are often tiny on a real pout.
        let arc=delta(.form)
        let band=0.0046+turn*0.004+nod*0.003
        let nodLift=0.00048*max(0,-delta(.pitch)-4)
        let rise=clamp((arc-band-nodLift-0.0035*speech)*26)
        let drop=clamp((-arc-band-0.15*min(0.12,distance)-0.003*speech)*31)
        let expansion=clamp((m.wide-zero.wide-0.016)*14)
        var up=rise*(1.18-0.26*speech)+expansion*min(rise,0.28)
        var down=drop*1.22
        if full {
            let stretching=clamp((m.stretch-zero.stretch)*2.2)
            let pressing=clamp((m.press-zero.press)*2.0)
            let confidence=relative(m.smile,zero.smile)
            let lift=clamp((confidence-0.055-0.045*speech-0.045*oblique)*1.18)
            let lower=clamp((m.frown-zero.frown-0.018-oblique*0.046)*5.3)
            let corners=rise*(0.51-0.11*speech-0.14*oblique)
            let widen=0.16*expansion*max(lift,rise)
            up=(0.73*lift+corners+widen)*(1-0.50*stretching*(1-lift))
            down=0.91*drop+0.76*lower+0.20*pressing*max(drop,lower)
        }
        let signed=quiet(up-down,0.029)
        p.cornerLift=clamp(signed*(signed<0 ? 1.18:1.04),-1,1)*(1-(signed<0 ? 0.34:0.91)*p[.purse])
        let tilt=quiet(delta(.smirk),0.006+0.016*turn+0.005*nod)
        let pull=full ? quiet(m.pull-zero.pull,0.065+oblique*0.115):0
        let twist=full ? 21*tilt+0.87*pull:31*tilt
        p[.smirk]=clamp(twist,-1,1)*(1-0.86*p[.purse])*(1-0.43*oblique)
        p[.blush]=smoothstep(0.45,0.99,p.cornerLift)

        // Brow height and medial angle are independent. A raised pair
        // opens the eyes; a raised inner brow tilts them the other way.
        let gain=full ? 15.8:22.5
        func brow(_ a:Axis,_ score:Double) -> Double {
            let g=delta(a)*gain+(full ? 0.88*score:0)
            return clamp(quiet(g,0.066+oblique*0.078)*(1-0.38*oblique),-1,1)
        }
        p[.browL]=brow(.browL,m.upL-zero.upL)
        p[.browR]=brow(.browR,m.upR-zero.upR)
        let angle=quiet(delta(.slant),0.0036+nod*0.005+turn*0.003)
        let lowered=max(0,m.down-zero.down-0.058-0.13*oblique)
        let raised=max(0,m.inner-zero.inner-0.72*max(0,m.outer-zero.outer)-0.042)
        let slant=full ? 33*angle+1.18*lowered-1.22*raised:50*angle
        p[.slant]=clamp(slant*(1-0.43*oblique),-1,1)
        func tension(_ a:Axis,_ squeeze:Double) -> Double {
            let crease=full ? clamp(squeeze-0.07):0
            let press=0.18*max(0,p[.slant])+0.26*crease
            let wide=0.065*max(0,p[.browL]+p[.browR]-0.58)
            return clamp(p[a]*(1-press+wide),0,1.18)
        }
        p[.eyeL]=tension(.eyeL,m.squintL-zero.squintL)
        p[.eyeR]=tension(.eyeR,m.squintR-zero.squintR)
        return p
    }

    public mutating func advance(_ face:FaceFrame?, now:Double, mirror:Bool) -> Pose {
        let dt = clamp(now-(last ?? now-0.05),0.004,0.12)
        last=now
        var target = Pose()
        let data = face.flatMap(Measurements.init)
        if let m=data {
            lastSeen=now
            if calibrating { sample(m,now); target.cornerLift=0 }
            if !calibrating {
                target=solve(m)
                let span=max(8,(m.faceHeight+zero.faceHeight)*0.5)
                let delta=(zero.templeY-m.templeY)/span
                // Quiet the first 1.2% of head-height jitter. Rising and
                // dipping are independent of looking up and looking down.
                elevation=tanh(copysign(max(0,abs(delta)-0.012),delta)*4.4)
            } else {elevation=0}
        } else if let seen=lastSeen, now-seen<0.115 {
            target=filtered
        } else {
            didCloseL=false; didCloseR=false
            elevation=0
            if calibrating { calibrationStart=nil; readings.removeAll(keepingCapacity:true) }
        }
        for a in Pose.expressions {
            let delta=target[a]-filtered[a]
            let rate: Double
            if data==nil || calibrating {
                rate = 8.8
            } else {
                switch a {
                case .eyeL,.eyeR:
                    if target[a]==0 { filtered[a]=0; continue }
                    rate = 20+26*abs(delta)
                case .open: rate=26+26*abs(delta)
                case .purse: rate=17+16*abs(delta)
                case .form: rate=10.5+12*min(1,abs(delta))
                case .eyeX,.eyeY: rate=8+14*abs(delta)
                case .browL,.browR,.slant,.smirk: rate=10+9*abs(delta)
                case .blush: rate=7.5
                default: rate=8+min(32,abs(delta)*2.4)
                }
            }
            filtered[a] += (1-exp(-rate*dt))*delta
            if abs(target[a]-filtered[a]) < 0.001 { filtered[a]=target[a] }
        }
        carriage.advance(elevation,dt:dt,pose:&filtered)
        hair.apply(&filtered,dt:dt)
        return mirror ? filtered.reflected():filtered
    }
}
