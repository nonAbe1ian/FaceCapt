import AppKit
import Foundation
import FaceCaptKit
import ImageIO

/// Unpresented test window. Call the actual views' drawing code, with a
/// private GPU render target replacing the display drawable. There is no
/// desktop capture, camera start, global input or network access here.
@main struct WindowCheck {
    static func main() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance=NSAppearance(named:.aqua)
        let scene=try Scene(resources:URL(fileURLWithPath:CommandLine.arguments[1]))
        let ws=scene.workspace
        let frames=Demo.sequence()
        let transport=ws.transport
        let original=ws.controls.mirrored
        ws.controls.mirrored=true
        func verify(_ index:Int,_ mix:MotionMix=MotionMix()) {
            let actual=ws.portrait.pose
            let expected=mix.apply(to:frames[index])
            precondition(transport.index==index)
            for key in Axis.allCases {precondition(actual[key]==expected[key],"Frame \(index+1) \(key)")}
        }
        precondition(ws.controls.mode == .idle && transport.isHidden)
        func spin(_ duration:Double=0.92) {RunLoop.current.run(until:Date(timeIntervalSinceNow:duration))}
        // Let AppKit set up the first view/layout transaction before timing
        // the progress of the manual transition.
        ws.layoutSubtreeIfNeeded()
        spin(0.32)
        ws.gestures.buttons[0].onPress?()
        let fire=CACurrentMediaTime()
        var moved=false
        while CACurrentMediaTime()-fire<0.34 {
            spin(0.015)
            if ws.portrait.pose[.liftR]>0 && ws.portrait.pose[.liftR]<1 {moved=true;break}
        }
        print("Manual lift first progress",ws.portrait.pose[.liftR],"after",CACurrentMediaTime()-fire)
        precondition(moved,"Manual preview must pass through a partially raised frame")
        spin(0.8)
        precondition(ws.portrait.pose[.liftR]==1)
        let signs=try HandSamples()
        let trace=ws.controls.trace
        ws.layoutSubtreeIfNeeded()
        trace.mode = .tracking
        let face=try Fixture()
        let engine=try Tracker()
        let start=CACurrentMediaTime()
        let reading=try engine.analyze(face.frame,now:start)!
        trace.dots=reading.points.map{SIMD2(Float($0.x),Float($0.y))}
        trace.hands=HandDiagnostics(state:.detected,traces:signs.at("victory.jpg",0.25,0.53),sequence:1)
        trace.pose=ws.portrait.pose
        trace.fps=0
        trace.ms=1000*(CACurrentMediaTime()-start)
        try draw(trace,"Review/HandSkeleton.png")
        trace.mode = .idle
        trace.dots=[];trace.hands=HandDiagnostics()
        ws.gestures.live=true
        ws.gestures.diagnostic=HandDiagnostics(state:.detected,traces:signs["victory.jpg"],sequence:2)
        if ws.gestures.enabled {
            precondition(ws.gestures.binding==HandBinding(imageLeft:true,sign:.peace))
            precondition(ws.gestures.apply(Pose(),live:true).handSignR == .relaxed)
        }
        ws.gestures.layoutSubtreeIfNeeded()
        try draw(ws.gestures,"Review/HandPanel.png")
        ws.gestures.live=false;ws.gestures.diagnostic=HandDiagnostics()
        precondition(ws.portrait.pose.handSignR == .peace && ws.controls.mode == .idle)
        ws.gestures.badges[1].onPress?()
        spin()
        precondition(ws.portrait.pose.handSignL == .peace && ws.portrait.pose.handSignR == .relaxed)
        ws.gestures.buttons[1].onPress?()
        spin()
        precondition(ws.portrait.pose.handSignL == .tinyHeart)
        ws.gestures.buttons[3].onPress?()
        spin()
        precondition(ws.portrait.pose.handSignL == .heart && ws.portrait.pose.handSignR == .heart)
        ws.moods.loadPreviews()
        for m in Mood.allCases.dropFirst() {
            ws.moods.items[m.rawValue-1].onPress?()
            spin(0.31)
            let expected=m.apply(to:Pose())
            precondition(ws.portrait.pose.handSignR == .heart)
            for key in [Axis.slant,.blush,.open,.smirk,.form,.eyeL,.eyeR] {
                precondition(abs(ws.portrait.pose[key]-expected[key])<0.00001,m.title+" "+key.rawValue)
            }
            if m == .shy {ws.moods.layoutSubtreeIfNeeded();try draw(ws.moods,"Review/MoodPanel.png")}
        }
        let amount=ws.moods.subviews.compactMap{$0 as? NSSlider}.first!
        for percent in [0.0,47.0,100.0] {
            amount.doubleValue=percent;amount.sendAction(amount.action,to:amount.target)
            precondition(abs(ws.portrait.pose[.form] - Mood.pout.apply(to:Pose(),amount:percent/100)[.form])<0.0001)
        }
        ws.moods.reset.onPress?()
        spin(0.31)
        precondition(ws.portrait.pose[.form]==0)
        let initialSensitivity=ws.moods.sensitivity
        let save=ws.moods.sensitivityChanged
        ws.moods.sensitivityChanged=nil
        for percent in [50.0,100.0,180.0] {
            amount.doubleValue=percent;amount.sendAction(amount.action,to:amount.target)
            precondition(ws.moods.sensitivity==percent/100)
            precondition(ws.portrait.pose[.form]==0 && ws.moods.motion.strength==1)
        }
        ws.moods.reset.onPress?()
        precondition(ws.moods.sensitivity==1)
        try draw(ws.moods,"Review/TrackingPanel.png")
        ws.moods.setSensitivity(initialSensitivity);ws.moods.sensitivityChanged=save
        ws.gestures.reset.onPress?()
        spin()
        precondition(ws.portrait.pose.handSignL == .relaxed && ws.portrait.pose.handSignR == .relaxed)
        scene.toggleDemo()
        precondition(ws.controls.mode == .demo && transport.running && !transport.isHidden)
        scene.pauseDemo()
        verify(0)
        scene.previousFrame()
        verify(Demo.frameCount-1)
        scene.nextFrame()
        verify(0)
        for i in (0..<Demo.frameCount).reversed() {scene.seek(to:i);verify(i)}
        scene.seek(to:43)
        verify(43)
        scene.togglePhysics()
        precondition(!ws.settings.mix.enabled)
        verify(43,ws.settings.mix)
        scene.togglePhysics()
        verify(43)
        let sliders=ws.settings.subviews.compactMap { $0 as? NSSlider }
        precondition(sliders.count==6)
        for slider in sliders {
            slider.doubleValue=33
            slider.sendAction(slider.action,to:slider.target)
            let group=MovingPart(rawValue:slider.tag)!
            precondition(ws.settings.mix[group]==0.33)
            verify(43,ws.settings.mix)
        }
        ws.settings.subviews.compactMap { $0 as? ActionButton }.first(where:{$0.title=="恢复默认"})?.onPress?()
        verify(43)
        scene.toggleSidebar()
        precondition(transport.isHidden)
        scene.toggleSidebar()
        precondition(!transport.isHidden)
        for index in [52,151,243] {
            scene.seek(to:index)
            verify(index)
            scene.nextFrame()
            verify(index+1)
            scene.previousFrame()
            verify(index)
        }
        scene.pauseDemo()
        precondition(transport.running)
        scene.pauseDemo()
        precondition(!transport.running)
        scene.seek(to:57)
        ws.gestures.buttons[3].onPress?()
        spin()
        precondition(ws.portrait.pose.handSignR == .heart)
        ws.gestures.reset.onPress?();spin();verify(57)
        for size in [CGSize(width:875,height:650),CGSize(width:1440,height:900),CGSize(width:1050,height:748)] {
            scene.window.setContentSize(size)
            ws.layoutSubtreeIfNeeded()
            precondition(ws.transport.frame.minX>207 && ws.transport.frame.maxX<ws.controls.frame.minX)
            precondition(ws.controls.trace.frame.height>72)
            precondition(ws.hands.frame.maxX<ws.output.frame.minX && ws.hands.frame.minX>ws.expression.frame.maxX && ws.expression.frame.minX>153)
            if size.width==1050 {try draw(ws,"Review/Window.png")}
        }
        ws.settings.layoutSubtreeIfNeeded()
        try draw(ws.settings,"Build/Settings.png")
        scene.toggleZoom()
        precondition(ws.portrait.zoom>1)
        scene.toggleDemo()
        ws.controls.mirrored=original
        precondition(ws.controls.mode == .idle && transport.isHidden)
        print("Unpresented AppKit window: 360 reverse seeks, wrap, six independent groups, hand transitions + landmarks, nine moods, 0/47/100% strength, pause/resume, zoom and sidebar, three sizes PASS")
    }

    static func draw(_ root:NSView,_ name:String) throws {
        let w=Int(root.bounds.width)*2,h=Int(root.bounds.height)*2
        let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                          space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x:0,y:CGFloat(h));ctx.scaleBy(x:2,y:-2)
        func visit(_ view:NSView) throws {
            if view.isHidden {return}
            ctx.saveGState()
            if view !== root {ctx.translateBy(x:view.frame.minX,y:view.frame.minY)}
            ctx.clip(to:view.bounds)
            if let p=view as? Portrait {
                let width=Int(p.bounds.width)*2,height=Int(p.bounds.height)*2
                let img=try p.engine.image(p.pose,width:width,height:height,framing:.stage(width,height,zoom:p.zoom))
                ctx.translateBy(x:0,y:p.bounds.height);ctx.scaleBy(x:1,y:-1)
                ctx.draw(img,in:p.bounds)
            } else {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx,flipped:true)
                view.draw(view.bounds)
                NSGraphicsContext.restoreGraphicsState()
                for child in view.subviews {try visit(child)}
            }
            ctx.restoreGState()
        }
        try visit(root)
        let dest=CGImageDestinationCreateWithURL(URL(fileURLWithPath:name) as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dest,ctx.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(dest))
    }
}
