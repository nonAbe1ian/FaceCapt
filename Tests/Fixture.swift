import Foundation
import ImageIO
import CoreGraphics
import CoreVideo

/// Public test fixture only. The app target never links this file.
struct Fixture {
    let frame: CVPixelBuffer
    let truth: [SIMD3<Double>]
    let scores: [Double]
    let size: Double

    init(folder: URL = URL(fileURLWithPath:"Build/Fixtures"), scale: Double = 1) throws {
        let source = CGImageSourceCreateWithURL(folder.appendingPathComponent("portrait.jpg") as CFURL,nil)!
        let photo = CGImageSourceCreateImageAtIndex(source,0,nil)!
        func values(_ name: String, _ label: String) throws -> [Double] {
            let file = folder.appendingPathComponent("portrait_expected_"+name+".pbtxt")
            return try String(contentsOf:file,encoding:.utf8).split(separator:"\n").compactMap {
                let fields = $0.split(separator:" ")
                guard fields.count == 2, fields[0] == label+":" else { return nil }
                return Double(fields[1])
            }
        }
        let x = try values("face_landmarks","x"), y = try values("face_landmarks","y")
        scores = try values("blendshapes","score")
        precondition(x.count==478 && y.count==478 && scores.count==52)
        let w = Int(Double(photo.width)*scale), h = Int(Double(photo.height)*scale)
        size = Double(max(w,h))
        truth = zip(x,y).map { SIMD3<Double>($0.0*Double(w),$0.1*Double(h),0) }
        var pixels: CVPixelBuffer?
        let attrs = [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        precondition(CVPixelBufferCreate(nil,w,h,kCVPixelFormatType_32BGRA,attrs,&pixels)==kCVReturnSuccess)
        let pb = pixels!
        CVPixelBufferLockBaseAddress(pb,[])
        let cg = CGContext(data:CVPixelBufferGetBaseAddress(pb),width:w,height:h,bitsPerComponent:8,
                           bytesPerRow:CVPixelBufferGetBytesPerRow(pb),space:CGColorSpace(name:CGColorSpace.sRGB)!,
                           bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue|CGImageAlphaInfo.noneSkipFirst.rawValue)!
        cg.interpolationQuality = .high
        cg.draw(photo,in:CGRect(x:0,y:0,width:w,height:h))
        CVPixelBufferUnlockBaseAddress(pb,[])
        frame = pb
    }
}
