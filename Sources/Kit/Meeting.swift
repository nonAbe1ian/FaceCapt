import Foundation
import CoreGraphics
import CoreMedia
import CoreMediaIO
import CoreVideo
import Metal
import QuartzCore

public enum MeetingError: LocalizedError {
    case unavailable, incompatible, busy, disconnected, buffer
    public var errorDescription:String? {
        switch self {
        case .unavailable: return "未找到 VirtualCamera4Mac。请在菜单栏中选择 Install / Activate，并允许相机扩展。"
        case .incompatible: return "虚拟摄像头没有可用的写入通道，请检查扩展版本。"
        case .busy: return "无法启动虚拟摄像头，请先关闭其他正在向它输出的程序。"
        case .disconnected: return "虚拟摄像头已断开或停止接收画面。请检查扩展后重新开启。"
        case .buffer: return "无法创建会议画面，请关闭会议输出后重试。"
        }
    }
}

/// CMIO consumer-facing device and sink convention documented by
/// https://github.com/m96-chan/VirtualCamera4Mac (Apache-2.0).
/// Only ever open the advertised output stream of this one UID.
final class MeetingSink {
    static let uid="B9E1C0F2-6A2E-4B7D-9C3A-2F1E7D4A5C6B"
    private let device, stream:CMIOObjectID
    private let queue:CMSimpleQueue
    private var desc:CMFormatDescription?
    private var running=false

    static func address(_ key:UInt32) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(mSelector:key,mScope:UInt32(kCMIOObjectPropertyScopeGlobal),
                                  mElement:UInt32(kCMIOObjectPropertyElementMain))
    }
    static func ids(_ id:CMIOObjectID,_ property:UInt32) -> [CMIOObjectID] {
        var attr=address(property),size:UInt32=0,used:UInt32=0
        guard CMIOObjectGetPropertyDataSize(id,&attr,0,nil,&size)==noErr,
              size>0,size<65536,size%4==0 else {return []}
        var found=[CMIOObjectID](repeating:0,count:Int(size)/4)
        let result=found.withUnsafeMutableBytes { p in
            CMIOObjectGetPropertyData(id,&attr,0,nil,size,&used,p.baseAddress!)
        }
        return result==noErr && used==size ? found:[]
    }
    static func matches(_ id:CMIOObjectID) -> Bool {
        var key=address(UInt32(kCMIODevicePropertyDeviceUID)),value:Unmanaged<CFString>?
        let size=UInt32(MemoryLayout.size(ofValue:value))
        var bytes:UInt32=0
        let status=withUnsafeMutablePointer(to:&value) {
            CMIOObjectGetPropertyData(id,&key,0,nil,size,&bytes,$0)
        }
        guard status==noErr,bytes==size,let name=value?.takeRetainedValue() as String? else {return false}
        return name.caseInsensitiveCompare(uid) == .orderedSame
    }
    static func find() -> CMIOObjectID? {
        ids(UInt32(kCMIOObjectSystemObject),UInt32(kCMIOHardwarePropertyDevices)).first(where:matches)
    }
    static func direction(_ id:CMIOObjectID) -> UInt32? {
        var key=address(UInt32(kCMIOStreamPropertyDirection)),value:UInt32=0,size:UInt32=0
        let status=CMIOObjectGetPropertyData(id,&key,0,nil,4,&size,&value)
        return status==noErr && size==4 ? value:nil
    }
    init() throws {
        guard let id=Self.find() else { throw MeetingError.unavailable }
        let pair=Self.ids(id,UInt32(kCMIODevicePropertyStreams))
        guard pair.count==2 else { throw MeetingError.incompatible }
        // CMIO's direction is relative to the client. An extension sink is
        // an output (0). Use the published ordering only when unspecified.
        let outputs=pair.filter { Self.direction($0)==0 }
        let output=outputs.count==1 ? outputs[0]:pair[1]
        guard Self.direction(output) != 1 else {throw MeetingError.incompatible}
        var q:Unmanaged<CMSimpleQueue>?
        guard CMIOStreamCopyBufferQueue(output,{_,_,_ in },nil,&q)==noErr,let q else {throw MeetingError.busy}
        device=id
        stream=output
        queue=q.takeRetainedValue()
        guard CMIODeviceStartStream(device,stream)==noErr else {throw MeetingError.busy}
        running=true
    }
    deinit {close()}
    func close() {
        guard running else {return}
        running=false
        CMIODeviceStopStream(device,stream)
    }

    var hasSpace:Bool {running && CMSimpleQueueGetCount(queue)<CMSimpleQueueGetCapacity(queue)}
    func send(_ frame:CVPixelBuffer) throws -> Bool {
        guard hasSpace else {return false}
        if desc==nil {
            guard CMVideoFormatDescriptionCreateForImageBuffer(allocator:nil,imageBuffer:frame,
                        formatDescriptionOut:&desc)==noErr else {throw MeetingError.buffer}
        }
        guard let desc else {throw MeetingError.buffer}
        let pts=CMClockGetTime(CMClockGetHostTimeClock())
        var timing=CMSampleTimingInfo(duration:CMTime(value:1,timescale:30),presentationTimeStamp:pts,
                                      decodeTimeStamp:.invalid)
        var sample:CMSampleBuffer?
        guard CMSampleBufferCreateForImageBuffer(allocator:nil,imageBuffer:frame,dataReady:true,
                makeDataReadyCallback:nil,refcon:nil,formatDescription:desc,sampleTiming:&timing,
                sampleBufferOut:&sample)==noErr,let sample else {throw MeetingError.buffer}
        // CMSimpleQueue takes a raw pointer. The sink consumes our +1.
        let handoff=Unmanaged.passRetained(sample)
        if CMSimpleQueueEnqueue(queue,element:handoff.toOpaque())==noErr {return true}
        handoff.release()
        return false
    }
}

