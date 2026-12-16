#if canImport(FaceCaptNative)
@_implementationOnly import FaceCaptNative
#endif
import CoreGraphics
import Foundation
import Metal
import QuartzCore

/// Placement in top-left pixel coordinates, shared by the window and proofs.
public struct Framing: Sendable {
    public let scale, cx, cy: Float
    public init(scale:Float, cx:Float, cy:Float) { self.scale=scale; self.cx=cx; self.cy=cy }
    public static func portrait(_ width:Int, _ height:Int, zoom:Float = 1) -> Framing {
        let h = Float(height)
        return Framing(scale:h*1.016*zoom, cx:Float(width)*0.5, cy:h*(0.565+0.074*(zoom-1)))
    }
    /// Keep the crown clear of the top edge and the knit cuffs below the crop.
    public static func upper(_ width:Int,_ height:Int,zoom:Float=1) -> Framing {
        let h=Float(height),z=max(1,zoom)
        return Framing(scale:h*(1240/1748)*z,cx:Float(width)*0.5,cy:h*(0.397+0.174*(z-1)))
    }
    /// Reserve the app toolbar above the hair. Conference output does not
    /// need this margin and uses upper() directly.
    public static func stage(_ width:Int,_ height:Int,zoom:Float=1) -> Framing {
        let f=upper(width,height,zoom:zoom)
        return Framing(scale:f.scale,cx:f.cx,cy:f.cy+Float(height)*0.053)
    }
    public static let reference = Framing(scale:1240,cx:620,cy:599)
    func transform(_ w:Int,_ h:Int) -> SIMD4<Float> {
        SIMD4(2*scale/Float(w),2*scale/Float(h),2*cx/Float(w)-1,1-2*cy/Float(h))
    }
}

/// No continuous display link. A frame is submitted only on a change of pose
/// or viewport. Both premultiplied texture pages share one render pass.
public final class MetalRenderer {
    public let device: MTLDevice
    public var layerNames:[String] { model.names }
    let model: DeniaModel
    private let queue: MTLCommandQueue
    private let pipelines:[MTLRenderPipelineState]
    public var mappedParameterCount:Int {model.mappedCount}
    public var companionRestOpening:Double? {model.companionRestOpening}
    private let box:SIMD4<Float>
    private let writeMask, testMask: MTLDepthStencilState
    private let atlas: [MTLTexture]
    private let indices, texcoords: MTLBuffer
    private let vertices: [MTLBuffer]
    // The window and meeting stream have independent viewport sizes.
    // Keep at most two masks to avoid a new allocation on every alternation.
    private var stencils = [MTLTexture]()
    private var frame = 0
    private let available = DispatchSemaphore(value:2)

    private static let shaders = """
        #include <metal_stdlib>
        using namespace metal;
        struct Sample { float4 pos [[position]]; float2 uv; };
        vertex Sample warp(uint i [[vertex_id]], device const float2* points [[buffer(0)]],
                           device const float2* coords [[buffer(1)]],
                           constant float4& transform [[buffer(2)]]) {
            Sample v;
            v.pos = float4(fma(points[i], transform.xy, transform.zw), 0, 1);
            v.uv = float2(coords[i].x, 1.0f-coords[i].y);
            return v;
        }
        fragment half4 paint(Sample f [[stage_in]], texture2d<half> atlas [[texture(0)]],
                             constant float4* tone [[buffer(0)]]) {
            constexpr sampler ink(filter::linear, address::clamp_to_edge);
            half4 rgba = atlas.sample(ink,f.uv) * half(tone[0].w);
            rgba.rgb *= half3(tone[0].xyz);
            rgba.rgb += (rgba.a-rgba.rgb)*half3(tone[1].xyz);
            if (rgba.a < half(0.00195h)) discard_fragment();
            return rgba;
        }
        """

