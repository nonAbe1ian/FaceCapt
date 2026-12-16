// Export the exact same poses, channels, spring coefficients and demo frames
// as FaceCaptKit. Do not maintain a parallel hand-written parameter table.
import Foundation

@main enum Export {
    static func main() throws {
        let axes = Axis.allCases
        func key(_ a:Axis) -> String { String(describing:a) }
        func joint(_ j:Joint) -> [Any] { [key(j.channel),j.length,j.stiffness,j.drag,j.travel] }
        func pose(_ p:Pose) -> [String:Double] {
            var result=Dictionary(uniqueKeysWithValues: axes.map { (key($0),p[$0]) })
            result["bodyLift"]=p.bodyLift
            result["hairBounce"]=p.hairBounce
            return result
        }
        let names = Dictionary(uniqueKeysWithValues: axes.map { ($0.rawValue,key($0)) })
        let rig:[[Any]] = Strand.rig.map { s in
            [s.anchor.x-620,s.anchor.y-658,s.gain,s.tilt,s.mass,joint(s.root),s.tip.map(joint) ?? []]
        }
        let moods = Mood.allCases.map { m -> [String:Any] in
            ["title":m.title, "pose":pose(m.apply(to:Pose()))]
        }
        let groups = MovingPart.allCases.map { g -> [String:Any] in
            ["title":g.title, "axes":g.channels.map(key)+(g == .longHair ? ["hairBounce"]:[])]
        }
        func values(_ p:Pose) -> [Float] {
            axes.map { Float(p[$0]) } + [Float(p.bodyLift),Float(p.hairBounce)]
        }
        let demo = Demo.sequence().map(values)
        // Use the same idle blinks, eye movements and hair cycle as the Mac player.
        let idle = (0..<(12*Demo.framesPerSecond)).map { i in
            let p = Pose.companionStandby(seconds:Double(i)/Double(Demo.framesPerSecond),restOpening:0)
            return values(p)
        }
        let config:[String:Any] = ["aliases":Axis.externalBindings.mapValues{[key($0.0),$0.1]},"keys":axes.map(key)+["bodyLift","hairBounce"],"names":names,"rest":pose(Pose()),
            "moods":moods,"groups":groups,"rig":rig,"gravity":Strand.gravity,
            "frames":demo,"companionIdle":idle,"fps":Demo.framesPerSecond]
        let data = try JSONSerialization.data(withJSONObject:config,options:[.sortedKeys])
        FileHandle.standardOutput.write(data)
    }
}
