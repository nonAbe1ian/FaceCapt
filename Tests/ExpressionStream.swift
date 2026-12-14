import Foundation
import CoreVideo
import QuartzCore

/// Offline regression driver for the three public OpenFace sample clips.
/// No device enumeration, capture session, image export or audio playback.
@main struct ExpressionStream {
    static let clips=["default.wmv","changeLighting.wmv","2015-10-15-15-14.avi"]
    static func main() throws {
        let root=URL(fileURLWithPath:"Build/ExpressionFixtures")
        let images=try ExpressionSheets.run(root)
        var tests=[[String:Any]]()
        if CommandLine.arguments.contains("--sheets") {return}
        for name in clips {
            let file=root.appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath:file.path) {continue}
            tests.append(try run(file))
        }
        guard !tests.isEmpty else {throw TrackingError.empty}
        let report:[String:Any]=["input":"Public OpenFace samples, 640x480 BGRA, 15 fps",
            "source":"https://github.com/TadasBaltrusaitis/OpenFace/tree/master/samples",
            "method":"Vision + Core ML + Solver, independent calibration for each clip. Windows are zero-based and inclusive. Signed corner lift -1 to 1. No manual moods.",
            "physicalCamera":false,"clips":tests,"additionalStaticChecks":images]
        try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys])
            .write(to:URL(fileURLWithPath:"Review/ExpressionTracking.json"),options:.atomic)
    }
    static func run(_ video:URL) throws -> [String:Any] {
        let fps=15.0, w=640,h=480,n=w*h*4
        let tracker=try Tracker(directory:URL(fileURLWithPath:"Build"),full:true)
        let ff=Process(), pipe=Pipe()
        ff.executableURL=URL(fileURLWithPath:CommandLine.arguments[1])
        ff.arguments=["-nostdin","-v","error","-i",video.path,"-an","-vf",
                      "fps=15,scale=640:480:force_original_aspect_ratio=decrease,pad=640:480:(ow-iw)/2:(oh-ih)/2",
                      "-pix_fmt","bgra","-f","rawvideo","-"]
        ff.standardOutput=pipe
        try ff.run()
        var frame: CVPixelBuffer?
        let attrs=[kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        guard CVPixelBufferCreate(nil,w,h,kCVPixelFormatType_32BGRA,attrs,&frame)==kCVReturnSuccess,let frame
        else {throw TrackingError.format}
        var rows=["i,yaw,pitch,roll,w,gap,corners,skew,browAngle,smile,frown,pull,press,stretch,pucker,jaw,down,inner,outer,squint,wide,eyeL,eyeR,browL,browR,form,outLift,outTilt,outAngle,outGap,outO,outEyeL,outEyeR,outBrowL,outBrowR,outX15,outTilt15,outAngle15,outGap15,calibrating"]
        var live=[Pose](),economy=[Pose]()
        var index=0,solver=Solver(),simple=Solver(),times=[Double]()
        while true {
            let more:Bool=try autoreleasepool {
                let bytes=pipe.fileHandleForReading.readData(ofLength:n)
                if bytes.isEmpty {return false}
                precondition(bytes.count==n)
                CVPixelBufferLockBaseAddress(frame,[])
                let base=CVPixelBufferGetBaseAddress(frame)!,stride=CVPixelBufferGetBytesPerRow(frame)
                bytes.withUnsafeBytes { src in
                    for i in 0..<h {memcpy(base+i*stride,src.baseAddress!+i*w*4,w*4)}
                }
                CVPixelBufferUnlockBaseAddress(frame,[])
                let t=Double(index)/fps
                let face=try tracker.analyze(frame,now:t)
                let start=CACurrentMediaTime()
                let a=solver.advance(face,now:t,mirror:false)
                times.append(1000*(CACurrentMediaTime()-start))
                let b=simple.advance(face.map { FaceFrame(points:$0.points,confidence:$0.confidence) },now:t,mirror:false)
                live.append(a);economy.append(b)
                if let f=face,let m=Measurements(f) {
                    let v=m.values
                    let numbers:[Double]=[v[.yaw],v[.pitch],v[.roll],m.wide,v[.open],v[.form],v[.smirk],v[.slant],
                        m.smile,m.frown,m.pull,m.press,m.stretch,m.round,m.jaw,m.down,m.inner,m.outer,
                        (m.squintL+m.squintR)*0.5,(m.brightL+m.brightR)*0.5,v[.eyeL],v[.eyeR],v[.browL],v[.browR],
                        a[.form],a.cornerLift,a[.smirk],a[.slant],a[.open],a[.purse],a[.eyeL],a[.eyeR],a[.browL],a[.browR],
                        b.cornerLift,b[.smirk],b[.slant],b[.open],solver.calibrating ? 1:0]
                    precondition(numbers.allSatisfy(\.isFinite))
                    rows.append(String(index)+","+numbers.map {String(format:"%.5f",$0)}.joined(separator:","))
                }
                index+=1
                return true
            }
            if !more {break}
        }
        ff.waitUntilExit()
        precondition(ff.terminationStatus==0 && rows.count>15)
        try rows.joined(separator:"\n").write(to:video.appendingPathExtension("csv"),atomically:true,encoding:.utf8)
        let median=times.sorted()[times.count/2]
        print(video.lastPathComponent,rows.count-1,"/",index,"frames with face, solve median ms",median)
        precondition(rows.count-1>=Int(0.98*Double(index)))
        var windows=[[String:Any]]()
        func sample(_ label:String,_ range:ClosedRange<Int>,_ limit:ClosedRange<Double>) {
            let values=live[range].map(\.cornerLift).sorted()
            let z=values[values.count/2],upper=values.last!,lower=values.first!
            let gap=live[range].map { $0[.open] }.max()!
            print(label,"corner min/median/max",lower,z,upper,"max open",gap)
            precondition(limit.contains(z),label)
            if label=="speech" {precondition(gap>0.11 && upper<0.12)}
            if label=="rest" || label=="lighting" || label=="head motion" {precondition(upper<0.16)}
            windows.append(["window":label,"from":range.lowerBound,"through":range.upperBound,
                "minCorner":lower,"medianCorner":z,"maxCorner":upper,"peakOpening":gap,
                "positiveAbove20Percent":values.filter{$0>0.20}.count,
                "geometryOnlyPeak":economy[range].map { abs($0.cornerLift) }.max()!])
        }
        switch video.lastPathComponent {
        case "default.wmv":
            sample("closed smile",36...55,0.30...0.89)
            sample("rest",144...159,-0.12...0.12)
            sample("speech",160...217,-0.12...0.12)
            sample("broad smile",231...272,0.79...1)
            let recorded=live.map { pose in Axis.allCases.map { pose[$0] } }
            try JSONEncoder().encode(recorded).write(to:URL(fileURLWithPath:"Build/Recognized.json"),options:.atomic)
        case "changeLighting.wmv":sample("lighting",13...87,-0.1...0.1)
        default: sample("head motion",190...333,-0.1...0.1)
        }
        return ["sample":video.lastPathComponent,"frames":index,"detected":rows.count-1,"windows":windows,
                "solveOnlyMedianMS":median,"pass":true]
    }
}
