#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit

/// Discrete frames. Seeking is kept separate from the camera session and
/// never causes a capture buffer to be retained or displayed.
private final class Scrubber:TopView {
    var seek:((Int)->Void)?
    var index=0 {
        didSet {
            if oldValue==index {return}
            needsDisplay=true
            setAccessibilityValue("第 \(index+1) 帧，共 \(Demo.frameCount) 帧")
        }
    }
    override var mouseDownCanMoveWindow:Bool {false}
    override func mouseDown(with event:NSEvent) { scrub(event) }
    override func mouseDragged(with event:NSEvent) { scrub(event) }
    override func resetCursorRects() { addCursorRect(bounds,cursor:.pointingHand) }
    override func accessibilityPerformIncrement() -> Bool {seek?(min(index+1,Demo.frameCount-1)); return true}
    override func accessibilityPerformDecrement() -> Bool {seek?(max(index-1,0)); return true}
    private func scrub(_ event:NSEvent) {
        let x=convert(event.locationInWindow,from:nil).x
        let t=max(0,min(1,(x-6)/max(1,bounds.width-12)))
        seek?(Int((t*CGFloat(Demo.frameCount-1)).rounded()))
    }
    override func draw(_ dirtyRect:NSRect) {
        let t=CGFloat(index)/CGFloat(Demo.frameCount-1)
        let y=bounds.midY,x=6+(bounds.width-12)*t
        segment(CGPoint(x:6,y:y),CGPoint(x:bounds.width-6,y:y),NSColor(0xdedaf0),4)
        segment(CGPoint(x:6,y:y),CGPoint(x:x,y:y),InkColor.purple,4)
        rounded(CGRect(x:x-5.25,y:y-5.25,width:10.5,height:10.5),5.25,.white,outline:InkColor.purple,line:2)
    }
}

final class Transport:TopView {
    private let track=Scrubber()
    let previous=ActionButton("","backward.end.fill",.step,hint:"上一帧  ←")
    let play=ActionButton("","pause.fill",.play,hint:"暂停  空格")
    let next=ActionButton("","forward.end.fill",.step,hint:"下一帧  →")
    var seek:((Int)->Void)? { didSet {track.seek=seek} }
    var running=true {
        didSet {
            if oldValue==running {return}
            play.glyph=running ? "pause.fill":"play.fill"
            play.toolTip=running ? "暂停  空格":"继续播放  空格"
            play.setAccessibilityLabel(play.toolTip)
        }
    }
    var index:Int {
        get { track.index }
        set {
            track.index=newValue
            setNeedsDisplay(CGRect(x:bounds.width-85,y:0,width:80,height:bounds.height))
        }
    }
    override init(frame:NSRect) {
        super.init(frame:frame)
        isHidden=true
        wantsLayer=true
        for b in [previous,play,next] {addSubview(b)}
        addSubview(track)
        track.toolTip="拖动检查任意一帧"
        track.setAccessibilityElement(true)
        track.setAccessibilityRole(.slider)
        track.setAccessibilityLabel("演示进度")
        track.setAccessibilityValue("第 1 帧，共 \(Demo.frameCount) 帧")
    }
    required init?(coder:NSCoder) {fatalError()}

    override func layout() {
        super.layout()
        previous.frame=CGRect(x:6,y:8,width:28,height:28)
        play.frame=CGRect(x:36,y:7,width:30,height:30)
        next.frame=CGRect(x:68,y:8,width:28,height:28)
        track.frame=CGRect(x:102,y:6,width:bounds.width-184,height:32)
    }
    override func draw(_ rect:NSRect) {
        rounded(bounds.insetBy(dx:0.5,dy:0.5),22,NSColor(0xfcfbff,0.94),outline:NSColor(0xffffff,0.83))
        textLine(String(format:"%03d / %d",index+1,Demo.frameCount),
                 CGRect(x:bounds.width-81,y:0,width:68,height:bounds.height),11,.semibold,
                 NSColor(0x595176),.center,digits:true)
    }
}
