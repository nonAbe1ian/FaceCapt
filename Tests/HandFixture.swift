import Foundation
import CoreVideo
import ImageIO
import CoreGraphics
import QuartzCore
#if canImport(FaceCaptKit)
import FaceCaptKit
#endif

func fixture(_ path:String) throws -> CVPixelBuffer {
    guard let source=CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil),
          let pic=CGImageSourceCreateImageAtIndex(source,0,nil) else {throw CocoaError(.fileReadCorruptFile)}
    var pb:CVPixelBuffer?
    let scale=min(1,800.0/Double(pic.width))
    let w=Int(Double(pic.width)*scale),h=Int(Double(pic.height)*scale)
    let attrs=[kCVPixelBufferIOSurfacePropertiesKey:[:]] as CFDictionary
    precondition(CVPixelBufferCreate(nil,w,h,kCVPixelFormatType_32BGRA,attrs,&pb)==kCVReturnSuccess)
    let image=pb!
    CVPixelBufferLockBaseAddress(image,[])
    defer { CVPixelBufferUnlockBaseAddress(image,[]) }
    let c=CGContext(data:CVPixelBufferGetBaseAddress(image),width:w,height:h,bitsPerComponent:8,
                    bytesPerRow:CVPixelBufferGetBytesPerRow(image),space:CGColorSpace(name:CGColorSpace.sRGB)!,
                    bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue|CGImageAlphaInfo.premultipliedFirst.rawValue)!
    let box=CGRect(x:0,y:0,width:w,height:h)
    c.setFillColor(gray:0.77,alpha:1);c.fill(box)
    c.interpolationQuality = .high
    c.draw(pic,in:box)
    return image
}

@main struct HandFixture {
    static func main() throws {
        let tracker=HandTracker()
        let args=Array(CommandLine.arguments.dropFirst())
        var all=[[String:Any]]()
        var elapsed=0.0,n=0
        for path in args {
            let img=try fixture(path)
            let start=CACurrentMediaTime()
            let samples=try tracker.analyze(img)
            print(URL(fileURLWithPath:path).lastPathComponent,samples.count,"ms",1000*(CACurrentMediaTime()-start))
            for (j,h) in samples.enumerated() {
                let array=h.points.indices.map {i in [h.points[i].x,h.points[i].y,h.confidence[i]]}
                all.append(["fixture":URL(fileURLWithPath:path).lastPathComponent,"index":j,
                            "width":h.width,"height":h.height,"points":array])
            }
            for _ in 0..<7 {
                let start=CACurrentMediaTime()
                _=try tracker.analyze(img)
                elapsed+=CACurrentMediaTime()-start;n+=1
            }
        }
        print("Vision warmed average",1000*elapsed/Double(n),"ms",n)
        try JSONSerialization.data(withJSONObject:all,options:.prettyPrinted).write(to:URL(fileURLWithPath:"Build/HandInputs.json"))
    }
}
