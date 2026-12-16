import Foundation

extension Pose {
    static let expressions = [Axis.yaw,.pitch,.roll,.eyeL,.eyeR,.eyeX,.eyeY,.browL,.browR,.open,.form,.purse,.blush,.slant,.smirk]

    public func reflected() -> Self {
        var p=self
        for a in [Axis.yaw,.roll,.eyeX,.smirk,.ribbon,.rear,.fringe,.antenna,.antennaEnd,.plume,.tail,.ends,.pendant,.crystal] {
            p[a] = -self[a]
        }
        p[.curl] = -self[.ringL]; p[.ringL] = -self[.curl]
        p[.tipL] = -self[.tipR]; p[.tipR] = -self[.tipL]
        p[.waveL] = -self[.waveR]; p[.waveR] = -self[.waveL]
        p[.flowL] = -self[.flowR]; p[.flowR] = -self[.flowL]
        p[.fibreL] = -self[.fibreR]; p[.fibreR] = -self[.fibreL]
        p[.loopL] = -self[.loopR]; p[.loopR] = -self[.loopL]
        p[.fringeL] = -self[.fringeR]; p[.fringeR] = -self[.fringeL]
        p[.templeL] = -self[.templeR]; p[.templeR] = -self[.templeL]
        p[.eyeL]=self[.eyeR]; p[.eyeR]=self[.eyeL]
        p[.browL]=self[.browR]; p[.browR]=self[.browL]
        p[.signL]=self[.signR];p[.signR]=self[.signL]
        p[.liftL]=self[.liftR];p[.liftR]=self[.liftL]
        p[.armXL] = -self[.armXR];p[.armXR] = -self[.armXL]
        p[.armYL]=self[.armYR];p[.armYR]=self[.armYL]
        p[.heartX] = -self[.heartX]
        return p
    }
}

// A damped vertical carriage followed by a softer suspended mass. The
// relative displacement drives trailing hair and cloth, never the grip.
struct VerticalFollow {
    private var height=0.0, velocity=0.0, tip=0.0, tipVelocity=0.0
    mutating func advance(_ target:Double,dt:Double,pose:inout Pose) {
        guard dt.isFinite,dt>=0,dt<=0.25,target.isFinite else {
            self=Self();pose.bodyLift=0;pose.hairBounce=0;return
        }
        let n=max(1,Int(ceil(dt*120-1e-8))),h=dt/Double(n)
        let goal=clamp(target,-1,1)
        for _ in 0..<n {
            velocity += ((goal-height)*169-22.1*velocity)*h
            height += velocity*h
            tipVelocity += ((height-tip)*67.24-9.35*tipVelocity)*h
            tip += tipVelocity*h
        }
        pose.bodyLift=clamp(height,-1,1)
        pose.hairBounce=clamp(1.37*(height-tip),-1,1)
    }
}

private typealias Vector=SIMD2<Double>
private struct Driver {
    var translation:Vector, tilt:Double
    init(_ p:Pose) {
        translation=Vector(clamp(p[.yaw],-30,30)*26/30,-clamp(p[.pitch],-30,30)*14/30)
        tilt=clamp(p[.roll],-30,30)*0.52*Double.pi/180
    }
    func pivot(_ strand:Strand) -> Vector {
        let q=strand.anchor-Vector(620,658)
        let c=cos(tilt)-1,s=sin(tilt)
        return strand.gain*(translation+Vector(q.x*c+q.y*s,q.y*c-q.x*s))
    }
}

private struct Pendulum {
    var angle=Vector.zero, speed=Vector.zero, baseVelocity=Vector.zero
    mutating func step(_ strand:Strand,velocity:Vector,tilt:Double,dt:Double) {
        // A short low-pass on the moving pivot rejects landmark quantization.
        let dv=(velocity-baseVelocity)*(1-exp(-dt*23))
        baseVelocity += dv
        let motion=Vector(tanh(dv.x/(dt*3100)),tanh(dv.y/(dt*3100)))*3100
        let pull=tilt*strand.tilt
        let force=Strand.gravity*Vector(sin(pull),cos(pull))-motion
        let a=strand.root
        let f1=(force.x*cos(angle.x)-force.y*sin(angle.x))/a.length
        var acc=Vector(f1-a.stiffness*angle.x-a.drag*speed.x,0)
        if let b=strand.tip {
            // Coupled planar double pendulum. Solve M(q) q'' = f for both
            // absolute link angles, including the reaction of the distal mass
            // and a torsional spring/damper at their shared joint.
            let m=strand.mass, r=b.length/a.length
            let d=angle.x-angle.y, c=cos(d), s=sin(d)
            let twist=b.stiffness*d+b.drag*(speed.x-speed.y)*0.58
            let f2=(force.x*cos(angle.y)-force.y*sin(angle.y))/b.length
            let u=acc.x-m*r*(s*speed.y*speed.y+r*twist)
            let v=f2+s*speed.x*speed.x/r+twist-0.42*b.drag*speed.y
            acc=Vector(u-m*r*c*v,v-c*u/r)/(1-m*c*c)
        }
        speed += dt*acc
        angle += dt*speed
        for i in 0..<2 {
            // An inelastic end stop is only reached on discontinuous inputs.
            if abs(angle[i])>0.43 {
                angle[i]=copysign(0.43,angle[i])
                speed[i]=0
            } else if abs(angle[i])<1e-7 && abs(speed[i])<1e-6 {
                angle[i]=0; speed[i]=0
            }
        }
    }
    func output(_ joint:Joint,_ i:Int) -> Double {
        tanh(sin(angle[i])*joint.length/joint.travel)
    }
}

/// Inertial motion in artwork space. Only the accessory parameters
/// are written. Each segment keeps constant length, with a maximum step of 1/120 s.
public struct HairMotion {
    private var chains=[Pendulum](repeating:Pendulum(),count:Strand.rig.count)
    private var last:Driver?
    public init() {}
    public mutating func apply(_ p:inout Pose,dt raw:Double) {
        let target=Driver(p)
        let interval=raw.isFinite && raw>0 && raw<=0.25 ? raw:0
        if raw>0.25 || raw<0 || !raw.isFinite {
            self=HairMotion()
        }
        let previous=last ?? target
        last=target
        let n=max(1,Int(ceil(interval*120-1e-8)))
        let h=interval/Double(n)
        for (i,strand) in Strand.rig.enumerated() {
            if h>1e-7 {
                let velocity=(target.pivot(strand)-previous.pivot(strand))/interval
                for j in 1...n {
                    let k=Double(j)/Double(n)
                    let tilt=previous.tilt+(target.tilt-previous.tilt)*k
                    chains[i].step(strand,velocity:velocity,tilt:tilt,dt:h)
                }
            }
            p[strand.root.channel]=chains[i].output(strand.root,0)
            if let tip=strand.tip {
                p[tip.channel]=chains[i].output(tip,1)
            }
        }
    }
}
