import Foundation

@main struct TestPhysics {
    static func main() throws {
        let axes=Axis.allCases.filter { !Pose.expressions.contains($0) && !Axis.hands.contains($0) }
        let outputs=Strand.rig.flatMap { [$0.root.channel,$0.tip?.channel].compactMap { $0 } }
        precondition(Set(axes)==Set(outputs) && outputs.count==axes.count)

        let groups=MovingPart.allCases.flatMap(\.channels)
        precondition(Set(axes)==Set(groups) && groups.count==axes.count)

        func drive(_ fps:Int,at clock:Int=15) -> [Pose] {
            var chain=HairMotion()
            var list=[Pose]()
            for frame in 0...fps*6 {
                let t=Double(frame)/Double(fps)
                let a=sin(.pi*1.3*t)*smoothstep(0,0.5,t)*(1-smoothstep(2.7,3.2,t))
                var p=Pose()
                p[.yaw]=20*a; p[.roll]=15*a; p[.pitch]=13*a*sin(4*t)
                p[.eyeL]=0.73;p[.browL]=0.23;p[.form]=0.34
                let fixed=p
                chain.apply(&p,dt:1/Double(fps))
                let same=p.reflected().reflected()
                for key in Axis.allCases {
                    precondition(p[key]==same[key] && key.range.contains(p[key]))
                    if Pose.expressions.contains(key) {precondition(p[key]==fixed[key])}
                }
                if frame%(fps/clock)==0 {list.append(p)}
            }
            return list
        }
        let slow=drive(15), regular=drive(30), fine=drive(120)
        let balanced=drive(20,at:20),ref20=drive(120,at:20)
        let timeline=Demo.sequence()
        for group in MovingPart.allCases {
            var mix=MotionMix()
            mix[group]=0
            for frame in timeline {
                let mixed=mix.apply(to:frame)
                for axis in Axis.allCases {
                    precondition(mixed[axis]==(group.channels.contains(axis) ? 0:frame[axis]))
                }
            }
        }
        func peak(_ poses:[Pose],_ a:Axis)->Double { poses.map {abs($0[a])}.max()! }
        var report=[[String:Any]]()
        for key in axes {
            func rms(_ poses:[Pose],_ truth:[Pose]=fine) -> Double {
                let squares=zip(truth,poses).map { pow($0[key]-$1[key],2) }
                return sqrt(squares.reduce(0,+)/Double(squares.count))
            }
            let end=abs(regular.last![key])
            let maxDriven=peak(regular,key), maxDemo=peak(timeline,key)
            print(key.title, String(format:"demo %.4f fast %.4f rms15 %.5f rms30 %.5f settle %.7f",maxDemo,maxDriven,rms(slow),rms(regular),end))
            precondition(end<0.001 && maxDriven>0.03 && maxDemo>0.008)
            precondition(rms(slow)<0.07 && rms(regular)<0.025 && rms(balanced,ref20)<0.04)
            report.append(["parameter":key.rawValue,"peak":maxDriven,"demoPeak":maxDemo,"settled":end,
                           "rms15vs120":rms(slow),"rms20vs120":rms(balanced,ref20),"rms30vs120":rms(regular)])
        }
        let diff=regular.map { abs($0[.curl]-$0[.tipR]) }.max()!
        precondition(diff>0.05)
        let ahoge=regular.map {abs($0[.antenna]-$0[.antennaEnd])}.max()!
        precondition(ahoge>0.1)
        var solver=HairMotion()
        for j in 0..<2400 {
            var p=Pose()
            p[.yaw]=j%2==0 ? -30:30
            p[.roll]=j%5==0 ? -30:30
            p[.pitch]=j%3==0 ? -30:30
            solver.apply(&p,dt:[1/15,1/20,1/30,0.15,0.003,0.087][j%6])
            precondition(axes.allSatisfy { abs(p[$0])<=1 })
        }
        for dt in [0.34,-1,Double.nan,Double.infinity] {
            var p=Pose()
            solver.apply(&p,dt:dt)
            precondition(axes.allSatisfy {p[$0]==0})
        }
        let data=try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys])
        try data.write(to:URL(fileURLWithPath:"Review/Physics.json"))
    }
}