/// A separate opaque scene in a bounded pool of IOSurfaces. No camera input,
/// preview view, window, skeleton or screen is accepted by this drawing path.
final class MeetingCanvas {
    static let width=1280, height=720
    private let engine:MetalRenderer
    private let pool:CVPixelBufferPool
    private let cache:CVMetalTextureCache
    private let sky:MTLTexture
    private let cap=[kCVPixelBufferPoolAllocationThresholdKey:6] as CFDictionary

    init(renderer:MetalRenderer,background:CGImage) throws {
        engine=renderer
        let w=Self.width,h=Self.height
        let props:[CFString:Any]=[
            kCVPixelBufferPixelFormatTypeKey:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey:w,kCVPixelBufferHeightKey:h,
            kCVPixelBufferMetalCompatibilityKey:true,
            kCVPixelBufferIOSurfacePropertiesKey:[:] as [String:Any]
        ]
        var p:CVPixelBufferPool?,c:CVMetalTextureCache?
        guard CVPixelBufferPoolCreate(nil,nil,props as CFDictionary,&p)==kCVReturnSuccess,let p,
              CVMetalTextureCacheCreate(nil,nil,renderer.device,nil,&c)==kCVReturnSuccess,let c
        else {throw MeetingError.buffer}
        pool=p; cache=c
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        d.storageMode = .shared
        d.usage = .shaderRead
        guard let texture=renderer.device.makeTexture(descriptor:d),
              let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                  space:CGColorSpace(name:CGColorSpace.sRGB)!,
                  bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue)
        else {throw MeetingError.buffer}
        let box=CGRect(x:0,y:0,width:w,height:h)
        ctx.setFillColor(gray:1,alpha:1);ctx.fill(box);ctx.draw(background,in:box)
        texture.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:0,withBytes:ctx.data!,bytesPerRow:w*4)
        sky=texture
    }

    func render(_ pose:Pose,zoom:Float,complete:@escaping(CVPixelBuffer?)->Void) throws -> Bool {
        let w=Self.width,h=Self.height
        var b:CVPixelBuffer?, t:CVMetalTexture?
        let rc=CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil,pool,cap,&b)
        if rc==kCVReturnWouldExceedAllocationThreshold {return false}
        guard rc==kCVReturnSuccess,let b,
              CVMetalTextureCacheCreateTextureFromImage(nil,cache,b,nil,.bgra8Unorm,w,h,0,&t)==kCVReturnSuccess,
              let t,let texture=CVMetalTextureGetTexture(t) else {throw MeetingError.buffer}
        let framing=Framing.upper(w,h,zoom:zoom)
        try engine.encode(pose,to:texture,framing:framing,backdrop:sky) { command in
            withExtendedLifetime(t) { complete(command.status == .completed ? b:nil) }
        }
        return true
    }
}

/// Call from the renderer's owner (main thread). The system publishes 30 fps
/// and repeats a stable pose. We don't redraw it just to satisfy a timeout.
public final class MeetingOutput {
    public static let name="VirtualCamera4Mac"
    public static let deviceID=MeetingSink.uid
    public static func isAvailable() -> Bool {MeetingSink.find() != nil}
    private let sink:MeetingSink
    private let canvas:MeetingCanvas
    private var last:CVPixelBuffer?
    private var dirty=false, inflight=false, running=true
    private var current=Pose(), zoom:Float=1
    private var timer:Timer?
    private var lastSend=CACurrentMediaTime()
    private var generation=0
    public private(set) var framesSent=0
    public var onFailure:((Error)->Void)?

    public init(renderer:MetalRenderer,background:CGImage) throws {
        sink=try MeetingSink()
        canvas=try MeetingCanvas(renderer:renderer,background:background)
        let pulse=Timer(timeInterval:0.24,repeats:true) { [weak self] _ in self?.heartbeat() }
        pulse.tolerance=0.035
        timer=pulse
        RunLoop.main.add(pulse,forMode:.common)
    }

    deinit {timer?.invalidate();sink.close()}
    public func stop() {
        guard running else {return}
        running=false
        timer?.invalidate();timer=nil
        last=nil
        sink.close()
    }
    public func update(_ pose:Pose,zoom:Float=1) {
        guard running else {return}
        generation &+= 1
        current=pose;self.zoom=zoom
        dirty=true
        pump()
    }
    private func fail(_ error:Error) {
        if running {stop();onFailure?(error)}
    }
    private func heartbeat() {
        guard running else {return}
        let age=CACurrentMediaTime()-lastSend
        if age>2.2 {fail(MeetingError.disconnected);return}
        if dirty {pump()}
        if age>0.18 && !inflight,let last {publish(last)}
    }
    private func publish(_ frame:CVPixelBuffer) {
        guard running else {return}
        do {
            if try sink.send(frame) {
                lastSend=CACurrentMediaTime()
                framesSent+=1
            }
        } catch {fail(error)}
    }
    private func pump() {
        guard running,dirty,!inflight,sink.hasSpace else {return}
        let sent=generation
        do {
            inflight=try canvas.render(current,zoom:zoom) { [weak self] buffer in
                DispatchQueue.main.async {
                    guard let self,self.running else {return}
                    self.inflight=false
                    guard let buffer else {self.fail(MeetingError.buffer);return}
                    self.last=buffer
                    self.dirty=self.generation != sent
                    self.publish(buffer)
                    self.pump()
                }
            }
        } catch {fail(error)}
    }
}
