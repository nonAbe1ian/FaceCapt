import Foundation
import CoreVideo
import CoreGraphics
import ImageIO
import Vision

/// Local software test input only, never linked to the app. Each panel
/// goes through Vision and Tracker independently, with no face retouching.
/// The referenced test sheets stay outside the source and distribution.
enum ExpressionSheets {
    static func faces(_ image:CGImage) throws -> [(Int,FaceFrame)] {
        let detector=VNDetectFaceRectanglesRequest()
        try VNImageRequestHandler(cgImage:image,options:[:]).perform([detector])
        let w=CGFloat(image.width),h=CGFloat(image.height)
        let rects=(detector.results ?? []).map { r in
            let b=r.boundingBox
            return CGRect(x:w*b.minX,y:h*(1-b.maxY),width:w*b.width,height:h*b.height)
        }
        let byPanel=rects.sorted { a,b in
            if abs(a.midY-b.midY)<0.50*max(a.height,b.height) {return a.minX<b.minX}
            return a.midY<b.midY
        }
        var faces=[(Int,FaceFrame)]()
        for (index,rect) in byPanel.enumerated() {
            let side=max(rect.width,rect.height)*1.5
            let region=CGRect(x:rect.midX-0.5*side,y:rect.midY-0.56*side,width:side,height:side)
            let bounds=region.integral.intersection(CGRect(x:0,y:0,width:w,height:h))
            guard let tile=image.cropping(to:bounds) else {continue}
            let width=tile.width,height=tile.height
            var buf:CVPixelBuffer?
            let attrs=[kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
            guard CVPixelBufferCreate(nil,width,height,kCVPixelFormatType_32BGRA,attrs,&buf)==kCVReturnSuccess,
                  let frame=buf else {throw TrackingError.format}
            CVPixelBufferLockBaseAddress(frame,[])
            let cg=CGContext(data:CVPixelBufferGetBaseAddress(frame),width:width,height:height,bitsPerComponent:8,
                bytesPerRow:CVPixelBufferGetBytesPerRow(frame),space:CGColorSpace(name:CGColorSpace.sRGB)!,
                bitmapInfo:CGImageAlphaInfo.noneSkipFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue)!
            cg.draw(tile,in:CGRect(x:0,y:0,width:width,height:height))
            CVPixelBufferUnlockBaseAddress(frame,[])
            let tracker=try Tracker(directory:URL(fileURLWithPath:"Build"),full:true)
            var last:FaceFrame?
            for i in 0..<6 {last=try tracker.analyze(frame,now:0.05*Double(i))}
            if let last {faces.append((index,last))}
        }
        return faces
    }
    static func run(_ root:URL) throws -> [[String:Any]] {
        var result=[[String:Any]]()
        for file in ["Universal_emotions7.JPG","Human_Expressions.jpg"] {
            let url=root.appendingPathComponent(file)
            guard FileManager.default.fileExists(atPath:url.path),
                  let src=CGImageSourceCreateWithURL(url as CFURL,nil),
                  let sheet=CGImageSourceCreateImageAtIndex(src,0,nil) else {continue}
            let readings=try faces(sheet)
            let count=file=="Universal_emotions7.JPG" ? 7:9
            print(file,readings.count,"panels")
            precondition(readings.count==count)
            var measures=[Measurements]() 
            for (i,f) in readings {
                guard let m=Measurements(f) else {continue}
                precondition(i==measures.count)
                measures.append(m)
            }
            func span(_ f:(Measurements)->Double)->Double {
                let v=measures.map(f)
                return v.max()!-v.min()!
            }
            let arc=span { $0.values[.form] }, tilt=span { $0.values[.smirk] }
            precondition(arc>0.018 && tilt>0.025 && span({$0.smile})>0.65)
            result.append(["sample":file,"source":"https://commons.wikimedia.org/wiki/File:"+file,
                           "author":count==7 ? "Icerko (Lýdia)":"Kuiperbharat",
                           "test":"Panel detection and signal range only, no neutral reference. No emotion labels classified.",
                           "detected":measures.count,"cornerArcSpan":arc,"cornerAsymmetrySpan":tilt,
                           "smileScoreSpan":span{$0.smile},"innerBrowScoreSpan":span{$0.inner},
                           "frownScoreSpan":span{$0.frown}])
        }
        return result
    }
}
