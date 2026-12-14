import Foundation
#if canImport(FaceCaptKit)
import FaceCaptKit
#endif

/// Only the avatar parameters from the offline regression tests travel
/// to the artist tools. No source pixels, sound, mesh or face coefficients.
enum TrackingReplay {
    static func load(_ name:String) throws -> [Pose] {
        let data=try Data(contentsOf:URL(fileURLWithPath:"Build/"+name+".json"))
        let records=try JSONDecoder().decode([[Double]].self,from:data)
        return records.map { row in
            precondition(row.count==Axis.allCases.count)
            var p=Pose()
            for (key,value) in zip(Axis.allCases,row) {
                precondition(key.range.contains(value))
                p[key]=value
            }
            return p
        }
    }
}
