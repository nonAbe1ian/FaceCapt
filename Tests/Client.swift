import Foundation
import FaceCaptKit
import Metal
import QuartzCore

@main struct Client {
    static func main() throws {
        let path=URL(fileURLWithPath:"Model/Denia")
        let gpu=try MetalRenderer(directory:path)
        let texture=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:640,height:720,mipmapped:false)
        texture.usage=[.renderTarget]; texture.storageMode = .shared
        let target=gpu.device.makeTexture(descriptor:texture)!
        let fixture=try Fixture()
        let mesh=try Tracker()
        var solve=Solver()
        var result:FaceFrame?
        let start=CACurrentMediaTime()
        var dt=[Double](), count=0
        for i in 0..<90 {
            try autoreleasepool {
                let before=CACurrentMediaTime()
                let t=Double(i)/30
                result=try mesh.analyze(fixture.frame,now:t)
                let pose=solve.advance(result,now:t,mirror:true)
                let cmd=try gpu.render(pose,to:target,framing:.upper(640,720))
                cmd.waitUntilCompleted()
                if let err=cmd.error { throw err }
                if result != nil {count+=1}
                if i>=10 { dt.append((CACurrentMediaTime()-before)*1000) }
                precondition(Axis.allCases.allSatisfy { $0.range.contains(pose[$0]) })
            }
        }
        precondition(!solve.calibrating && count>=88)
        let frame=result!
        let e=zip(frame.points,fixture.truth).map {hypot($0.0.x-$0.1.x,$0.0.y-$0.1.y)}
        let s=zip(frame.scores,fixture.scores).map {abs(Double($0.0)-$0.1)}
        let error=e.reduce(0,+)/478
        let expression=s.reduce(0,+)/52
        print("External swift client • 90 frames, detected",count,"layers",gpu.layerNames.count,
              "parameters",Axis.allCases.count)
        print("Elapsed",CACurrentMediaTime()-start,"steady inference + solve + blocking GPU ms",dt.reduce(0,+)/Double(dt.count))
        print("Average 2D landmark error in original pixels",error,"mean coefficient difference",expression)
        precondition(frame.points.count==478 && frame.scores.count==52 && error<3.5 && expression<0.065)
        var standby=Pose()
        for k in 90...120 { standby=solve.advance(nil,now:Double(k)/30,mirror:true) }
        precondition(Axis.allCases.allSatisfy { abs($0.rest-standby[$0])<0.02 })
        var pixels=[UInt32](repeating:0,count:640*720)
        pixels.withUnsafeMutableBytes { target.getBytes($0.baseAddress!,bytesPerRow:4*640,
                                                        from:MTLRegionMake2D(0,0,640,720),mipmapLevel:0) }
        precondition(pixels.filter { $0>>24>250 }.count>95000)
        precondition(pixels[0]==0)
        // Probe only device enumeration. The client does not start a session.
        let devices=Lens.devices()
        if devices.contains(where:{$0.builtIn}) {precondition(devices.first!.builtIn)}
        print("Discovered devices",devices.count,"built-in first",devices.first?.builtIn ?? false)
        print("PASS")
    }
}
