import FaceCaptKit

/// Call start from an explicit button action in an app with NSCameraUsageDescription.
/// Retain the client while capturing. Each Camera instance represents one session.
final class CameraClient {
    private var active: Camera?

    func start(lens:Lens, onFrame:@escaping (CaptureUpdate)->Void, onFailure:@escaping (Error)->Void) {
        stop()
        let session=Camera(lens:lens,rate:.balanced,mirror:true,hands:true) { [weak self] event in
            switch event {
            case .frame(let frame): onFrame(frame)
            case .failure(let error): self?.stop(); onFailure(error)
            default: break
            }
        }
        active=session
        session.start()
    }

    // A nil binding restores automatic pose classification on both sides.
    func follow(_ binding:HandBinding?=nil) { active?.setHandsEnabled(true,binding:binding) }
    func faceOnly() {active?.setHandsEnabled(false)}
    func calibrate() { active?.calibrate() }
    func stop() { active?.stop(); active=nil }
    deinit { active?.stop() }
}
