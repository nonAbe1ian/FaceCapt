// Export the exact same poses, channels, spring coefficients and demo frames
// as FaceCaptKit. Do not maintain a parallel hand-written parameter table.
import Foundation

@main enum Export {
    static func main() throws {
        let axes = Axis.allCases
        func key(_ a:Axis) -> String { String(describing:a) }
        func joint(_ j:Joint) -> [Any] { [key(j.channel),j.length,j.stiffness,j.drag,j.travel] }
        func pose(_ p:Pose) -> [String:Double] {
            Dictionary(uniqueKeysWithValues: axes.map { (key($0),p[$0]) })
        }
        let names = Dictionary(uniqueKeysWithValues: axes.map { ($0.rawValue,key($0)) })
        let rig:[[Any]] = Strand.rig.map { s in
            [s.anchor.x-620,s.anchor.y-658,s.gain,s.tilt,s.mass,joint(s.root),s.tip.map(joint) ?? []]
        }
        let moods = Mood.allCases.map { m -> [String:Any] in
            ["title":m.title, "pose":pose(m.apply(to:Pose()))]
        }
        let groups = MovingPart.allCases.map { g -> [String:Any] in
            ["title":g.title, "axes":g.channels.map(key)]
        }
        let demo = Demo.sequence().map { p in axes.map { Float(p[$0]) } }
        let config:[String:Any] = ["aliases":Axis.externalBindings.mapValues{[key($0.0),$0.1]},"keys":axes.map(key),"names":names,"rest":pose(Pose()),
            "moods":moods,"groups":groups,"rig":rig,"gravity":Strand.gravity,
            "frames":demo,"fps":Demo.framesPerSecond]
        let data = try JSONSerialization.data(withJSONObject:config,options:[.sortedKeys])
        FileHandle.standardOutput.write(data)
    }
}
