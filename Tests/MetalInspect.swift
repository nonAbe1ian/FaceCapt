import Foundation
import CoreGraphics
import Metal
import ImageIO
import QuartzCore

@main struct MetalInspect {
    static func main() throws {
        let renderer=try MetalRenderer(directory:URL(fileURLWithPath:"Model/Denia"))
        let src=CGImageSourceCreateWithURL(URL(fileURLWithPath:"Artwork/Denia.png") as CFURL,nil)!
        let original=CGImageSourceCreateImageAtIndex(src,0,nil)!
        let native=try renderer.image(Pose(),width:1216,height:1293,framing:.reference)
        func bitmap(_ img:CGImage) -> CGContext {
            let c=CGContext(data:nil,width:1216,height:1293,bitsPerComponent:8,bytesPerRow:1216*4,
                            space:CGColorSpace(name:CGColorSpace.sRGB)!,
                            bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue)!
            c.draw(img,in:CGRect(x:0,y:0,width:1216,height:1293))
            return c
        }
        let master=bitmap(original), rest=bitmap(native)
        let a=master.data!.assumingMemoryBound(to:UInt8.self), b=rest.data!.assumingMemoryBound(to:UInt8.self)
        var total=0,peak=0,face=0,facePeak=0,off=0
        for y in 0..<1293 { for x in 0..<1216 {
            var pixel=0
            for ch in 0..<4 {
                let i=(y*1216+x)*4+ch
                let delta=abs(Int(a[i])-Int(b[i]))
                total+=delta
                pixel=max(pixel,delta)
                if (430..<807).contains(x) && (378..<696).contains(y) { face+=delta; facePeak=max(delta,facePeak) }
            }
            peak=max(peak,pixel)
            if pixel>6 {off+=1}
        } }
        print(renderer.device.name,"neutral RGBA MAE",Double(total)/(1216*1293*4),"peak",peak,">6",off)
        print("face RGBA MAE",Double(face)/(377*318*4),"peak",facePeak)
        let w=1280,h=1400
        let texture=try renderer.target(w,h)
        let frame=Framing.upper(w,h)
        let fill=MTLClearColorMake(0.855,0.870,1,1)
        var cpu=[Double](),gpu=[Double]()
        var demo=Demo()
        for i in 0..<360 {
            try autoreleasepool {
                let start=CACurrentMediaTime()
                let pose=demo.pose(at:Double(i)/30)
                let cmd=try renderer.render(pose,to:texture,framing:frame,clear:fill)
                let end=CACurrentMediaTime()
                cmd.waitUntilCompleted()
                if let error=cmd.error { throw error }
                if i>12 { cpu.append((end-start)*1000); gpu.append((cmd.gpuEndTime-cmd.gpuStartTime)*1000) }
                if [0,62,165,245].contains(i) {
                    let image=try renderer.image(pose,width:750,height:860,framing:.upper(750,860),clear:fill)
                    let url=URL(fileURLWithPath:"Build/GPU_\(i).png")
                    let dest=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
                    CGImageDestinationAddImage(dest,image,nil)
                    precondition(CGImageDestinationFinalize(dest))
                }
            }
        }
        print("360 frames at 1280x1400, CPU/GPU mean (ms)",cpu.reduce(0,+)/Double(cpu.count),gpu.reduce(0,+)/Double(gpu.count))
        let perf:[String:Any]=["device":renderer.device.name,"resolution":[w,h],"rendered":360,"measured":cpu.count,
            "meanCPUSubmissionMS":cpu.reduce(0,+)/Double(cpu.count),"meanGPUTimeMS":gpu.reduce(0,+)/Double(gpu.count),
            "renderOnly":true,"faceMeanAbsoluteRGBAError":Double(face)/(377*318*4)]
        try JSONSerialization.data(withJSONObject:perf,options:[.prettyPrinted,.sortedKeys])
            .write(to:URL(fileURLWithPath:"Review/Rendering.json"),options:.atomic)
        precondition(face<377*318*4*2)
    }
}
