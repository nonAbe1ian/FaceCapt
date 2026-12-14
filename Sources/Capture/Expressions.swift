import CoreML
import Foundation

/// The Face Landmarker V2 input layout is specified by MediaPipe.
/// See ThirdParty/MediaPipe for source attribution and Apache-2.0 terms.
/// We keep only a reusable 292-float buffer and the normalized coefficients.
final class Expressions {
    private static let subset = [
          0,   1,   4,   5,   6,   7,   8,  10,  13,  14,  17,  21,  33,  37,  39,
         40,  46,  52,  53,  54,  55,  58,  61,  63,  65,  66,  67,  70,  78,  80,
         81,  82,  84,  87,  88,  91,  93,  95, 103, 105, 107, 109, 127, 132, 133,
        136, 144, 145, 146, 148, 149, 150, 152, 153, 154, 155, 157, 158, 159, 160,
        161, 162, 163, 168, 172, 173, 176, 178, 181, 185, 191, 195, 197, 234, 246,
        249, 251, 263, 267, 269, 270, 276, 282, 283, 284, 285, 288, 291, 293, 295,
        296, 297, 300, 308, 310, 311, 312, 314, 317, 318, 321, 323, 324, 332, 334,
        336, 338, 356, 361, 362, 365, 373, 374, 375, 377, 378, 379, 380, 381, 382,
        384, 385, 386, 387, 388, 389, 390, 397, 398, 400, 402, 405, 409, 415, 454,
        466, 468, 469, 470, 471, 472, 473, 474, 475, 476, 477
    ]
    private let net: MLModel
    private let tensor: MLMultiArray
    private let input: MLDictionaryFeatureProvider

    init(directory: URL, units: MLComputeUnits) throws {
        let config = MLModelConfiguration()
        config.computeUnits = units
        net = try MLModel(contentsOf: directory.appendingPathComponent("Expression.mlmodelc"), configuration: config)
        let t = try MLMultiArray(shape:[1,146,2], dataType:.float32)
        tensor = t
        input = try MLDictionaryFeatureProvider(dictionary: ["points":MLFeatureValue(multiArray:t)])
    }

    func predict(_ points: [FacePoint]) throws -> [Float] {
        let n = Double(Self.subset.count)
        var center = FacePoint.zero
        for i in Self.subset { center += points[i] }
        center /= n
        var total = 0.0
        let buf = tensor.dataPointer.assumingMemoryBound(to:Float.self)
        for (k,i) in Self.subset.enumerated() {
            let d = points[i]-center
            buf[2*k] = Float(d.x)
            buf[2*k+1] = Float(d.y)
            total += sqrt(d.x*d.x + d.y*d.y)
        }
        let factor = Float(0.5*n / max(1e-6,total))
        for k in 0..<292 { buf[k] *= factor }
        let value = try net.prediction(from:input)
        guard let output = value.featureValue(for:"scores")?.multiArrayValue,
              output.dataType == .float32, output.count == 52, output.strides.last?.intValue == 1
        else { throw TrackingError.missingModel }
        return Array(UnsafeBufferPointer(start:output.dataPointer.assumingMemoryBound(to:Float.self),count:52))
    }
}
