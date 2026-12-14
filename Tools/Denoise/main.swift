// Texture-preparation masks in the same source coordinates as Tools/Artist.
// The only network pass is the upstream gpt-anime-denoise command in denoise.sh.
// Keep the source alpha, contour fringes, iris facets, cheek hatching and embroidery.
import CoreGraphics
import ImageIO
import Foundation

let space=CGColorSpace(name:CGColorSpace.sRGB)!
typealias RGBA=SIMD4<UInt8>
func get(_ path:String)throws -> CGContext {
    guard let src=CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil),
          let image=CGImageSourceCreateImageAtIndex(src,0,nil),
          let c=CGContext(data:nil,width:image.width,height:image.height,bitsPerComponent:8,
                          bytesPerRow:4*image.width,space:space,
                          bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue)
    else {throw CocoaError(.fileReadCorruptFile)}
    c.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
    return c
}
func feather(_ a:Double,_ b:Double,_ t:Double)->Double {
    let x=min(1.0,max(0.0,(t-a)/(b-a)))
    return x*x*(3-2*x)
}
func strength(_ x:Double,_ y:Double)->Double {
    func protect(_ cx:Double,_ cy:Double,_ rx:Double,_ ry:Double,_ lock:Double)->Double {
        let a=(x-cx)/rx,b=(y-cy)/ry
        return feather(1.38,0.51,a*a+b*b)*lock
    }
    var amount=0.77
    if (y>750 && x>192 && x<1041) {
        let garment=feather(195,338,min(x,1236-x))*feather(860,984,y)
        amount-=0.27*garment
    }
    let eyes=max(protect(501,501,94,45,0.88),protect(715,496,96,45,0.88))
    let cheeks=max(protect(509,544,67,34,0.81),protect(707,536,67,34,0.81))
    let face=protect(617,535,166,165,0.44)
    let mouth=protect(620,618,62,46,0.63)
    let gem=max(protect(802,375,59,70,0.72),protect(623,850,45,48,0.66),protect(625,1154,47,74,0.65))
    let ribbon=max(protect(860,279,186,220,0.26),protect(622,1043,101,64,0.44))
    return amount*(1-max(eyes,cheeks,face,mouth,gem,ribbon))
}
let paths=CommandLine.arguments
precondition(paths.count>=4)
let names=paths.count>4 ? Array(paths.dropFirst(4)):["Denia","BlinkRound","BlinkSmile"]
try FileManager.default.createDirectory(atPath:paths[3],withIntermediateDirectories:true)
for name in names {
    let original=try get(paths[1]+"/"+name+".png")
    let clear=try get(paths[2]+"/"+name+"_esrgan60_l0.png")
    let w=original.width,h=original.height
    precondition(clear.width==w && clear.height==h)
    let a=original.data!.assumingMemoryBound(to:RGBA.self)
    let b=clear.data!.assumingMemoryBound(to:RGBA.self)
    var mixing:Double=0,covered=0,changed=0
    for y in 0..<h {
        for x in 0..<w {
            let i=y*w+x
            precondition(a[i].w==b[i].w,"The release must preserve opacity")
            if a[i].w<145 {continue}
            let aa=SIMD4<Double>(a[i])
            let delta=SIMD4<Double>(b[i])-aa
            let peak=max(abs(delta.x),abs(delta.y),abs(delta.z))
            let amount:Double
            switch name {
            case "Elbow": amount=0.48
            case "Signs": amount=0.18+0.3*feather(380,433,Double(y))
            case "Joined": amount=0.16+0.32*feather(440,545,Double(y))
            case "Half","Behind": amount=0.48+0.19*feather(295,436,abs(Double(x)-522))
            default: amount=strength(Double(x),Double(y))
            }
            let gain=amount*(1-0.68*feather(22,95,peak))*feather(145,218,aa.w)
            let output=RGBA((aa+gain*delta).rounded(.toNearestOrAwayFromZero))
            if output != a[i] {changed+=1}
            a[i]=output
            mixing+=gain;covered+=1
        }
    }
    let url=URL(fileURLWithPath:paths[3]+"/"+name+".png")
    let dest=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
    CGImageDestinationAddImage(dest,original.makeImage()!,nil)
    precondition(CGImageDestinationFinalize(dest))
    precondition(changed>min(500000,covered/5),"The mask unexpectedly rejected most of the drawing.")
    print(name, "changed",changed, "of",covered,"average network mix",mixing/Double(covered))
}
