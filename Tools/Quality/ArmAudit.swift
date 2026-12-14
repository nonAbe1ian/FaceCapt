import Foundation
import simd

/// Measure actual positions in the runtime triangular mesh rather than
/// assuming a moving parameter produces a moving (or independent) arm.
func checkArms()throws {
    let model=try DeniaModel(at:URL(fileURLWithPath:"Model/Denia"))
    var report=[[String:Any]]()
    for right in [true,false] {
        let suffix=right ? "R":"L"
        var p=Pose()
        p.setHands(right:right ? .peace:.relaxed,left:right ? .relaxed:.peace)
        model.update(p)
        let wrist=Pin(model,"Peace"+suffix,right ? 243:997,908)
        let palm=Pin(model,"Peace"+suffix,right ? 247:993,799)
        let elbow=Pin(model,"Forearm"+suffix,right ? 228:1012,1376)
        let seat=Pin(model,"Sleeve"+suffix,right ? 228:1012,1376)
        let other=model.names.firstIndex(of:right ? "SleeveL":"SleeveR")!
        let rest=(0..<model.vertexCounts[other]).map{model.xy(other,$0)}
        var wrists=[V](), elbows=[V](), lengths=[Double]()
        var otherShift=0.0,sectionError=0.0,cuffDistance=0.0
        let preserved=simd_distance(palm.at(model),wrist.at(model))
        for i in -8...8 {
            for j in -8...8 {
                p[right ? .armXR:.armXL]=Double(i)/8
                p[right ? .armYR:.armYL]=Double(j)/8
                model.update(p)
                let w=wrist.at(model),e=elbow.at(model)
                wrists.append(w);elbows.append(e)
                lengths.append(simd_distance(w,e))
                sectionError=max(sectionError,simd_distance(seat.at(model),e))
                cuffDistance=max(cuffDistance,abs(simd_distance(palm.at(model),w)/preserved-1))
                for k in rest.indices {otherShift=max(otherShift,simd_distance(model.xy(other,k),rest[k]))}
            }
        }
        func span(_ points:[V],_ dim:Int)->Double {
            let values=points.map{$0[dim]}
            return values.max()!-values.min()!
        }
        let dx=span(wrists,0),dy=span(wrists,1)
        let ex=span(elbows,0),ey=span(elbows,1)
        let row:[String:Any]=["modelArm":suffix,"poses":wrists.count,"cuffTravelPx":[dx,dy],
              "elbowTravelPx":[ex,ey],"projectedForearmLengthPx":[lengths.min()!,lengths.max()!],
              "oppositeSleeveDriftPx":otherShift,"elbowSeparationMaxPx":sectionError,
              "handToCuffLengthChangeMaxPercent":100*cuffDistance]
        print("Arm",row)
        precondition(dx>245 && dy>269 && ex>50 && ey>50 && ex<dx*0.6 && ey<dy*0.6)
        precondition(otherShift<0.01 && sectionError<9 && cuffDistance<0.025)
        report.append(row)
    }
    let json=try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys])
    try json.write(to:URL(fileURLWithPath:"Review/ArmMotion.json"),options:.atomic)
}
