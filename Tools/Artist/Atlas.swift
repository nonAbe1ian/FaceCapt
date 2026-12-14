import CoreGraphics
import ImageIO
import Foundation

// Every neutral UV is sampled from the original. Two matching cels supply
// only the small mouth and closed-lid regions that it doesn't contain.
let srgb = CGColorSpace(name:CGColorSpace.sRGB)!
func rgba(_ rgb: Int, _ a: Double = 1) -> CGColor {
    CGColor(colorSpace:srgb,components:[Double((rgb>>16)&255)/255,Double((rgb>>8)&255)/255,Double(rgb&255)/255,a])!
}
func bitmap(_ w:Int, _ h:Int) -> CGContext {
    let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:srgb,
                    bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
    c.clear(CGRect(x:0,y:0,width:w,height:h))
    return c
}
func savePNG(_ image: CGImage, to url: URL) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString,1,nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(dest,image,nil)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
}

typealias Ink = SIMD4<Double>
private typealias RGBA8 = SIMD4<UInt8>
func blend(_ a: Ink, _ b: Ink, _ t: Double) -> Ink { a+(b-a)*clamp(t) }

/// Maps a source rectangle to its slot in the cut-part sheet. Art coordinates use
/// pixel edges, including in the curve tables below. No element is rescaled.
struct Patch {
    let x,y,w,h: Int
    let ax,ay: Int
    init(_ x:Int,_ y:Int,_ w:Int,_ h:Int, _ ax:Int,_ ay:Int) {
        self.x=x; self.y=y; self.w=w; self.h=h; self.ax=ax; self.ay=ay
    }
    var page:Int { ay >= 3400 ? 1:0 }
    var tile: Tile { Tile(patch:self) }
    func point(_ u:Double,_ v:Double) -> V { V(Double(x)+u*Double(w),Double(y)+v*Double(h)) }
}

