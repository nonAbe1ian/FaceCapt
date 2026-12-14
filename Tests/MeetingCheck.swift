import AppKit
import AVFoundation
import CoreMedia
import ImageIO
import QuartzCore
import Metal

// Synthetic pose sequence -> Metal-rendered IOSurface -> CMIO sink. The
// optional consumer below can ONLY open the fixed VirtualCamera4Mac UID.
@main struct MeetingCheck {
    static func main() throws {
        let root=Bundle.main.resourceURL ?? URL(fileURLWithPath:".")
        let bundled=Bundle.main.bundleIdentifier=="local.nonabelian.FaceCapt.VirtualProbe"
        let path=bundled ? root.appendingPathComponent("Denia"):URL(fileURLWithPath:"Model/Denia")
        let engine=try MetalRenderer(directory:path)
        let bg=try StageArt.meetingBackground()
        let canvas=try MeetingCanvas(renderer:engine,background:bg)
        let seq=Demo.sequence()
        let receive=bundled || CommandLine.arguments.contains("--receive")
        let publish=receive || CommandLine.arguments.contains("--send")
        let w=1280,h=720
        var reference=[[UInt8]]()
        func snapshot(_ pose:Pose,_ file:Bool) throws {
            let wait=DispatchSemaphore(value:0)
            var sample:CVPixelBuffer?
            let submitted=try canvas.render(pose,zoom:1) { frame in sample=frame;wait.signal() }
            precondition(submitted && wait.wait(timeout:.now()+4) == .success)
            guard let img=sample else {throw MeetingError.buffer}
            guard CVPixelBufferGetIOSurface(img) != nil, CVPixelBufferGetWidth(img)==w,
                  CVPixelBufferGetHeight(img)==h,CVPixelBufferGetPixelFormatType(img)==kCVPixelFormatType_32BGRA else {
                throw MeetingError.buffer
            }
            reference.append(Probe.signature(img))
            CVPixelBufferLockBaseAddress(img,.readOnly)
            defer {CVPixelBufferUnlockBaseAddress(img,.readOnly)}
            let data=CVPixelBufferGetBaseAddress(img)!
            let stride=CVPixelBufferGetBytesPerRow(img)
            for y in 0..<h {
                let bytes=data.advanced(by:y*stride).assumingMemoryBound(to:UInt8.self)
                for x in 0..<w {precondition(bytes[x*4+3]==255,"Output must be opaque")}
            }
            if file {
                let c=CGContext(data:data,width:w,height:h,bitsPerComponent:8,bytesPerRow:stride,
                                space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue)!
                let url=URL(fileURLWithPath:"Review/Meeting.png")
                let dest=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
                CGImageDestinationAddImage(dest,c.makeImage()!,nil)
                precondition(CGImageDestinationFinalize(dest))
            }
        }
        var rest=seq[0]
        rest.cornerLift=0
        let poses=[rest,Mood.wink.apply(to:seq[57]),Mood.surprised.apply(to:seq[165]),Mood.grin.apply(to:seq[246])]
        precondition(poses[1].handSignR == .peace && poses[2].handSignL == .tinyHeart && poses[3].handSignL == .heart)
        for (i,p) in poses.enumerated() {try snapshot(p,i==1 && !bundled)}
        let diff=zip(reference[0],reference[1]).map {abs(Int($0)-Int($1))}.reduce(0,+)
        precondition(diff>10000)
        print("4 opaque IOSurface outputs, 1280 x 720, verified distinct poses.")
        guard publish else {return}
        let cam=AVCaptureDevice.DiscoverySession(deviceTypes:[.external],mediaType:.video,position:.unspecified)
            .devices.first { $0.uniqueID.uppercased()==MeetingOutput.deviceID && $0.localizedName==MeetingOutput.name }
        guard let cam,!cam.isInUseByAnotherApplication else {
            print("SKIP: no available virtual device or another application is already using it.")
            exit(3)
        }
        if receive {
            if CommandLine.arguments.contains("--if-authorized") && AVCaptureDevice.authorizationStatus(for:.video) != .authorized {
                print("SKIP: no existing receiver permission. No device was opened.")
                exit(4)
            }
            if AVCaptureDevice.authorizationStatus(for:.video) == .notDetermined {
                var answered=false
                AVCaptureDevice.requestAccess(for:.video) { _ in DispatchQueue.main.async {answered=true} }
                while !answered {RunLoop.main.run(until:Date(timeIntervalSinceNow:0.1))}
            }
            guard AVCaptureDevice.authorizationStatus(for:.video) == .authorized else {
                print("Virtual receiver permission was not granted.")
                exit(4)
            }
        }
        let output=try MeetingOutput(renderer:engine,background:bg)
        var failed=false
        output.onFailure={ print("Output error",$0);failed=true }
        let client=Probe(reference)
        if receive {try client.start(cam)}
        output.update(poses[0])
        for p in poses {
            for _ in 0..<25 {
                if !failed {output.update(p)}
                RunLoop.main.run(until:Date(timeIntervalSinceNow:1/30.0))
            }
        }
        let activelySent=output.framesSent
        RunLoop.main.run(until:Date(timeIntervalSinceNow:1.34))
        let resting=output.framesSent-activelySent
        if receive {client.stop()}
        output.stop()
        output.update(Pose())
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.32))
        let stopped=output.framesSent==activelySent+resting
        print("CMIO sent",activelySent,"static repeats",resting,"stopped",stopped)
        guard activelySent>=40 && resting>=3 && resting<11 && stopped && !failed else {exit(5)}
        if receive {
            print("AVFoundation received",client.count,"matching pose counts",client.hits,"lowest average 8-bit differences",client.best)
            guard client.count>50,client.hits.allSatisfy({$0>=4}) else {exit(6)}
        }
        print("PASS")
    }
}

