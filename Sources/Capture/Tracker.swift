#if canImport(FaceCaptNative)
@_implementationOnly import FaceCaptNative
#endif
import Foundation
import Vision
import CoreML
import CoreVideo

/// Top-left pixel coordinates in the sensor's unmirrored image.
/// Vision is used only to acquire a face. Subsequent crops follow the mesh.
struct FaceRegion {
    let x,y,side,angle: Double

    func next(_ points: [FacePoint]) -> FaceRegion {
        let chord = points[263]-points[33]
        let a = atan2(chord.y,chord.x)
        let c = cos(a), s = sin(a)
        var minU = Double.infinity, minV = minU
        var maxU = -minU, maxV = -minV
        for p in points {
            let u = p.x*c+p.y*s, v = p.y*c-p.x*s
            minU = min(minU,u); minV = min(minV,v)
            maxU = max(maxU,u); maxV = max(maxV,v)
        }
        let u = (minU+maxU)*0.5, v = (minV+maxV)*0.5
        let size = 1.50*max(maxU-minU,maxV-minV)
        // Light damping stabilizes the crop, not individual features.
        let cx = c*u-s*v, cy = s*u+c*v
        let fast = hypot(cx-x,cy-y)>side*0.076
        let k = fast ? 0.94:0.64
        return FaceRegion(x:x+(cx-x)*k, y:y+(cy-y)*k,
                          side:side+(size-side)*(fast ? 0.72:0.44),
                          angle:angle+(a-angle)*0.68)
    }
}

public final class Tracker {
    private let net: MLModel
    private let crop: CVPixelBuffer
    private let input: MLDictionaryFeatureProvider
    private let expressions: Expressions?
    private let detector = VNDetectFaceRectanglesRequest()
    private var lastAcquisition = -Double.infinity
    private(set) var region: FaceRegion?
    private(set) var acquisitions = 0
    private var lost = 0

    public init(directory: URL, full: Bool, meshUnits: MLComputeUnits = .cpuAndNeuralEngine,
         expressionUnits: MLComputeUnits = .cpuOnly) throws {
        let config = MLModelConfiguration()
        config.computeUnits = meshUnits
        net = try MLModel(contentsOf:directory.appendingPathComponent("FaceMesh.mlmodelc"), configuration:config)
        expressions = full ? try Expressions(directory:directory, units:expressionUnits) : nil
        var pixel: CVPixelBuffer?
        let attrs = [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        guard CVPixelBufferCreate(nil,256,256,kCVPixelFormatType_32BGRA,attrs,&pixel) == kCVReturnSuccess,
              let pixel else { throw TrackingError.format }
        crop = pixel
        input = try MLDictionaryFeatureProvider(dictionary:["face":MLFeatureValue(pixelBuffer:pixel)])
    }

    deinit { clearCrop() }
    private func clearCrop() {
        if CVPixelBufferLockBaseAddress(crop,[]) == kCVReturnSuccess {
            if let ptr = CVPixelBufferGetBaseAddress(crop) {
                memset(ptr,0,CVPixelBufferGetBytesPerRow(crop)*CVPixelBufferGetHeight(crop))
            }
            CVPixelBufferUnlockBaseAddress(crop,[])
        }
    }

    private func locate(_ frame: CVPixelBuffer) throws -> FaceRegion? {
        acquisitions += 1
        let w = Double(CVPixelBufferGetWidth(frame)), h = Double(CVPixelBufferGetHeight(frame))
        try VNImageRequestHandler(cvPixelBuffer:frame,orientation:.up,options:[:]).perform([detector])
        func rank(_ box:CGRect) -> Double {
            box.width*box.height/(1+2*hypot(box.midX-0.5,box.midY-0.5))
        }
        guard let target = detector.results?.max(by: { rank($0.boundingBox) < rank($1.boundingBox) }) else { return nil }
        let b = target.boundingBox
        let side = 1.76*max(b.width*w,b.height*h)
        guard side >= 60 else { return nil }
        return FaceRegion(x:b.midX*w, y:(1-b.midY-b.height*0.050)*h, side:side,
                          angle:-(target.roll?.doubleValue ?? 0))
    }

    /// Work on one serial capture queue, with at most one prediction in flight.
    public func analyze(_ frame: CVPixelBuffer, now: TimeInterval) throws -> FaceFrame? {
        if region == nil {
            guard now-lastAcquisition >= 0.24 else { return nil }
            lastAcquisition = now
            region = try locate(frame)
        }
        guard let r = region else { return nil }
        guard FCExtractRegion(frame,crop,r.x,r.y,r.side,r.angle) else { throw TrackingError.format }
        let result = try net.prediction(from:input)
        guard let presence = result.featureValue(for:"presence")?.multiArrayValue,
              let output = result.featureValue(for:"landmarks")?.multiArrayValue,
              output.count == 478*3, output.dataType == .float32, output.strides.last?.intValue == 1
        else { throw TrackingError.missingModel }
        let score = presence[0].doubleValue
        func miss() -> FaceFrame? {
            lost += 1
            if lost >= 2 || score < 0.23 || !score.isFinite { region = nil; clearCrop() }
            return nil
        }
        guard score >= 0.62 else { return miss() }
        let scale = r.side/256.0, a = scale*cos(r.angle), b = scale*sin(r.angle)
        let raw = output.dataPointer.assumingMemoryBound(to:Float.self)
        var points = [FacePoint]()
        points.reserveCapacity(478)
        for i in 0..<478 {
            let dx = Double(raw[3*i])-128, dy = Double(raw[3*i+1])-128
            let z = Double(raw[3*i+2])*scale
            guard dx.isFinite && dy.isFinite && z.isFinite else { return miss() }
            points.append(FacePoint(r.x+a*dx-b*dy,r.y+a*dy+b*dx,z))
        }
        let next = r.next(points)
        let maxSide = Double(max(CVPixelBufferGetWidth(frame),CVPixelBufferGetHeight(frame)))
        guard next.side > 50, next.side < 2.2*maxSide, abs(next.angle) < .pi*0.49,
              next.x >= 0, next.y >= 0, next.x <= Double(CVPixelBufferGetWidth(frame)),
              next.y <= Double(CVPixelBufferGetHeight(frame))
        else { return miss() }
        region = next
        lost = 0
        return FaceFrame(points:points,scores:try expressions?.predict(points) ?? [],confidence:score)
    }
}
