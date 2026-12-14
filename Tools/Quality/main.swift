import Foundation
import simd

typealias V = SIMD2<Double>
extension DeniaModel {
    func xy(_ mesh:Int,_ i:Int) -> V {
        let v=csmGetDrawableVertexPositions(handle)[mesh]![i]
        return V(620+1240*Double(v.X),599-1240*Double(v.Y))
    }
}
func cross2(_ x:V,_ y:V) -> Double { x.x*y.y-x.y*y.x }

/// Pin markers in actual runtime triangles on the neutral rig. Never use the
/// atlas coordinates to infer the positions after a parameter change.
struct Pin {
    let mesh:Int
    let vertex:SIMD3<Int>
    let coeff:SIMD3<Double>
    init(_ m:DeniaModel,_ id:String,_ x:Double,_ y:Double) {
        mesh=m.names.firstIndex(of:id)!
        let ix=csmGetDrawableIndices(m.handle)[mesh]!
        let pt=V(x,y)
        for k in stride(from:0,to:m.indexCounts[mesh],by:3) {
            let i=Int(ix[k]),j=Int(ix[k+1]),n=Int(ix[k+2])
            let a=m.xy(mesh,i), b=m.xy(mesh,j)-a, c=m.xy(mesh,n)-a
            let det=cross2(b,c)
            if abs(det)<1e-6 { continue }
            let u=cross2(pt-a,c)/det, v=cross2(b,pt-a)/det
            if min(u,v,1-u-v)>=(-0.001) {
                vertex=SIMD3(i,j,n)
                coeff=SIMD3(1-u-v,u,v)
                return
            }
        }
        fatalError("Could not pin \(id) at \(pt)")
    }
    func at(_ m:DeniaModel) -> V {
        m.xy(mesh,vertex.x)*coeff.x+m.xy(mesh,vertex.y)*coeff.y+m.xy(mesh,vertex.z)*coeff.z
    }
}

func check(_ modelPath:String,_ output:String) throws {
    let model=try DeniaModel(at:URL(fileURLWithPath:modelPath))
    model.update(Pose())
    // This is the same physical set of painted points on both rigs. Angles
    // move, all facial expressions stay at rest in the controlled sweep.
    let markers=[
        Pin(model,"ScleraR",480,509), Pin(model,"ScleraL",745,495),
        Pin(model,"FacePlate",503,607), Pin(model,"FacePlate",737,595),
        Pin(model,"FacePlate",621,683), Pin(model,"FacePlate",520,559),
        Pin(model,"FacePlate",722,554), Pin(model,"Nose",618,563),
        Pin(model,"ClosedMouth",620,614), Pin(model,"BrowR",506,418),
        Pin(model,"BrowL",704,414), Pin(model,"ScleraR",559,507),Pin(model,"ScleraL",671,500)
    ]
    func current() -> [V] { markers.map { $0.at(model) } }
    let base=current()
    func distance(_ points:[V],_ i:Int,_ j:Int) -> Double {simd_length(points[i]-points[j])}
    let pairs:[(String,Int,Int)]=[("eyeSpan",0,1),("jawWidth",2,3),("cheekSpan",5,6),
                  ("lipToChin",8,4),("noseToLip",7,8),("innerEyeSpan",11,12)]
    var maximum=[String:Double](), mean=[String:Double](), count=0
    var worstAngles=[String:[Double]]()
    func record(_ label:String,_ d:Double,_ p:Pose) {
        let v=abs(d)
        if v>maximum[label,default:-1] {
            maximum[label]=v
            worstAngles[label]=[p[.yaw],p[.pitch],p[.roll]]
        }
        mean[label,default:0]+=v
    }
    func eval(_ p:Pose) {
        count+=1; model.update(p)
        let xy=current()
        for (name,i,j) in pairs {
            record(name+"ChangePct",(distance(xy,i,j)/distance(base,i,j)-1)*100,p)
        }
        let avg0=base.reduce(V.zero,+)/Double(base.count), avg=xy.reduce(V.zero,+)/Double(xy.count)
        // Best fitting rigid transform only, no scale, no anisotropic fit.
        var c=0.0, s=0.0
        for i in xy.indices {
            let a=base[i]-avg0, b=xy[i]-avg
            c+=simd_dot(a,b); s+=cross2(a,b)
        }
        let len=hypot(c,s)
        c/=len; s/=len
        var square=0.0, high=0.0
        for i in xy.indices {
            let a=base[i]-avg0
            let err=simd_length(xy[i]-(avg+V(a.x*c-a.y*s,a.y*c+a.x*s)))
            square+=err*err; high=max(high,err)
        }
        record("fittedRMSPixels",sqrt(square/Double(xy.count)),p)
        record("fittedWorstPointPixels",high,p)
    }
    // 1,181 poses including keyforms, intermediate parameter combinations,
    // and the complete demo timeline with expression axes held neutral.
    for ix in -4...4 { for iy in -4...4 { for iz in -4...4 {
        var p=Pose()
        p[.yaw]=Double(ix)*7.5; p[.pitch]=Double(iy)*7.5; p[.roll]=Double(iz)*7.5
        eval(p)
    }}}
    var demo=Demo()
    for k in 0..<360 {
        let drive=demo.pose(at:Double(k)/30)
        var pose=Pose()
        for key in [Axis.yaw,.pitch,.roll] { pose[key]=drive[key] }
        eval(pose)
    }
    for k in 0..<92 {
        let t=Double(k)/91
        var pose=Pose()
        pose[.yaw]=sin(t*6.28)*30; pose[.pitch]=cos(t*12.56)*30; pose[.roll]=sin(t*18.84)*30
        eval(pose)
    }
    mean=mean.mapValues { $0/Double(count) }
    let report:[String:Any]=["meshCount":model.count,"anglePoses":count,"markers":markers.count,
                             "mean":mean,"peak":maximum,"peakAnglesDegrees":worstAngles]
    let data=try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys])
    try data.write(to:URL(fileURLWithPath:output),options:.atomic)
    print(modelPath,"pose count",count)
    for key in maximum.keys.sorted() {
        print(key,String(format:"mean %.4f peak %.4f",mean[key]!,maximum[key]!))
    }
}
try check("Model/Denia","Review/Shape.json")
try checkMotion()
try checkArms()
