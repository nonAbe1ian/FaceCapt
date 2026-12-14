#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit
import MetalKit

/// MTKView stays paused. AppKit coalesces on-demand updates with the window.
final class Portrait:MTKView, MTKViewDelegate {
    var engine:MetalRenderer {didSet {device=engine.device;needsDisplay=true}}
    var pose=Pose() { didSet { needsDisplay=true } }
    var zoom:Float=1 { didSet { needsDisplay=true } }
    var failure: ((Error)->Void)?

    init(_ renderer:MetalRenderer) {
        engine=renderer
        super.init(frame:.zero,device:renderer.device)
        isPaused=true
        enableSetNeedsDisplay=true
        framebufferOnly=true
        colorPixelFormat = .bgra8Unorm
        clearColor=MTLClearColorMake(0,0,0,0)
        autoResizeDrawable=true
        delegate=self
        if let metal=layer as? CAMetalLayer {
            metal.isOpaque=false
            metal.backgroundColor=NSColor.clear.cgColor
            metal.maximumDrawableCount=2
            metal.colorspace=CGColorSpace(name:CGColorSpace.sRGB)
        }
        setAccessibilityElement(true)
        setAccessibilityLabel("达妮娅，二维角色画面")
    }
    required init(coder:NSCoder) { fatalError() }
    override var isOpaque:Bool { false }
    override var mouseDownCanMoveWindow:Bool { true }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize) { needsDisplay=true }
    func draw(in view:MTKView) {
        guard let surface=currentDrawable else {return}
        let t=surface.texture
        do {
            try engine.render(pose,to:t,framing:.stage(t.width,t.height,zoom:zoom),present:surface)
        } catch { failure?(error) }
    }
}
