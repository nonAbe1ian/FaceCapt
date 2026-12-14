import Foundation
import simd

private struct Tri {
    let a,b,c:Int
    let mesh:Int
    let area:Double
    let low:Bool
    func shape(_ vertices:[V]) -> simd_double2x2 {
        simd_double2x2(columns:(vertices[b]-vertices[a],vertices[c]-vertices[a]))
    }
}
private struct Measurements {
    var worstArea=0.0,vertical=0.0,stretch=0.0,meanStretch=0.0
    var count=0
    mutating func sample(_ vertices:[V],_ base:[V],_ tris:[Tri]) {
        for tri in tris {
            let F=tri.shape(vertices)*tri.shape(base).inverse
            let det=F.determinant
            worstArea=max(worstArea,abs(det-1))
            vertical=max(vertical,abs(vertices[tri.a].y-base[tri.a].y),
                         abs(vertices[tri.b].y-base[tri.b].y),abs(vertices[tri.c].y-base[tri.c].y))
            // Singular values measure intrinsic stretch, ignoring translations
            // and rotation. Evaluate the exact same artwork triangles both times.
            let h=(simd_length_squared(F.columns.0)+simd_length_squared(F.columns.1))*0.5
            let d=sqrt(max(0,h*h-det*det))
            let change=max(abs(sqrt(h+d)-1),abs(sqrt(max(0,h-d))-1))
            stretch=max(stretch,change)
            meanStretch+=change
            count+=1
        }
    }
    var output:[String:Double] {
        ["peakVerticalShiftPx":vertical,"peakAreaChangePercent":worstArea*100,
         "peakStretchPercent":stretch*100,"meanStretchPercent":meanStretch*100/Double(count)]
    }
}

func checkMotion() throws {
    let m=try DeniaModel(at:URL(fileURLWithPath:"Model/Denia"))
    m.update(Pose())
    let points=csmGetDrawableVertexPositions(m.handle)!
    func vertices(_ values:inout [V]) {
        for i in 0..<m.count {
            let first=m.vStarts[i],v=points[i]!
            for j in 0..<m.vertexCounts[i] {
                values[first+j]=V(620+1240*Double(v[j].X),599-1240*Double(v[j].Y))
            }
        }
    }
    var base=Array(repeating:V.zero,count:m.totalVertices)
    vertices(&base)
    var triangles=[Tri]()
    let names=["Nape","BlueUnder","LooseLoop","InnerWave","ReturnLoop","LongWave","LongTip","Filament","Cascade"]
    for i in 0..<m.count {
        let ix=csmGetDrawableIndices(m.handle)[i]!
        for t in stride(from:0,to:m.indexCounts[i],by:3) {
            let a=m.vStarts[i]+Int(ix[t]),b=m.vStarts[i]+Int(ix[t+1]),c=m.vStarts[i]+Int(ix[t+2])
            let low=names.contains(String(m.names[i].dropLast())) && min(base[a].y,base[b].y,base[c].y)>=805
            let area=cross2(base[b]-base[a],base[c]-base[a])
            precondition(abs(area)>1e-6,"Degenerate neutral triangle in \(m.names[i])")
            triangles.append(Tri(a:a,b:b,c:c,mesh:i,area:area,low:low))
        }
    }
    let low=triangles.filter(\.low)
    var pos=base
    var main=Measurements()
    var flips=[String:Int](),risk=[String:Double]()
    var faceRatio=0.0
    var frames=Demo.sequence()
    let timeline=frames.count
    for i in 0..<512 {
        var p=Pose()
        for (j,a) in Axis.allCases.enumerated() {
            let tt=Double(i)/511, r=a.range
            let v=i<32 ? ((i>>((j*3)%5))&1==0 ? 0.0:1.0):0.5+0.5*sin((Double(j+1)*5.77+11.8)*tt+Double(j)*2.9)
            p[a]=r.lowerBound+v*(r.upperBound-r.lowerBound)
        }
        frames.append(p)
    }
    let skin=m.names.firstIndex(of:"FacePlate")!
    for (f,p) in frames.enumerated() {
        m.update(p)
        vertices(&pos)
        for tri in triangles {
            let area=cross2(pos[tri.b]-pos[tri.a],pos[tri.c]-pos[tri.a])
            if !area.isFinite || area/tri.area<=0 { flips[m.names[tri.mesh],default:0]+=1 }
            if tri.mesh==skin {faceRatio=max(faceRatio,abs(area/tri.area-1))}
            if area/tri.area<0.1 {risk[m.names[tri.mesh]]=min(risk[m.names[tri.mesh],default:1],area/tri.area)}
        }
        if f<timeline {
            main.sample(pos,base,low)
        }
    }
    print("Triangles",triangles.count,"frames",frames.count,"inversions",flips,"skin area peak %",100*faceRatio)
    print("Low hair triangles",low.count,"new",main.output)
    let stats:[String:Any]=["frames":timeline,"additionalPoses":frames.count-timeline,"triangles":triangles.count,
        "inversions":flips,"maxFacePlateAreaChangePct":faceRatio*100,"lowerHairMinY":805,
        "lowerHairTriangles":low.count,"lowerHairDuringDemo":main.output]
    try JSONSerialization.data(withJSONObject:stats,options:[.prettyPrinted,.sortedKeys])
        .write(to:URL(fileURLWithPath:"Review/Geometry.json"))
    if !risk.isEmpty {print("Small triangles",risk)}
    if !flips.isEmpty || main.vertical>0.05 || main.stretch>0.10 || faceRatio>0.0001 {exit(1)}
}