    public init(directory: URL) throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let q = gpu.makeCommandQueue()
        else { throw FaceError.renderer }
        let rig = try DeniaModel(at:directory)
        model=rig; device=gpu; queue=q
        let lib=try gpu.makeLibrary(source:Self.shaders,options:nil)
        let ps=MTLRenderPipelineDescriptor()
        ps.vertexFunction=lib.makeFunction(name:"warp")
        ps.fragmentFunction=lib.makeFunction(name:"paint")
        ps.stencilAttachmentPixelFormat = .stencil8
        let color=ps.colorAttachments[0]!
        color.pixelFormat = .bgra8Unorm
        color.isBlendingEnabled=true
        color.sourceRGBBlendFactor = .one; color.sourceAlphaBlendFactor = .one
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        var states=[try gpu.makeRenderPipelineState(descriptor:ps)]
        color.destinationRGBBlendFactor = .one
        color.sourceAlphaBlendFactor = .zero; color.destinationAlphaBlendFactor = .one
        states.append(try gpu.makeRenderPipelineState(descriptor:ps))
        color.sourceRGBBlendFactor = .destinationColor
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        states.append(try gpu.makeRenderPipelineState(descriptor:ps))
        color.writeMask=[]
        states.append(try gpu.makeRenderPipelineState(descriptor:ps))
        pipelines=states
        func mask(_ writing:Bool) throws -> MTLDepthStencilState {
            let state=MTLDepthStencilDescriptor(), face=MTLStencilDescriptor()
            face.stencilCompareFunction = writing ? .always:.equal
            face.depthStencilPassOperation = writing ? .replace:.keep
            face.writeMask = writing ? 0xff:0
            state.frontFaceStencil=face; state.backFaceStencil=face
            guard let value=gpu.makeDepthStencilState(descriptor:state) else { throw FaceError.renderer }
            return value
        }
        writeMask=try mask(true); testMask=try mask(false)
        atlas=try rig.textureURLs.indices.map { page in
            let data=try rig.texturePixels(page)
            let spec=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:data.width,height:data.height,mipmapped:false)
            spec.storageMode = .shared; spec.usage = .shaderRead
            guard let tex=gpu.makeTexture(descriptor:spec) else {throw FaceError.renderer}
            tex.replace(region:MTLRegionMake2D(0,0,data.width,data.height),mipmapLevel:0,withBytes:data.data!,bytesPerRow:data.bytesPerRow)
            return tex
        }
        func buffer(_ length:Int) throws -> MTLBuffer {
            guard let b=gpu.makeBuffer(length:length,options:[.storageModeShared,.cpuCacheModeWriteCombined])
            else { throw FaceError.renderer }
            return b
        }
        let stride=MemoryLayout<csmVector2>.stride
        indices=try buffer(rig.totalIndices*4)
        texcoords=try buffer(rig.totalVertices*stride)
        vertices=try (0..<2).map { _ in try buffer(rig.totalVertices*stride) }
        let idx=indices.contents().assumingMemoryBound(to:UInt32.self)
        var x0=Float.infinity, y0=Float.infinity, x1 = -Float.infinity, y1 = -Float.infinity
        for i in 0..<rig.count where rig.indexCounts[i]>0 {
            guard let source=csmGetDrawableIndices(rig.handle)[i],
                  let uv=csmGetDrawableVertexUvs(rig.handle)[i],
                  let points=csmGetDrawableVertexPositions(rig.handle)[i] else {throw FaceError.malformed}
            for j in 0..<rig.indexCounts[i] {
                guard Int(source[j])<rig.vertexCounts[i] else {throw FaceError.malformed}
                idx[rig.iStarts[i]+j]=UInt32(rig.vStarts[i])+UInt32(source[j])
            }
            if csmGetDrawableOpacities(rig.handle)[i]>0.002 {
                for j in 0..<rig.vertexCounts[i] {
                    let p=points[j]
                    x0=min(x0,p.X);x1=max(x1,p.X);y0=min(y0,p.Y);y1=max(y1,p.Y)
                }
            }
            texcoords.contents().advanced(by:rig.vStarts[i]*stride).copyMemory(from:uv,byteCount:rig.vertexCounts[i]*stride)
        }
        guard x1>x0,y1>y0,(x1-x0).isFinite,(y1-y0).isFinite else {throw FaceError.model}
        box=SIMD4((x0+x1)*0.5,y1,x1-x0,y1-y0)
    }

    private func descriptor(for target:MTLTexture, clear:MTLClearColor) throws -> MTLRenderPassDescriptor {
        if let i=stencils.firstIndex(where:{ $0.width==target.width && $0.height==target.height }) {
            if i>0 {stencils.swapAt(0,i)}
        } else {
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.stencil8,width:target.width,
                                                          height:target.height,mipmapped:false)
            d.storageMode = device.supportsFamily(.apple1) ? .memoryless:.private
            d.usage = .renderTarget
            guard let created=device.makeTexture(descriptor:d) else {throw FaceError.renderer}
            stencils.insert(created,at:0)
            if stencils.count>2 {stencils.removeLast()}
        }
        let stencil=stencils[0]
        let pass=MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture=target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor=clear
        pass.colorAttachments[0].storeAction = .store
        pass.stencilAttachment.texture=stencil
        pass.stencilAttachment.loadAction = .clear
        pass.stencilAttachment.clearStencil=0
        pass.stencilAttachment.storeAction = .dontCare
        return pass
    }

    /// Call on a single owner thread. The CPU never writes a buffer in flight.
    @discardableResult
    public func render(_ pose: Pose, to target: MTLTexture, framing:Framing, present:CAMetalDrawable?=nil,
                clear:MTLClearColor = MTLClearColorMake(0,0,0,0)) throws -> MTLCommandBuffer {
        try encode(pose,to:target,framing:framing,present:present,clear:clear)
    }

    @discardableResult
    func encode(_ pose:Pose,to target:MTLTexture,framing:Framing,present:CAMetalDrawable?=nil,
                clear:MTLClearColor = MTLClearColorMake(0,0,0,0), backdrop:MTLTexture?=nil,
                completion:((MTLCommandBuffer)->Void)?=nil) throws -> MTLCommandBuffer {
        let pass=try descriptor(for:target,clear:clear)
        guard let cmd=queue.makeCommandBuffer() else {throw FaceError.renderer}
        if let backdrop {
            guard backdrop.width==target.width,backdrop.height==target.height,
                  backdrop.pixelFormat==target.pixelFormat,let blit=cmd.makeBlitCommandEncoder()
            else {throw FaceError.renderer}
            blit.copy(from:backdrop,to:target)
            blit.endEncoding()
            pass.colorAttachments[0].loadAction = .load
        }
        guard let draw=cmd.makeRenderCommandEncoder(descriptor:pass) else {throw FaceError.renderer}
        available.wait()
        cmd.addCompletedHandler { [available] _ in available.signal() }
        if let completion {cmd.addCompletedHandler { command in completion(command) }}
        model.update(pose)
        let xyz=vertices[frame%2]
        frame &+= 1
        let verts=csmGetDrawableVertexPositions(model.handle)!
        let stride=MemoryLayout<csmVector2>.stride
        for i in 0..<model.count where model.indexCounts[i]>0 {
            xyz.contents().advanced(by:model.vStarts[i]*stride)
                .copyMemory(from:verts[i]!,byteCount:model.vertexCounts[i]*stride)
        }
        var clip=framing.transform(target.width,target.height)
        if !model.builtin {
            let w=Float(target.width), h=Float(target.height)
            let zoom=max(1,framing.scale/(h*(1240/1748)))
            // Reserve a fixed travel envelope at a given zoom. Measuring
            // the current pose here would cancel the vertical animation.
            let headroom:Float=model.tracksBodyLift ? min(0.10,0.05*zoom):0.025
            let top:Float=present==nil ? headroom:0.10
            let clearance:Float=model.companionRestOpening==nil ? 0.96:0.84
            let scale=min((1-top-0.025)*h/box.w,clearance*w/box.z)*zoom
            clip=Framing(scale:scale,cx:w*0.5-box.x*scale,cy:h*top+box.y*scale).transform(target.width,target.height)
        }
        draw.setVertexBuffer(xyz,offset:0,index:0)
        draw.setVertexBuffer(texcoords,offset:0,index:1)
        draw.setVertexBytes(&clip,length:MemoryLayout.size(ofValue:clip),index:2)
        var bound = -1
        let opacity=csmGetDrawableOpacities(model.handle)!
        let mul=csmGetDrawableMultiplyColors(model.handle), scr=csmGetDrawableScreenColors(model.handle)
        var lastPipeline = -1
        func mesh(_ i:Int,_ alpha:Float,_ style:Int) {
            guard model.indexCounts[i]>0 else {return}
            if lastPipeline != style {
                draw.setRenderPipelineState(pipelines[style]);lastPipeline=style
            }
            if model.pages[i] != bound {
                bound=model.pages[i]; draw.setFragmentTexture(atlas[bound],index:0)
            }
            var tone=(SIMD4<Float>(1,1,1,alpha),SIMD4<Float>.zero)
            if !model.builtin,style != 3,let mul,let scr {
                tone.0=SIMD4(mul[i].X,mul[i].Y,mul[i].Z,alpha)
                tone.1=SIMD4(scr[i].X,scr[i].Y,scr[i].Z,0)
            }
            draw.setFragmentBytes(&tone,length:MemoryLayout.size(ofValue:tone),index:0)
            draw.drawIndexedPrimitives(type:.triangle,indexCount:model.indexCounts[i],indexType:.uint32,
                                       indexBuffer:indices,indexBufferOffset:model.iStarts[i]*4)
        }
        // Stencil values belong to a clip group, not a drawable ID. Redraw
        // the previous group's silhouette to clear it, also for >255 meshes.
        var active=[Int]()
        for i in model.order {
            var alpha=opacity[i]
            let clips=model.clipGroups[i], flag=model.flags[i]
            if model.builtin,let mask=clips.first {alpha *= opacity[mask]}
            if alpha<0.00195 || model.indexCounts[i]==0 {continue}
            if !clips.isEmpty && active != clips {
                draw.setDepthStencilState(writeMask)
                draw.setStencilReferenceValue(0)
                for m in active {mesh(m,1,3)}
                draw.setStencilReferenceValue(1)
                for m in clips {mesh(m,1,3)}
                active=clips
            }
            draw.setDepthStencilState(clips.isEmpty ? nil:testMask)
            if !clips.isEmpty {draw.setStencilReferenceValue(flag & 8 == 0 ? 1:0)}
            mesh(i,alpha,min(flag & 3,2))
        }
        draw.endEncoding()
        if let present { cmd.present(present) }
        cmd.commit()
        return cmd
    }
}
