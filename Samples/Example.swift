import Foundation
import FaceCaptKit

/// A no-camera consumer, compiled against the public Swift interface only.
@main struct Example {
    static func main() throws {
        let directory=URL(fileURLWithPath:CommandLine.arguments.dropFirst().first ?? "Model/Denia")
        let renderer=try MetalRenderer(directory:directory)
        let names=renderer.layerNames
        var demo=Demo()
        let pose=demo.pose(at:2.0)
        print("Drawable meshes",names.count)
        for axis in Axis.allCases {
            print(axis.rawValue,axis.title,String(format:"%.3f",pose[axis]))
        }
        print("Camera devices",Lens.devices().count)
        _=try Tracker(full:true)
        print("FaceCaptKit loaded successfully.")
    }
}
