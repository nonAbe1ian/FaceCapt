import Foundation
import AVFoundation
import QuartzCore

public enum Rate: Int, CaseIterable, Sendable {
    case economy = 15, balanced = 20, fluid = 30

    public var label: String {
        switch self {
        case .economy: return "省电"
        case .balanced: return "均衡"
        case .fluid: return "流畅"
        }
    }
}

public struct Lens: Equatable, Sendable {
    public let id, name: String
    public let builtIn: Bool

    public static func devices() -> [Lens] {
        // MacBook FaceTime cameras can report .unspecified for their position.
        let discovery=AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInWideAngleCamera,.external,.continuityCamera],
                                                       mediaType:.video,position:.unspecified)
        return discovery.devices.filter(\.isConnected).map {
            Lens(id:$0.uniqueID,name:$0.localizedName,builtIn:$0.deviceType == .builtInWideAngleCamera)
        }.sorted {
            if $0.builtIn != $1.builtIn { return $0.builtIn }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}

public struct CaptureUpdate: Sendable {
    public let pose: Pose
    public let skeleton: [SIMD2<Float>]
    public let calibrating: Bool
    public let fps: Int
    public let inferenceMS: Double
    public let hands:HandDiagnostics
}

public enum StreamEvent: Sendable {
    case permission, loading, running
    case frame(CaptureUpdate)
    case failure(TrackingError)
}

/// Decouples a camera's native frame rate from inference. A non-divisor like
/// 30 -> 20 must keep the fractional remainder instead of dropping to 15.
struct RateGate {
    let interval: Double
    private var due: Double?
    init(_ rate:Rate) { interval = 1/Double(rate.rawValue) }
    mutating func accept(_ t:Double) -> Bool {
        if let d=due, t<d-interval*0.10 && t>d-1 { return false }
        if let d=due, abs(t-d)<interval { due=d+interval }
        else { due=t+interval }
        return true
    }
}

final class VideoAnalysis: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let samples=DispatchQueue(label:"local.facecapt.samples",qos:.userInitiated,autoreleaseFrequency:.workItem)
    let tracker: Tracker
    private var solver=Solver()
    private let signs:HandLane
    private var gate:RateGate
    private var mirror:Bool
    private var count=0, fps=0
    private var fpsTime = 0.0
    private var smoothedMS = 0.0
    private var failures = 0
    var notify: ((StreamEvent)->Void)?

    init(resources:URL,rate:Rate,mirror:Bool,hands:Bool) throws {
        signs=HandLane(samples,rate:rate,mirror:mirror,enabled:hands)
        gate=RateGate(rate)
        self.mirror=mirror
        tracker=try Tracker(directory:resources,full:rate != .economy)
        super.init()
    }
    func calibrate() { samples.async { [weak self] in self?.solver.calibrate() } }
    func reflect(_ value:Bool) {
        samples.async { [weak self] in self?.mirror=value;self?.signs.configure(mirror:value) }
    }
    func gestures(_ value:Bool,binding:HandBinding?=nil) {
        samples.async { [weak self] in self?.signs.setInput(value,binding:binding) }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        ingest(buffer)
    }

    /// Shared with the offline input tests, which never open a capture device.
    func ingest(_ buffer:CMSampleBuffer) {
        dispatchPrecondition(condition:.onQueue(samples))
        let now=CACurrentMediaTime()
        let pts=CMSampleBufferGetPresentationTimeStamp(buffer).seconds
        guard gate.accept(pts.isFinite ? pts:now), let frame=CMSampleBufferGetImageBuffer(buffer) else { return }
        do {
            signs.submit(frame,now:now)
            let face=try tracker.analyze(frame,now:now)
            var pose=solver.advance(face,now:now,mirror:mirror)
            signs.apply(&pose,now:now)
            // Only 2D points are needed for the view. Dispose of depth,
            // confidence and all expression coefficients on this queue.
            let sign:Float=mirror ? -1:1
            let points=face?.points.map { SIMD2<Float>(Float($0.x)*sign,Float($0.y)) } ?? []
            let ms=(CACurrentMediaTime()-now)*1000
            if fpsTime==0 { fpsTime=now }
            else { count+=1 }
            if now-fpsTime>=0.85 {
                fps=Int((Double(count)/(now-fpsTime)).rounded()); count=0; fpsTime=now
            }
            smoothedMS=smoothedMS == 0 ? ms : 0.9*smoothedMS+0.1*ms
            notify?(.frame(CaptureUpdate(pose:pose,skeleton:points,calibrating:solver.calibrating,
                                         fps:fps,inferenceMS:smoothedMS,hands:signs.feedback)))
            failures=0
        } catch {
            failures+=1
            if failures==4 { notify?(.failure(error as? TrackingError ?? .interrupted)) }
        }
    }
}

