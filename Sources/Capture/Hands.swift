import Foundation
import Vision
import CoreVideo
import ImageIO

/// A camera-free interface in wrist, thumb, index, middle, ring, little
/// order. Points use a common pixel unit, origin at the top left. Confidence
/// values describe individual joints. No video frames escape in this type.
public struct HandFrame:Sendable {
    public let points:[SIMD2<Double>]
    public let confidence:[Double]
    public let width:Double
    public let height:Double

    public init(points:[SIMD2<Double>],confidence:[Double]=[],width:Double,height:Double) {
        self.points=points
        self.confidence=confidence.isEmpty ? Array(repeating:1,count:points.count):confidence
        self.width=width
        self.height=height
    }

    var valid:Bool {
        width.isFinite && height.isFinite && width>0 && height>0 &&
        points.count==21 && confidence.count==21 &&
        points.allSatisfy {$0.x.isFinite && $0.y.isFinite && abs($0.x)<=width*2 && abs($0.y)<=height*2} &&
        confidence.allSatisfy {$0.isFinite}
    }

    public func reflected() -> Self {
        Self(points:points.map{[width-$0.x,$0.y]},confidence:confidence,width:width,height:height)
    }
}

/// Diagnostics for the skeleton view only. No camera texture, sample buffer
/// or tracking history is passed to the UI. The rig uses only GestureReading.
public struct HandDiagnostics:Sendable {
    public enum State:Sendable {case off, loading, looking, detected, failure}
    public let state:State
    public let traces:[HandFrame]
    public let errorCode:Int?
    public let latencyMS:Double
    public let sequence:UInt64
    public init(state:State = .off,traces:[HandFrame]=[],errorCode:Int?=nil,
                latencyMS:Double=0,sequence:UInt64=0) {
        self.state=state;self.traces=traces;self.errorCode=errorCode
        self.latencyMS=latencyMS;self.sequence=sequence
    }
}

/// Keep one instance per serial worker. Apple's bundled model is initialized
/// lazily so a face-only session never dispatches a hand request.
public final class HandTracker {
    private let request=VNDetectHumanHandPoseRequest()
    private let handler=VNSequenceRequestHandler()
    private static let joints:[VNHumanHandPoseObservation.JointName]=[
        .wrist,.thumbCMC,.thumbMP,.thumbIP,.thumbTip,
        .indexMCP,.indexPIP,.indexDIP,.indexTip,.middleMCP,.middlePIP,.middleDIP,.middleTip,
        .ringMCP,.ringPIP,.ringDIP,.ringTip,.littleMCP,.littlePIP,.littleDIP,.littleTip
    ]
    public init() {request.maximumHandCount=2}
    public func analyze(_ frame:CVPixelBuffer) throws -> [HandFrame] {
        try handler.perform([request],on:frame,orientation:.up)
        let w=Double(CVPixelBufferGetWidth(frame)),h=Double(CVPixelBufferGetHeight(frame))
        return try (request.results ?? []).prefix(2).compactMap { candidate in
            let joints=try candidate.recognizedPoints(.all)
            var values=[SIMD2<Double>](),scores=[Double]()
            for key in Self.joints {
                if let p=joints[key] {
                    values.append([Double(p.location.x)*w,(1-Double(p.location.y))*h])
                    scores.append(Double(p.confidence))
                } else {
                    values.append(.zero);scores.append(0)
                }
            }
            let result=HandFrame(points:values,confidence:scores,width:w,height:h)
            return result.valid ? result:nil
        }
    }
}
