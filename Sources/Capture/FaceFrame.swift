import Foundation

typealias FacePoint = SIMD3<Double>

/// The data boundary between inference and the rest of the app. Source frames
/// and the Core ML crop never enter this type. Coordinates are in image pixels.
public struct FaceFrame: Sendable {
    public let points: [SIMD3<Double>]
    public let scores: [Float]
    public let confidence: Double

    /// Accept a 478-point MediaPipe layout in top-left pixel coordinates.
    /// Optional scores follow the Face Landmarker 52-expression order.
    public init(points:[SIMD3<Double>], scores:[Float] = [], confidence:Double = 1) {
        self.points=points
        self.scores=scores
        self.confidence=confidence
    }
}

public enum TrackingError: LocalizedError {
    case format, missingModel, empty, unavailable, disconnected, interrupted, access
    public var errorDescription: String? {
        switch self {
        case .format: return "摄像头不支持当前视频格式，请换一台设备。"
        case .missingModel: return "面捕模型未能载入，请检查应用资源。"
        case .empty: return "未收到视频帧，请检查镜头连接。"
        case .unavailable: return "无法启动相机，请检查设备是否被占用。"
        case .disconnected: return "摄像头已断开，请重新选择设备。"
        case .interrupted: return "摄像头被中断，可以重新启动面捕。"
        case .access: return "请在系统设置的「隐私与安全性 → 摄像头」允许访问。"
        }
    }
}