/// A session has a unique lifetime, including its permission request. A delayed
/// callback cannot reopen a stopped camera. Teardown and startup are serialized
/// across all devices so that changing the selected camera never opens two.
public final class Camera {
    private static let control=DispatchQueue(label:"local.facecapt.session",qos:.userInitiated)
    private let lens:Lens, rate:Rate, resources:URL
    private let lock=NSLock()
    private var cancelled=false
    private var started=false
    private var mirror:Bool
    private var handInput:Bool
    private var handBinding:HandBinding?
    private var pending:CaptureUpdate?
    private var heartbeat = 0.0
    private var analysis: VideoAnalysis?
    private var session: AVCaptureSession?
    private var frames: AVCaptureVideoDataOutput?
    private var observers=[NSObjectProtocol]()
    private let receive:(StreamEvent)->Void

    public init(lens:Lens, rate:Rate, mirror:Bool, resources:URL, hands:Bool=false, receive:@escaping (StreamEvent)->Void) {
        self.lens=lens; self.rate=rate; self.mirror=mirror
        self.resources=resources; self.receive=receive;self.handInput=hands
    }
    private var stopped:Bool { lock.withLock { cancelled } }

    public func start() {
        let first=lock.withLock {
            guard !started && !cancelled else { return false }
            started=true
            return true
        }
        guard first else {return}
        switch AVCaptureDevice.authorizationStatus(for:.video) {
        case .authorized: prepare()
        case .notDetermined:
            send(.permission)
            AVCaptureDevice.requestAccess(for:.video) { [weak self] allowed in
                guard let self, !self.stopped else { return }
                if allowed { self.prepare() } else { self.send(.failure(.access)) }
            }
        default: send(.failure(.access))
        }
    }

    public func reflect(_ enabled: Bool) {
        lock.withLock { mirror=enabled }
        Self.control.async { [weak self] in self?.analysis?.reflect(enabled) }
    }

    /// Optional on-device recognition. This does not reopen the camera.
    public func setHandsEnabled(_ enabled:Bool,binding:HandBinding?=nil) {
        lock.withLock {handInput=enabled;handBinding=binding}
        Self.control.async { [weak self] in self?.analysis?.gestures(enabled,binding:binding) }
    }

    public func calibrate() {
        Self.control.async { [weak self] in self?.analysis?.calibrate() }
    }

    public func stop() {
        let needsStop=lock.withLock {
            if cancelled { return false }
            cancelled=true; pending=nil
            return true
        }
        if needsStop { Self.control.async { self.teardown() } }
    }

