import Foundation
import CoreGraphics

/// Pack non-empty triangle islands only. All moves are integer texel offsets:
/// neither the source drawing nor an individual layer is ever rescaled.
private struct Island {
    let mesh:Int
    var indices:[UInt16]=[]
    var x=Int.max,y=Int.max,right=0,bottom=0,dx=0,dy=0
    var w:Int {right-x}
    var h:Int {bottom-y}
    var area:Int {w*h}
}

private struct Hole {
    let x,y,r,b:Int
    var w:Int {r-x}
    var h:Int {b-y}
    func contains(_ v:Hole) -> Bool { x<=v.x && y<=v.y && r>=v.r && b>=v.b }
}

private func pack(_ regions:inout [Island]) -> Bool {
    // Best short side fit with maximal free rectangles.
    var holes=[Hole(x:0,y:0,r:2048,b:2048)]
    let order=regions.indices.sorted { a,b in
        let lhs=max(regions[a].w,regions[a].h),rhs=max(regions[b].w,regions[b].h)
        return lhs == rhs ? regions[a].area>regions[b].area:lhs>rhs
    }
    for i in order {
        let w=regions[i].w,h=regions[i].h
        var which:Int?,limit=Int.max
        for (j,v) in holes.enumerated() where v.w>=w && v.h>=h {
            let cost=min(v.w-w,v.h-h)*4096+max(v.w-w,v.h-h)
            if cost<limit {which=j;limit=cost}
        }
        guard let pick=which else {return false}
        let x=holes[pick].x,y=holes[pick].y,r=x+w,b=y+h
        regions[i].dx=x-regions[i].x
        regions[i].dy=y-regions[i].y
        var all=[Hole]()
        for s in holes {
            if s.x>=r || s.y>=b || s.r<=x || s.b<=y {all.append(s);continue}
            if x>s.x {all.append(Hole(x:s.x,y:s.y,r:x,b:s.b))}
            if y>s.y {all.append(Hole(x:s.x,y:s.y,r:s.r,b:y))}
            if r<s.r {all.append(Hole(x:r,y:s.y,r:s.r,b:s.b))}
            if b<s.b {all.append(Hole(x:s.x,y:b,r:s.r,b:s.b))}
        }
        holes=[]
        for (j,hole) in all.enumerated() where hole.w>2 && hole.h>2 {
            if all.indices.contains(where:{ $0 != j && all[$0].contains(hole) &&
                ($0<j || !hole.contains(all[$0])) }) {continue}
            holes.append(hole)
        }
    }
    return true
}

extension Puppet {
    func compact(_ art:Art) throws -> [CGContext] {
        let n=Art.workspaceSize
        let pixels=art.sheet.data!.assumingMemoryBound(to:SIMD4<UInt8>.self)
        // An integral image gives a conservative constant-time alpha test
        // for each whole UV triangle, with a one-pixel bilinear footprint.
        let stride=n+1
        var alpha=[Int32](repeating:0,count:stride*stride)
        for j in 0..<n {
            var sum:Int32=0
            for i in 0..<n {
                if pixels[j*n+i].w>0 { sum+=1 }
                let index=j*stride+i+1
                alpha[index+stride]=sum+alpha[index]
            }
        }
        return try (0...meshes.map(\.patch.page).max()!).map { page in
            var chunks=[Island]()
            for (i,m) in meshes.enumerated() where m.patch.page==page {
                let p=m.patch
                precondition(p.ax>2 && p.ay>2 && p.ax+p.w<n-1 && p.ay+p.h<n-1,m.id)
                for before in meshes[..<i] {
                    let a=before.patch
                    precondition(a.ax+a.w+2<=p.ax || p.ax+p.w+2<=a.ax ||
                                 a.ay+a.h+2<=p.ay || p.ay+p.h+2<=a.ay,"\(before.id) overlaps \(m.id)")
                }
                var bins=[Int:Island]()
                let bin=(p.w<=196 && p.h<=196) ? 256:116
                let uv=m.uv.map { $0*2048 }
                for t in Swift.stride(from:0,to:m.indices.count,by:3) {
                    let idx=m.indices[t..<(t+3)]
                    let a=uv[Int(idx[t])],b=uv[Int(idx[t+1])],c=uv[Int(idx[t+2])]
                    let x=Int(floor(min(a.x,b.x,c.x)))-1, y=Int(floor(min(a.y,b.y,c.y)))-1
                    let r=Int(ceil(max(a.x,b.x,c.x)))+1, d=Int(ceil(max(a.y,b.y,c.y)))+1
                    precondition(x>=p.ax-1 && y>=p.ay-1 && r<=p.ax+p.w+1 && d<=p.ay+p.h+1,m.id)
                    if alpha[d*stride+r]+alpha[y*stride+x]==alpha[y*stride+r]+alpha[d*stride+x] {continue}
                    let slot=((x+1-p.ax)/bin)+((y+1-p.ay)/bin)*128
                    bins[slot,default:Island(mesh:i)].indices.append(contentsOf:idx)
                    bins[slot]!.x=min(bins[slot]!.x,x)
                    bins[slot]!.y=min(bins[slot]!.y,y)
                    bins[slot]!.right=max(bins[slot]!.right,r)
                    bins[slot]!.bottom=max(bins[slot]!.bottom,d)
                }
                precondition(!bins.isEmpty,"Empty layer \(m.id)")
                for key in bins.keys.sorted() {chunks.append(bins[key]!)}
            }
            let used=chunks.map(\.area).reduce(0,+)
            guard pack(&chunks) else {
                print("Atlas overflow, \(used) texels requested")
                throw CocoaError(.fileWriteOutOfSpace)
            }
            let output=bitmap(2048,2048)
            let dst=output.data!.assumingMemoryBound(to:SIMD4<UInt8>.self)
            for i in meshes.indices where meshes[i].patch.page==page {
                let old=meshes[i]
                var ix=[UInt16](),original=[Int](),uv=[V]()
                for region in chunks where region.mesh==i {
                    for j in region.y..<region.bottom {
                        let to=(j+region.dy)*2048+region.x+region.dx
                        (dst+to).update(from:pixels+(j*n+region.x),count:region.w)
                    }
                    var mapping=[UInt16:UInt16]()
                    let offset=V(Double(region.dx),Double(region.dy))/2048
                    for v in region.indices {
                        if let known=mapping[v] {ix.append(known);continue}
                        let index=UInt16(uv.count)
                        original.append(Int(v));uv.append(old.uv[Int(v)]+offset)
                        ix.append(index);mapping[v]=index
                    }
                }
                meshes[i].uv=uv; meshes[i].indices=ix
                meshes[i].frames=old.frames.map { frame in original.map { frame[$0] } }
            }
            print("Texture \(page) · 2048² · \(chunks.count) UV islands · \(used) texels (\(used*100/4194304)%)")
            return output
        }
    }
}
