import Foundation
import CoreMedia
import CoreVideo
import CoreGraphics
import ImageIO
import QuartzCore
import VideoToolbox

/// Feeds the actual FaceCapt processing queues with clocked VGA frames.
/// No AVCaptureSession, hardware lens, screenshots or user data.
private final class StreamFixture {
    let portrait:CGImage
    let hand:CGImage
    let transfer:VTPixelTransferSession
    init() throws {
        func picture(_ path:String)throws->CGImage {
            guard let source=CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil),
                  let photo=CGImageSourceCreateImageAtIndex(source,0,nil) else {throw CocoaError(.fileReadCorruptFile)}
            return photo
        }
        portrait=try picture("Build/Fixtures/portrait.jpg")
        hand=try picture("Build/HandFixtures/victory.jpg")
        var conversion:VTPixelTransferSession?
        precondition(VTPixelTransferSessionCreate(allocator:nil,pixelTransferSessionOut:&conversion)==0)
        transfer=conversion!
    }
    func frame(_ index:Int,_ format:OSType,_ visible:Bool)->CMSampleBuffer {
        func buffer(_ fmt:OSType)->CVPixelBuffer {
            var dst:CVPixelBuffer?
            let attrs=[kCVPixelBufferIOSurfacePropertiesKey:[:]] as CFDictionary
            precondition(CVPixelBufferCreate(nil,640,480,fmt,attrs,&dst)==kCVReturnSuccess)
            return dst!
        }
        let src=buffer(kCVPixelFormatType_32BGRA)
        CVPixelBufferLockBaseAddress(src,[])
        let c=CGContext(data:CVPixelBufferGetBaseAddress(src),width:640,height:480,bitsPerComponent:8,
            bytesPerRow:CVPixelBufferGetBytesPerRow(src),space:CGColorSpace(name:CGColorSpace.sRGB)!,
            bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue|CGImageAlphaInfo.noneSkipFirst.rawValue)!
        c.setFillColor(gray:0.74,alpha:1);c.fill(CGRect(x:0,y:0,width:640,height:480))
        c.interpolationQuality = .high
        // Keep the portrait's folded arms out of the one-palm phases.
        // Restore them in a separate negative test with the full image.
        c.saveGState()
        if !(116..<143).contains(index) {c.clip(to:CGRect(x:0,y:211,width:640,height:269))}
        c.draw(portrait,in:CGRect(x:253,y:0,width:384,height:480))
        c.restoreGState()
        if visible {
            let t=Double(index)*2*Double.pi/32
            let x=59-56*cos(t)
            let y=105+88*sin(t)
            let width=228.0,height=width*Double(hand.height)/Double(hand.width)
            c.draw(hand,in:CGRect(x:x,y:y,width:width,height:height))
        }
        c.flush()
        CVPixelBufferUnlockBaseAddress(src,[])
        let img:CVPixelBuffer
        if format==kCVPixelFormatType_32BGRA {img=src}
        else {
            img=buffer(format)
            precondition(VTPixelTransferSessionTransferImage(transfer,from:src,to:img)==0)
        }
        var desc:CMVideoFormatDescription?
        precondition(CMVideoFormatDescriptionCreateForImageBuffer(allocator:nil,imageBuffer:img,formatDescriptionOut:&desc)==0)
        var timing=CMSampleTimingInfo(duration:CMTime(value:1,timescale:20),
            presentationTimeStamp:CMTime(value:CMTimeValue(index),timescale:20),decodeTimeStamp:.invalid)
        var sample:CMSampleBuffer?
        precondition(CMSampleBufferCreateReadyWithImageBuffer(allocator:nil,imageBuffer:img,formatDescription:desc!,
                                            sampleTiming:&timing,sampleBufferOut:&sample)==0)
        return sample!
    }
}

