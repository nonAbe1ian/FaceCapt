import Foundation

typealias V = SIMD2<Double>
let canvasWidth = 1600.0
let canvasHeight = 1792.0
let center = V(620,599)    // art coordinates, y down
let pivot = V(620,658)
let pixelsPerUnit = 1240.0
let marginX=180,marginY=96

func falloff(_ x: Double, _ radius: Double) -> Double { exp(-x*x/(radius*radius)) }
func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a+(b-a)*t }

struct Tile {
    let patch:Patch
    func uv(_ u: Double, _ v: Double, flip: Bool=false) -> V {
        V((Double(patch.ax)+Double(patch.w)*(flip ? 1-u:u))/2048,
          (Double(patch.ay)+Double(patch.h)*v)/2048)
    }
}

/// A shape is sampled at each corner of its parameter lattice. Cubism varies the first axis fastest.
struct Lattice {
    let axes: [Axis]
    let keys: [Pose]

    init(_ axes: [Axis]) {
        precondition(Set(axes).count == axes.count)
        self.axes = axes
        var poses = [Pose()]
        for axis in axes {
            let prev = poses
            poses = axis.keys.flatMap { value in
                prev.map { old in
                    var p = old; p[axis] = value; return p
                }
            }
        }
        keys = poses
    }
}

enum Group: String, CaseIterable {
    case back = "PartBack", head = "PartHead", eyes = "PartEyes", brows = "PartBrows"
    case lips = "PartLips", bangs = "PartBangs", curls = "PartCurls"
    case dress = "PartWaist", arms = "PartArms", fingers = "PartHands"
    case body = "PartShoulders", neck = "PartNeck", bow = "PartRibbon", gems = "PartJewels"
}

struct Grid {
    let cols, rows: Int
    var coords: [V] {
        (0...rows).flatMap { y in
            (0...cols).map { x in V(Double(x)/Double(cols),Double(y)/Double(rows)) }
        }
    }
    var triangles: [UInt16] {
        var indices = [UInt16]()
        for j in 0..<rows {
            for i in 0..<cols {
                let a = UInt16(j*(cols+1) + i), b = a+1, c = a+UInt16(cols+1), d = c+1
                indices += (i+j)%2 == 0 ? [a,b,d,a,d,c] : [a,b,c,b,d,c]
            }
        }
        return indices
    }
}

struct Warp {
    let id: String
    let parent:Int
    let grid: Grid
    let keys: Lattice
    let bounds: CGRect
    let frames: [[V]]
    func local(_ p: V) -> V {
        (p-V(bounds.minX,bounds.minY)) / V(bounds.width,bounds.height)
    }
}

struct Mesh {
    var id: String
    let patch: Patch
    var group: Group
    var parent: Int
    var mask: Int?
    var uv: [V]
    var indices: [UInt16]
    var keys: Lattice
    var frames: [[V]]
    var opacity: [Double]
}

final class Puppet {
    let tilt = Lattice([.roll])
    var warps = [Warp]()
    var meshes = [Mesh]()

    /// Return the index in the shared deformer array. 0 is the neck pivot.
    func warp(_ name: String, _ bounds: CGRect, _ cols: Int, _ rows: Int,
              _ axes: [Axis], world:Bool=false, mapping: (Double,Double,Pose) -> V) -> Int {
        let grid = Grid(cols: cols,rows: rows)
        let uv = grid.coords
        let keys = Lattice(axes)
        let frames = keys.keys.map { pose in
            uv.map { point in
                let x = bounds.minX+point.x*bounds.width
                let y = bounds.minY+point.y*bounds.height
                return (mapping(x,y,pose) - (world ? center:pivot)) / pixelsPerUnit
            }
        }
        warps.append(Warp(id:name,parent:world ? -1:0,grid:grid,keys:keys,bounds:bounds,frames:frames))
        return warps.count
    }

    @discardableResult
    func layer(_ name: String, _ group: Group, parent: Int, tile: Tile,
               grid: (Int,Int) = (1,1), flip: Bool = false, mask: Int? = nil,
               axes: [Axis] = [], opacity: (Pose)->Double = { _ in 1 },
               map: (Double,Double,Pose) -> V) -> Int {
        let g = Grid(cols:grid.0, rows:grid.1)
        let verts = g.coords
        let keys = Lattice(axes)
        let uv = verts.map { tile.uv($0.x,$0.y,flip:flip) }
        let frames = keys.keys.map { pose in
            verts.map { p -> V in
                let xy = map(p.x,p.y,pose)
                if parent < 0 { return (xy-center)/pixelsPerUnit }
                if parent == 0 { return (xy-pivot)/pixelsPerUnit }
                return warps[parent-1].local(xy)
            }
        }
        precondition(!meshes.contains { $0.id == name }, name)
        meshes.append(Mesh(id: name,patch:tile.patch,group:group,parent:parent,mask:mask,
                           uv:uv,indices:g.triangles,keys:keys,frames:frames,
                           opacity:keys.keys.map(opacity)))
        return meshes.count-1
    }
}
