#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit

enum StageArt {
    static func star(_ c:CGContext,_ point:CGPoint,_ r:CGFloat,_ col:CGColor) {
        c.saveGState()
        c.translateBy(x:point.x,y:point.y)
        c.scaleBy(x:r*0.75,y:r)
        c.move(to:CGPoint(x:0,y:-1))
        c.addQuadCurve(to:CGPoint(x:1,y:0),control:CGPoint(x:0.08,y:-0.08))
        c.addQuadCurve(to:CGPoint(x:0,y:1),control:CGPoint(x:0.08,y:0.08))
        c.addQuadCurve(to:CGPoint(x:-1,y:0),control:CGPoint(x:-0.08,y:0.08))
        c.addQuadCurve(to:CGPoint(x:0,y:-1),control:CGPoint(x:-0.08,y:-0.08))
        c.setFillColor(col); c.fillPath()
        c.restoreGState()
    }

    /// Static, resolution-independent backdrop. Only recomputed on resize.
    static func sky(_ c:CGContext,_ b:CGRect) {
        c.saveGState()
        c.clip(to:b)
        let w=b.width, h=b.height, u=min(w/655,h/735)
        let srgb=CGColorSpace(name:CGColorSpace.sRGB)!
        let base=CGGradient(colorsSpace:srgb,colors:[NSColor(0xc5d8fb).cgColor,
                         NSColor(0xd2ccfa).cgColor,NSColor(0xffdfeb).cgColor] as CFArray,
                         locations:[0,0.54,1])!
        c.drawLinearGradient(base,start:CGPoint(x:0,y:h*0.14),end:CGPoint(x:w,y:h*0.87),
                             options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        func glow(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ color:Int,_ opacity:CGFloat) {
            let g=CGGradient(colorsSpace:srgb,colors:[NSColor(color,opacity).cgColor,NSColor(color,0).cgColor] as CFArray,
                             locations:[0,1])!
            let p=CGPoint(x:x*w,y:y*h)
            c.drawRadialGradient(g,startCenter:p,startRadius:0,endCenter:p,endRadius:r*h,options:[])
        }
        glow(0.56,0.40,0.61,0xffffff,0.97)
        glow(0.05,0.63,0.46,0xfdefff,0.80)
        glow(0.87,0.07,0.46,0xffeffb,0.60)
        glow(0.09,0.04,0.24,0xfefdff,0.55)
        c.setLineWidth(max(0.75,0.9*u))
        for (d,alpha) in [(0.69,0.36),(0.76,0.46),(0.785,0.42)] {
            let size=d*h
            c.setStrokeColor(NSColor(0xffffff,alpha).cgColor)
            let circle=CGRect(x:w*0.5-size*0.5,y:h*0.483-size*0.5,width:size,height:size)
            if d==0.785 { c.setLineDash(phase:0,lengths:[1.4,5]) }
            c.strokeEllipse(in:circle)
        }
        c.setLineDash(phase:0,lengths:[])
        let stars:[(CGFloat,CGFloat,CGFloat)]=[
            (0.089,0.317,10),(0.124,0.299,4),(0.184,0.137,5),(0.280,0.193,9),
            (0.834,0.200,10),(0.860,0.175,4.8),(0.935,0.334,6.5),
            (0.915,0.519,12),(0.943,0.545,4.6),(0.147,0.497,5.5),
            (0.064,0.614,11.8),(0.094,0.638,4.4),(0.497,0.090,6)
        ]
        for (x,y,r) in stars {
            star(c,CGPoint(x:x*w,y:y*h),r*u,NSColor(0xffffff,0.90).cgColor)
        }
        // A deterministic sparse field. No timer runs for these details.
        for i in 1...42 {
            let x=CGFloat((503*i+881)%1033)/1033, y=CGFloat((779*i+362)%1009)/1009
            let r=CGFloat(i%4+2)*0.55*u
            c.setFillColor(NSColor(0xffffff,0.56).cgColor)
            c.fillEllipse(in:CGRect(x:x*w-r,y:y*h-r,width:r*2,height:r*2))
        }
        c.restoreGState()
    }
}

final class Sky:TopView {
    override var isOpaque:Bool {true}
    override var mouseDownCanMoveWindow:Bool {true}
    override func draw(_ dirtyRect:NSRect) {
        StageArt.sky(NSGraphicsContext.current!.cgContext,bounds)
    }
}

final class Signature:TopView {
    var imported:String? {didSet {needsDisplay=true}}
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect:NSRect) {
        let c=NSGraphicsContext.current!.cgContext
        let fade=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB)!,
                            colors:[NSColor(0x30254d,0.0).cgColor,NSColor(0x302659,0.52).cgColor] as CFArray,
                            locations:[0,1])!
        c.drawLinearGradient(fade,start:.zero,end:CGPoint(x:0,y:bounds.height),options:[])
        let y=bounds.height-72
        let center=CGPoint(x:39,y:y+23)
        c.saveGState()
        c.translateBy(x:center.x,y:center.y)
        c.setStrokeColor(NSColor(0xffffff,0.82).cgColor)
        c.setLineWidth(1.1)
        c.move(to:CGPoint(x:0,y:-18))
        for p in [CGPoint(x:12.8,y:0),CGPoint(x:0,y:18),CGPoint(x:-12.8,y:0)] { c.addLine(to:p) }
        c.closePath(); c.strokePath()
        StageArt.star(c,.zero,9,NSColor.white.cgColor)
        c.restoreGState()
        if let title=imported {
            textLine(title,CGRect(x:64,y:y-3,width:max(80,min(255,bounds.width-370)),height:30),20,.semibold,.white,.left)
            textLine("LIVE2D",CGRect(x:65,y:y+27,width:94,height:16),10,.semibold,.white,.left,spacing:2)
            return
        }
        textLine("达妮娅",CGRect(x:64,y:y-3,width:100,height:29),22,.semibold,.white,.left,spacing:2)
        textLine("DENIA",CGRect(x:65,y:y+27,width:64,height:16),10,.semibold,NSColor(0xffffff,0.91),.left,spacing:2)
        textLine("蓝铃午梦",CGRect(x:148,y:y+2,width:112,height:24),12,.medium,NSColor(0xffffff,0.95),.left,spacing:1.3)
    }
}
