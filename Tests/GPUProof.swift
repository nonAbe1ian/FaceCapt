import Foundation
#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import CoreGraphics
import Metal
import QuartzCore

extension MetalRenderer {
    func target(_ w:Int, _ h:Int) throws -> MTLTexture {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        d.storageMode = .shared; d.usage = .renderTarget
        guard let surface=device.makeTexture(descriptor:d) else { throw FaceError.renderer }
        return surface
    }

    func read(_ target:MTLTexture, into pixels: UnsafeMutableRawPointer) {
        target.getBytes(pixels,bytesPerRow:target.width*4,
                        from:MTLRegionMake2D(0,0,target.width,target.height),mipmapLevel:0)
    }

    func image(_ pose:Pose,width:Int,height:Int,framing:Framing,
               clear:MTLClearColor = MTLClearColorMake(0,0,0,0)) throws -> CGImage {
        let buffer=try target(width,height)
        let cmd=try render(pose,to:buffer,framing:framing,clear:clear)
        cmd.waitUntilCompleted()
        if let err=cmd.error { throw err }
        let c=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
                        space:CGColorSpace(name:CGColorSpace.sRGB)!,
                        bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue)!
        read(buffer,into:c.data!)
        return c.makeImage()!
    }
}
