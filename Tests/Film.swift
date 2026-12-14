import AppKit
import Foundation
import Metal

/// Offline animation export for deterministic tests. The --tracking
/// option reads avatar parameters obtained from the public test clip.
/// The live app cannot record camera footage.
@main struct Film {
    static func main() throws {
        let arms=CommandLine.arguments.contains("--arms")
        let expressions=CommandLine.arguments.contains("--moods")
        let tracked=CommandLine.arguments.contains("--tracking")
        let trace=tracked ? try TrackingReplay.load("Recognized"):[]
        let name=tracked ? "LiveExpressions":arms ? "GestureDemo":(expressions ? "ExpressionDemo":"Denia")
        let close=expressions || tracked
        let w=close ? 1000:1080, h=close ? 960:1240, fps=tracked ? 15:30
        let bounds=CGRect(x:0,y:0,width:w,height:h)
        func bitmap() -> CGContext {
            CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                      space:CGColorSpace(name:CGColorSpace.sRGB)!,
                      bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue)!
        }
        let sky=bitmap()
        sky.translateBy(x:0,y:CGFloat(h)); sky.scaleBy(x:1,y:-1)
        StageArt.sky(sky,bounds)
        let renderer=try MetalRenderer(directory:URL(fileURLWithPath:"Model/Denia"))
        let texture=try renderer.target(w,h)
        let anim=bitmap(), merged=bitmap()
        let ff=Process(), pipe=Pipe()
        ff.executableURL=URL(fileURLWithPath:CommandLine.arguments[1])
        ff.arguments=["-hide_banner","-loglevel","error","-y","-f","rawvideo","-pix_fmt","bgra",
                      "-s","\(w)x\(h)","-r","\(fps)","-i","pipe:0","-an","-c:v","libx264","-threads","4",
                      "-filter:v","scale=out_color_matrix=bt709,format=yuv420p",
                      "-colorspace","bt709","-color_primaries","bt709","-color_trc","bt709",
                      "-crf","15","-preset","fast","-movflags","+faststart","Review/"+name+".mp4"]
        ff.standardInput=pipe
        try ff.run()
        var demo=Demo()
        let signs=arms ? try HandSamples().animation(fps:fps,readingFPS:15):[]
        var moods=MoodMotion()
        let changes=[9:1,43:2,77:3,111:4,145:5,179:6,213:7,247:8,281:9,318:0]
        let count=tracked ? trace.count:Int(Demo.duration*Double(fps))
        for frame in 0..<count {
            try autoreleasepool {
                let time=Double(frame)/Double(fps)
                var pose=tracked ? trace[frame]:demo.pose(at:time)
                if arms {
                    for a in Axis.hands {pose[a]=signs[frame][a]}
                }
                if expressions {
                    pose.lowerHands()
                    for a in Mood.channels {pose[a]=a.rest}
                    if let key=changes[frame] {moods.select(Mood(rawValue:key)!,now:time)}
                    pose=moods.apply(to:pose,now:time)
                }
                let framing:Framing=close ? .portrait(w,h,zoom:tracked ? 1.32:1):.upper(w,h)
                let cmd=try renderer.render(pose,to:texture,framing:framing)
                cmd.waitUntilCompleted()
                if let err=cmd.error {throw err}
                renderer.read(texture,into:anim.data!)
                memcpy(merged.data!,sky.data!,w*h*4)
                merged.draw(anim.makeImage()!,in:bounds)
                let data=Data(bytesNoCopy:merged.data!,count:w*h*4,deallocator:.none)
                try pipe.fileHandleForWriting.write(contentsOf:data)
            }
        }
        try pipe.fileHandleForWriting.close()
        ff.waitUntilExit()
        precondition(ff.terminationStatus==0)
    }
}