    /// Latest result wins if the UI is temporarily busy, e.g. during resize.
    private func send(_ event:StreamEvent) {
        if case let .frame(frame)=event {
            let schedule=lock.withLock {
                guard !cancelled else { return false }
                heartbeat=CACurrentMediaTime()
                let first=pending == nil
                pending=frame
                return first
            }
            if schedule {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    let latest=self.lock.withLock { let packet=self.pending; self.pending=nil; return packet }
                    if let latest, !self.stopped { self.receive(.frame(latest)) }
                }
            }
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.stopped else { return }
                self.receive(event)
            }
        }
    }

    private func prepare() {
        guard !stopped else { return }
        send(.loading)
        Self.control.async { [weak self] in
            guard let self, !self.stopped else { return }
            do {
                let process:VideoAnalysis
                do { process=try VideoAnalysis(resources:self.resources,rate:self.rate,mirror:self.lock.withLock { self.mirror },
                                               hands:self.lock.withLock { self.handInput }) }
                catch { throw TrackingError.missingModel }
                guard !self.stopped else { return }
                self.analysis=process
                let input=self.lock.withLock { (self.handInput,self.handBinding) }
                process.gestures(input.0,binding:input.1)
                process.notify={ [weak self] in self?.send($0) }
                try self.begin(process)
            } catch {
                self.teardown()
                self.send(.failure(error as? TrackingError ?? .unavailable))
            }
        }
    }

    private func begin(_ process:VideoAnalysis) throws {
        guard let device=AVCaptureDevice(uniqueID:lens.id), device.isConnected else { throw TrackingError.disconnected }
        let video=try AVCaptureDeviceInput(device:device)
        let session=AVCaptureSession(), output=AVCaptureVideoDataOutput()
        self.session=session; frames=output
        try configure(session,device:device,input:video,output:output)
        guard !stopped else { return }
        output.setSampleBufferDelegate(process,queue:process.samples)
        let nc=NotificationCenter.default
        for event in [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification] {
            observers.append(nc.addObserver(forName:event,object:session,queue:nil) { [weak self] _ in
                self?.send(.failure(.interrupted))
            })
        }
        observers.append(nc.addObserver(forName:AVCaptureDevice.wasDisconnectedNotification,
                                        object:device,queue:nil) { [weak self] _ in
            self?.send(.failure(.disconnected))
        })
        lock.withLock { heartbeat=CACurrentMediaTime() }
        session.startRunning()
        guard session.isRunning else { throw TrackingError.unavailable }
        send(.running)
        checkFrames()
    }

    private func configure(_ session:AVCaptureSession,device:AVCaptureDevice,
                           input:AVCaptureDeviceInput,output:AVCaptureVideoDataOutput) throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard session.canAddInput(input) else { throw TrackingError.unavailable }
        session.addInput(input)
        let choices:[AVCaptureSession.Preset]=[.vga640x480,.medium,.hd1280x720,.low]
        if let preset=choices.first(where:session.canSetSessionPreset) { session.sessionPreset=preset }
        output.alwaysDiscardsLateVideoFrames=true
        guard session.canAddOutput(output) else { throw TrackingError.format }
        session.addOutput(output)
        let formats=[kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                     kCVPixelFormatType_32BGRA]
        guard let fmt=formats.first(where:output.availableVideoPixelFormatTypes.contains) else { throw TrackingError.format }
        output.videoSettings=[kCVPixelBufferPixelFormatTypeKey as String:fmt]
        if let connection=output.connection(with:.video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring=false
            connection.isVideoMirrored=false
        }
        // Respect each device's exact CMTime limits. Drivers with a fixed
        // frame rate are throttled by RateGate on the analysis queue.
        if (try? device.lockForConfiguration()) != nil {
            defer { device.unlockForConfiguration() }
            let desired=Double(rate.rawValue)
            let time=CMTime(value:1,timescale:Int32(rate.rawValue))
            if device.activeFormat.videoSupportedFrameRateRanges.contains(where:{
                $0.minFrameRate<=desired && desired<=$0.maxFrameRate &&
                CMTimeCompare(time,$0.minFrameDuration)>=0 && CMTimeCompare(time,$0.maxFrameDuration)<=0
            }) {
                device.activeVideoMinFrameDuration=time
                device.activeVideoMaxFrameDuration=time
            }
        }
    }

    private func checkFrames() {
        Self.control.asyncAfter(deadline:.now()+2) { [weak self] in
            guard let self, !self.stopped else { return }
            if self.lock.withLock({ CACurrentMediaTime()-self.heartbeat }) > 3.9 {
                self.send(.failure(.empty))
            } else { self.checkFrames() }
        }
    }

    private func teardown() {
        for token in observers { NotificationCenter.default.removeObserver(token) }
        observers.removeAll()
        frames?.setSampleBufferDelegate(nil,queue:nil)
        if session?.isRunning==true { session?.stopRunning() }
        frames=nil; session=nil; analysis=nil
    }
}
