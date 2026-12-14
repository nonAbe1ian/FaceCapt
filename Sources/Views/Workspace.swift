#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit

private final class Brand:TopView {
    override var mouseDownCanMoveWindow:Bool {true}
    override func draw(_ dirtyRect:NSRect) {
        let c=NSGraphicsContext.current!.cgContext
        let ink=NSColor(0x48436d)
        StageArt.star(c,CGPoint(x:10,y:16),11,InkColor.purple.cgColor)
        StageArt.star(c,CGPoint(x:18,y:9),5,NSColor(0xcb69ab).cgColor)
        textLine("FaceCapt",CGRect(x:29,y:0,width:104,height:32),16,.bold,ink,.left,spacing:-0.45)
    }
}

final class Workspace: TopView {
    let sky=Sky()
    let portrait:Portrait
    let controls=Inspector()
    let signature=Signature()
    let transport=Transport()
    let settings=PhysicsPanel(frame:CGRect(x:0,y:0,width:322,height:353))
    let models=ActionButton("模型","cube",.secondary,hint:"切换模型或导入 Live2D · ⌘O")
    let motion=ActionButton("","slider.horizontal.3",.stage,hint:"调节物理摆动 · ⌘P")
    let moods=MoodPanel(frame:CGRect(x:0,y:0,width:364,height:466))
    let expression=GestureBadge(mood:true)
    private let moodPopover=NSPopover()
    let hands=GestureBadge()
    let gestures=GesturePanel(frame:CGRect(x:0,y:0,width:336,height:390))
    private let gesturePopover=NSPopover()
    let output=OutputBadge()
    let meeting=MeetingPanel(frame:CGRect(x:0,y:0,width:330,height:301))
    private let meetingPopover=NSPopover()
    private let popover=NSPopover()
    var framingChanged:(()->Void)?
    var demoVisible=false { didSet { transport.isHidden=isolated || !demoVisible } }
    var isolationChanged:(()->Void)?
    private let brand=Brand()
    let zoom=ActionButton("","plus.magnifyingglass",.stage,hint:"切换近景")
    let sidebar=ActionButton("","sidebar.trailing",.stage,hint:"收起或显示控制面板")
    var isolated=false {
        didSet {
            controls.isHidden=isolated; brand.isHidden=isolated; signature.isHidden=isolated
            transport.isHidden=isolated || !demoVisible
            isolationChanged?()
            sidebar.glyph=isolated ? "sidebar.right":"sidebar.trailing"
            needsLayout=true
        }
    }

    init(renderer:MetalRenderer) {
        portrait=Portrait(renderer)
        super.init(frame:CGRect(x:0,y:0,width:1040,height:736))
        wantsLayer=true
        for view in [sky,portrait,signature,brand,models,expression,hands,output,motion,zoom,sidebar,controls,transport] as [NSView] { addSubview(view) }
        motion.onPress={ [weak self] in self?.showPhysics() }
        let vc=NSViewController()
        vc.view=settings
        popover.contentViewController=vc
        popover.contentSize=settings.bounds.size
        popover.behavior = .transient
        let settingsVC=NSViewController()
        settingsVC.view=meeting
        meetingPopover.contentViewController=settingsVC
        meetingPopover.contentSize=meeting.bounds.size
        meetingPopover.behavior = .transient
        let handVC=NSViewController()
        handVC.view=gestures
        gesturePopover.contentViewController=handVC
        gesturePopover.contentSize=gestures.bounds.size
        gesturePopover.behavior = .transient
        let moodVC=NSViewController()
        moodVC.view=moods;moodPopover.contentViewController=moodVC
        moodPopover.contentSize=moods.bounds.size;moodPopover.behavior = .transient
        expression.onPress={ [weak self] in self?.showMoods() }
        hands.onPress={ [weak self] in self?.showHands() }
        zoom.onPress={ [weak self] in self?.toggleZoom() }
        sidebar.onPress={ [weak self] in self?.isolated.toggle() }
    }
    required init?(coder:NSCoder) { fatalError() }
    override var mouseDownCanMoveWindow:Bool {true}
    func showPhysics() {
        if popover.isShown {popover.close();return}
        meetingPopover.close();gesturePopover.close();moodPopover.close()
        popover.show(relativeTo:motion.bounds,of:motion,preferredEdge:.maxY)
    }
    func showMeeting() {
        if meetingPopover.isShown {meetingPopover.close();return}
        popover.close();gesturePopover.close();moodPopover.close()
        meetingPopover.show(relativeTo:output.bounds,of:output,preferredEdge:.maxY)
    }

    func showHands() {
        if gesturePopover.isShown {gesturePopover.close();return}
        popover.close();meetingPopover.close();moodPopover.close()
        gesturePopover.show(relativeTo:hands.bounds,of:hands,preferredEdge:.maxY)
    }
    func showMoods() {
        if moodPopover.isShown {moodPopover.close();return}
        popover.close();meetingPopover.close();gesturePopover.close()
        moods.loadPreviews()
        moodPopover.show(relativeTo:expression.bounds,of:expression,preferredEdge:.maxY)
    }
    func toggleZoom() {
        let normal=portrait.zoom>1
        portrait.zoom=normal ? 1:1.39
        framingChanged?()
        zoom.glyph=normal ? "plus.magnifyingglass":"minus.magnifyingglass"
    }

    override func layout() {
        super.layout()
        let panel=min(390,max(344,round(bounds.width*0.348)))
        let w=bounds.width-(isolated ? 0:panel),h=bounds.height
        sky.frame=CGRect(x:0,y:0,width:w,height:h)
        portrait.frame=sky.frame
        signature.frame=CGRect(x:0,y:h-140,width:w,height:140)
        let length=min(398,max(270,w-256))
        transport.frame=CGRect(x:w-23-length,y:h-71,width:length,height:44)
        brand.frame=CGRect(x:28,y:39,width:125,height:32)
        let compact=w<658,span:CGFloat=compact ? 44:80
        models.frame=CGRect(x:w-265-span*2-74,y:27,width:65,height:35)
        brand.isHidden=isolated || w<580
        hands.compact=compact;expression.compact=compact
        hands.frame=CGRect(x:w-265-span,y:27,width:span-9,height:35)
        expression.frame=CGRect(x:w-265-span*2,y:27,width:span-9,height:35)
        output.frame=CGRect(x:w-265,y:27,width:110,height:35)
        motion.frame=CGRect(x:w-146,y:27,width:35,height:35)
        zoom.frame=CGRect(x:w-102,y:27,width:35,height:35)
        sidebar.frame=CGRect(x:w-58,y:27,width:35,height:35)
        controls.frame=CGRect(x:w,y:0,width:panel,height:h)
    }
}