@main struct HandStream {
    static func main()throws {
        let source=try StreamFixture()
        let dir=URL(fileURLWithPath:"Build")
        var rows=[[String:Any]]()
        let formats:[(String,OSType)]=[("420v",kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),
            ("420f",kCVPixelFormatType_420YpCbCr8BiPlanarFullRange),("BGRA",kCVPixelFormatType_32BGRA)]
        var passed=true
        for (name,format) in formats {
            let engine=try VideoAnalysis(resources:dir,rate:.balanced,mirror:false,hands:true)
            var packets=[CaptureUpdate](),errors=0
            engine.notify={event in
                switch event {
                case .frame(let packet):packets.append(packet)
                case .failure:errors+=1
                default:break
                }
            }
            var next=CACurrentMediaTime()
            for i in 0..<204 {
                autoreleasepool {
                    let sample=source.frame(i,format,i<55 || (74..<116).contains(i) || (143..<185).contains(i))
                    if i==74 {engine.reflect(true)}
                    if i==101 {engine.gestures(false)}
                    if i==116 {engine.reflect(false);engine.gestures(true)}
                    if i==143 {
                        // Real V-sign pixels on image left, deliberately
                        // locked to the opposite arm with a different cel.
                        engine.gestures(true,binding:HandBinding(imageLeft:false,sign:.tinyHeart))
                    }
                    let remaining=next-CACurrentMediaTime()
                    if remaining>0 {Thread.sleep(forTimeInterval:remaining)}
                    next=max(next+0.05,CACurrentMediaTime()+0.04)
                    engine.samples.sync {engine.ingest(sample)}
                }
            }
            precondition(packets.count==204)
            let fixed=packets[159..<185].filter{$0.pose.handSignL == .tinyHeart && $0.pose.handSignR == .relaxed && $0.pose[.liftL]>0.95}
            let xvals=fixed.map{$0.pose[.armXL]}
            let fixedSpan=(xvals.max() ?? 0)-(xvals.min() ?? 0)
            let released=packets[201...].allSatisfy{$0.pose.handSignL == .relaxed && $0.pose.handSignR == .relaxed}
            let folded=packets[116..<143].filter{$0.pose.handSignR != .relaxed || $0.pose.handSignL != .relaxed}
            if let h=packets[142].hands.traces.first {
                let d=h.points[0]-h.points[9]
                print(name,"folded pose span",hypot(d.x,d.y),"thumb",h.confidence[3],h.confidence[4])
            }
            let capture=packets[0..<55],move=packets[16..<55]
            let traced=capture.filter{$0.hands.state == .detected && $0.hands.traces.first?.points.count==21}
            let locked=move.filter{$0.pose.handSignR == .peace && $0.pose[.liftR]>0.95}
            let wrongArm=move.filter{$0.pose.handSignL != .relaxed}
            let flipped=packets[89..<101].filter{$0.pose.handSignL == .peace && $0.pose.handSignR == .relaxed}
            let after=packets[70..<74].allSatisfy{$0.hands.traces.isEmpty && $0.pose.handSignR == .relaxed}
            let off=packets[101..<116].allSatisfy{$0.hands.state == .off && $0.hands.traces.isEmpty &&
                $0.pose.handSignR == .relaxed && $0.pose.handSignL == .relaxed}
            let bad=packets.filter{$0.hands.state == .failure}.count+errors
            let faces=packets.filter{$0.skeleton.count==478}.count
            let values=Dictionary(grouping:packets.filter{$0.hands.sequence>0},by:{$0.hands.sequence})
            let durations=values.compactMap{$0.value.first?.hands.latencyMS}.sorted()
            let median=durations.isEmpty ? -1:durations[durations.count/2]
            func span(_ key:Axis)->Double {
                let list=locked.map{$0.pose[key]};return (list.max() ?? 0)-(list.min() ?? 0)
            }
            let horizontal=span(.armXR),vertical=span(.armYR)
            let ok=bad==0 && traced.count>=36 && locked.count>=23 && flipped.count>=6 && wrongArm.isEmpty &&
                folded.isEmpty && fixed.count>=22 && fixedSpan>0.40 && released && faces>=184 && horizontal>0.44 && vertical>0.70 && after && off
            let row:[String:Any]=["format":name,"resolution":[640,480],"input":packets.count,
                "faceWith478Points":faces,"detected21Of55":traced.count,"heldPeaceOf39":locked.count,
                "armXSpan":horizontal,"armYSpan":vertical,"wrongArm":wrongArm.count,
                "fixedOppositeArmOf26":fixed.count,"fixedArmXSpan":fixedSpan,"fixedReleased":released,
                "foldedArmActivationsOf27":folded.count,"mirroredOf12":flipped.count,"returnsToRest":after,"disabledClears":off,"errors":bad,
                "handRequestsReported":durations.count,"medianHandMS":median,"pass":ok]
            print(row)
            if !ok {
                print(packets.map{String($0.pose.handSignR.rawValue)}.joined())
                print(packets.map{String($0.pose.handSignL.rawValue)}.joined())
            }
            passed = passed && ok;rows.append(row)
        }
        let report:[String:Any]=["source":"Public MediaPipe portrait and victory test images, translated at 20 fps. No camera.",
                                 "results":rows,"pass":passed]
        try JSONSerialization.data(withJSONObject:report,options:[.sortedKeys,.prettyPrinted])
            .write(to:URL(fileURLWithPath:"Review/Hands.json"),options:.atomic)
        if !passed {exit(1)}
    }
}