private final class Probe:NSObject,AVCaptureVideoDataOutputSampleBufferDelegate {
    let session=AVCaptureSession()
    let q=DispatchQueue(label:"local.facecapt.verify")
    var count=0
    let reference:[[UInt8]]
    var hits=[Int](repeating:0,count:4)
    var best=[Double](repeating:255,count:4)
    init(_ truth:[[UInt8]]) {reference=truth}
    func start(_ virtual:AVCaptureDevice) throws {
        guard virtual.uniqueID.uppercased()==MeetingOutput.deviceID && virtual.localizedName==MeetingOutput.name
        else {throw MeetingError.incompatible}
        let source=try AVCaptureDeviceInput(device:virtual)
        let sink=AVCaptureVideoDataOutput()
        sink.videoSettings=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA]
        sink.alwaysDiscardsLateVideoFrames=true
        sink.setSampleBufferDelegate(self,queue:q)
        if session.canSetSessionPreset(.hd1280x720) {session.sessionPreset = .hd1280x720}
        guard session.canAddInput(source) else {throw MeetingError.incompatible}
        session.addInput(source)
        guard session.canAddOutput(sink) else {throw MeetingError.incompatible}
        session.addOutput(sink)
        q.async {self.session.startRunning()}
    }
    func stop() {q.sync {session.stopRunning()};q.sync {}}
    static func signature(_ image:CVPixelBuffer)->[UInt8] {
        CVPixelBufferLockBaseAddress(image,.readOnly)
        defer {CVPixelBufferUnlockBaseAddress(image,.readOnly)}
        let row=CVPixelBufferGetBytesPerRow(image)
        let ptr=CVPixelBufferGetBaseAddress(image)!.assumingMemoryBound(to:UInt8.self)
        var data=[UInt8]()
        for y in stride(from:24,to:704,by:16) {
            for x in stride(from:272,to:1010,by:16) {
                let i=y*row+x*4
                data.append(ptr[i]);data.append(ptr[i+1]);data.append(ptr[i+2])
            }
        }
        return data
    }
    func captureOutput(_ output:AVCaptureOutput,didOutput buffer:CMSampleBuffer,from connection:AVCaptureConnection) {
        guard let img=CMSampleBufferGetImageBuffer(buffer),CVPixelBufferGetWidth(img)==1280,
              CVPixelBufferGetHeight(img)==720,CVPixelBufferGetPixelFormatType(img)==kCVPixelFormatType_32BGRA else {return}
        count+=1
        let read=Self.signature(img)
        var d=[Double]()
        for ref in reference {
            let sum=zip(read,ref).reduce(0) {$0+abs(Int($1.0)-Int($1.1))}
            d.append(Double(sum)/Double(ref.count))
        }
        let i=d.indices.min(by:{d[$0]<d[$1]})!
        if d[i]<3 {hits[i]+=1}
        best[i]=min(best[i],d[i])
    }
}