/// A texture compiler. The source remains read-only; a part stores the actual
/// premultiplied source texels, with interpolated padding only behind the moving part.
final class Art {
    let master: CGContext
    let happy, sleeping: CGContext
    // The model compiler stages the non-overlapping original cuts here.
    // Only the two compact texture pages reach the runtime.
    static let workspaceSize=5120
    let sheet = bitmap(Art.workspaceSize,Art.workspaceSize)
    private let working=bitmap(1216,1293)
    private let source, atlas, work: UnsafeMutablePointer<RGBA8>
    // The underpainting is a workspace, not a fallback portrait in the atlas.
    static let base = Patch(0,0,1216,1293,-1,-1)
    static let mouth = Patch(570,582,100,74,500,8)
    static let open = Patch(570,582,100,74,616,8)
    static let round = Patch(582,582,76,74,732,8)
    static let nose = Patch(590,536,58,57,824,8)
    static let leftBrow = Patch(427,388,149,66,500,96)
    static let rightBrow = Patch(635,385,146,68,665,96)
    static let rear = Patch(0,460,1216,833,8,468)
    static let crown = Patch(220,0,880,722,8,1312)
    static let torso = Patch(128,569,960,724,896,1312)
    static let face = Patch(400,340,440,364,1240,936)
    static let ribbon = Patch(688,0,402,626,1638,8)
    static let antenna = Patch(369,0,245,184,1640,651)
    static let ringR = Patch(397,512,143,444,1692,848)
    static let ringL = Patch(676,512,190,444,1844,848)
    static let fringe = Patch(366,140,462,440,8,8)
    static let wispR = Patch(296,330,250,268,504,180)
    static let wispL = Patch(690,323,244,280,770,170)
    static let pendant = Patch(581,809,88,91,995,8)
    static let crystal = Patch(584,1082,80,125,1098,8)
    static let shadow = Patch(538,608,174,120,1040,170)
    static let flushR = Patch(477,523,112,68,1040,310)
    static let flushL = Patch(654,514,112,68,1040,390)
    private static func load(_ filename:String) -> CGContext {
        let url = URL(fileURLWithPath:"Artwork/\(filename).png")
        let src = CGImageSourceCreateWithURL(url as CFURL,nil)!
        let image = CGImageSourceCreateImageAtIndex(src,0,nil)!
        precondition(image.width==1216 && (1293...1294).contains(image.height))
        let ctx=bitmap(image.width,image.height)
        ctx.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
        return ctx
    }
    init() {
        let ctx=Art.load("Denia")
        master=ctx
        sleeping=Art.load("BlinkRound")
        happy=Art.load("BlinkSmile")
        source=ctx.data!.assumingMemoryBound(to:RGBA8.self)
        atlas=sheet.data!.assumingMemoryBound(to:RGBA8.self)
        work=working.data!.assumingMemoryBound(to:RGBA8.self)
        work.update(from:source,count:1216*1293)
    }
    func original(_ x:Int, _ y:Int) -> Ink {
        Ink(source[y*1216+x])
    }
    func variation(_ x:Int,_ y:Int,_ smile:Bool) -> Ink {
        let img = smile ? happy:sleeping
        return Ink(img.data!.assumingMemoryBound(to:RGBA8.self)[y*1216+x])
    }
    func base(_ x:Int, _ y:Int) -> Ink {
        Ink(work[y*1216+x])
    }
    private func packed(_ c: Ink) -> RGBA8 {
        let q = c.rounded(.toNearestOrAwayFromZero)
        return RGBA8(UInt8(clamping:Int(q.x)),UInt8(clamping:Int(q.y)),
                     UInt8(clamping:Int(q.z)),UInt8(clamping:Int(q.w)))
    }
    func write(_ x:Int, _ y:Int, _ c:Ink) {
        atlas[Art.workspaceSize*y+x] = packed(c)
    }
    func place(_ cut: Patch, _ x: Int, _ y:Int, _ c:Ink) {
        if cut.ax<0 { work[1216*y+x]=packed(c);return }
        write(cut.ax+x-cut.x,cut.ay+y-cut.y,c)
    }
    func sample(_ cut:Patch, _ x:Int, _ y:Int) -> Ink {
        if cut.ax<0 {return base(x,y)}
        return Ink(atlas[Art.workspaceSize*(cut.ay+y-cut.y)+cut.ax+x-cut.x])
    }
    func extract(_ cut:Patch, _ i:Int,_ j:Int, _ amount:Double,_ fill:Ink) {
        if amount<=0 { return }
        let old=base(i,j)
        // The PNG uses alpha 251–254 even in the solid middle of the skin.
        // Only actual silhouette pixels may open a hole in the backing.
        if old.w<236 || fill.w<236 {
            if amount>=0.5 {
                place(cut,i,j,old)
                place(Art.base,i,j,old.w<236 ? .zero:fill)
            }
        } else {
            separate(cut,i,j,clamp(amount),blend(old,fill,amount))
        }
    }
    func pixels(_ patch: Patch, _ run: (Int,Int,Double,Double)->Void) {
        for y in patch.y..<(patch.y+patch.h) {
            for x in patch.x..<(patch.x+patch.w) { run(x,y,Double(x)+0.5,Double(y)+0.5) }
        }
    }
    /// Recover an antialiased overprint A and the fill below B so A over B
    /// equals the exact input color. Increase coverage only if required for gamut.
    func separate(_ patch:Patch,_ x:Int,_ y:Int,_ alpha:Double,_ under:Ink) {
        if alpha<=0 { return }
        let old = base(x,y)
        var a = alpha
        for i in 0..<3 {
            let d = old[i]-under[i]
            if d<0 { a=max(a,-d/max(1,under[i])) }
            if d>0 { a=max(a,d/max(1,255-under[i])) }
        }
        place(patch,x,y,old-under*(1-clamp(a)))
        place(Art.base,x,y,under)
    }
}

func guide(_ nodes:[V],_ x:Double) -> Double {
    if x<=nodes[0].x { return nodes[0].y }
    for i in 1..<nodes.count where x<=nodes[i].x {
        let a=nodes[i-1], b=nodes[i]
        return mix(a.y,b.y,(x-a.x)/(b.x-a.x))
    }
    return nodes.last!.y
}
