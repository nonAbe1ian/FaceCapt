#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit

private final class Meters:TopView {
    var pose=Pose()
    var enabled=false
    override func draw(_ dirtyRect:NSRect) {
        let w=floor((bounds.width-24)/2), h=bounds.height/2
        let axes:[Axis]=[.eyeL,.eyeR,.open,.form]
        for i in 0..<4 {
            let signed=axes[i] == .form
            let value=enabled ? (signed ? pose.cornerLift:max(0,min(1,pose[axes[i]]))):0
            let level=Int((abs(value)*100).rounded())
            let reading=level<4 ? "平直":(value>0 ? "上扬 ":"下撇 ")+String(level)+"%"
            let x=CGFloat(i%2)*(w+24), y=CGFloat(i/2)*h
            textLine(["左眼","右眼","张口","嘴角"][i],CGRect(x:x,y:y,width:w*0.38,height:20),12,.medium,InkColor.secondary)
            textLine(enabled ? (signed ? reading:"\(level)%"):"—",
                     CGRect(x:x+w*0.36,y:y,width:w*0.64,height:20),
                     12,.semibold,enabled ? InkColor.ink:InkColor.muted,.right,digits:true)
            let track=CGRect(x:x,y:round(y+25),width:w,height:5)
            rounded(track,2.5,NSColor(0xebeaf4))
            if signed {
                let size=w*CGFloat(abs(value))*0.5
                if level>=4 {
                    rounded(CGRect(x:track.midX-(value<0 ? size:0),y:track.minY,width:size,height:5),
                            min(2.5,size*0.5),NSColor(value<0 ? 0x8974ed:0xe775ab))
                }
                rounded(CGRect(x:track.midX-1,y:track.minY-1.5,width:2,height:8),1,InkColor.muted)
            } else if value>0 {
                rounded(CGRect(x:x,y:track.minY,width:max(5,w*value),height:5),2.5,NSColor(i==2 ? 0xe775ab:0x8974ed))
            }
        }
    }
}

private struct PanelLayout {
    let top,cardY,exprY,metersY,dividerY,cameraLabel,cameraY,rateLabel,tabsY,primaryY,foot:CGFloat
    init(_ height:CGFloat) {
        let h=min(height,878), pad=floor((height-h)/2)
        let dense=round(8*max(0,min(1,(736-h)/86)))
        top=pad+33-dense
        cardY=top+46
        foot=pad+h-40+dense*0.5
        primaryY=foot-59+dense*0.5
        tabsY=primaryY-60+dense*0.5
        rateLabel=tabsY-29+dense*0.25
        cameraY=rateLabel-56+dense*0.5
        cameraLabel=cameraY-32+dense*0.5
        dividerY=cameraLabel-14+dense*0.5
        metersY=dividerY-101+dense
        exprY=metersY-35+dense*0.5
    }
}

/// Fixed control sizes, variable room for the live wireframe and the character.
final class Inspector: TopView {
    let trace=SkeletonView()
    private let meters=Meters()
    let picker=ActionButton("查找摄像头…","video",.picker,hint:"选择内置或外接摄像头")
    let primary=ActionButton("启动面捕","video.fill",.primary)
    let demo=ActionButton("演示","play.fill",.secondary,hint:"演示动作，不使用摄像头")
    let calibrate=ActionButton("重新校准","scope",.link,hint:"自然平视镜头后重新校准")
    let mirror=ActionButton("镜像","",.toggle,hint:"同时镜像角色与骨架")
    let settings=ActionButton("前往设置","arrow.up.right",.link,hint:"打开摄像头隐私设置")
    private let options=Rate.allCases.map { r in
        ActionButton(r.label+"  "+String(r.rawValue),"",.tab,hint:"\(r.label)，每秒 \(r.rawValue) 帧")
    }
    var mood:Mood = .natural { didSet {needsDisplay=true} }
    var selectRate:((Rate)->Void)?
    var mode:Activity = .idle { didSet { updateStatus() } }
    var rate:Rate = .balanced { didSet { updateRate() } }
    var cameras=[Lens]()
    var selectedLens:Lens? {
        didSet {
            picker.title=selectedLens?.name ?? "未发现摄像头"
            picker.setAccessibilityValue(picker.title)
            picker.needsDisplay=true
            primary.isEnabled=selectedLens != nil || mode.capturing
        }
    }
    var mirrored:Bool=true {
        didSet {
            mirror.state=mirrored ? .on:.off
            mirror.setAccessibilityValue(mirrored ? "已开启":"已关闭")
            mirror.needsDisplay=true
        }
    }
    override var isOpaque:Bool {true}

    override init(frame:NSRect) {
        super.init(frame:frame)
        wantsLayer=true
        layer?.backgroundColor=InkColor.paper.cgColor
        for view in [trace,meters,picker,primary,demo,calibrate,mirror,settings] as [NSView] {
            addSubview(view)
        }
        mirror.state = .on
        mirror.setAccessibilityRole(.checkBox)
        settings.isHidden=true
        trace.setAccessibilityElement(true)
        trace.setAccessibilityLabel("面部与手部关键点骨架")
        for (i,button) in options.enumerated() {
            addSubview(button)
            button.onPress={ [weak self] in self?.selectRate?(Rate.allCases[i]) }
        }
        updateRate(); updateStatus()
    }
    required init?(coder:NSCoder) { fatalError() }

    private func updateRate() {
        for (i,b) in options.enumerated() {
            let selected = Rate.allCases[i]==rate
            b.kind=selected ? .selectedTab:.tab
            b.setAccessibilityValue(selected ? "已选择":"未选择")
        }
    }
    private func updateStatus() {
        trace.mode=mode; trace.needsDisplay=true
        if !mode.capturing {trace.hands=HandDiagnostics()}
        trace.setAccessibilityValue(mode.hint.isEmpty ? mode.caption:mode.hint)
        let active=mode.capturing, preview=mode == .demo
        primary.kind=active ? .danger:.primary
        primary.glyph=active ? "stop.fill":"video.fill"
        primary.title=active ? "停止面捕":"启动面捕"
        primary.setAccessibilityLabel(primary.title)
        primary.isEnabled=selectedLens != nil || active
        demo.glyph=preview ? "stop.fill":"play.fill"
        demo.title=preview ? "结束":"演示"
        demo.setAccessibilityLabel(preview ? "结束演示":"演示动作，不使用摄像头")
        demo.toolTip=preview ? "结束演示":(active ? "停止面捕并演示动作":"演示动作，不使用摄像头")
        let denial = mode == .error(TrackingError.access.localizedDescription)
        settings.isHidden = !denial
        calibrate.isHidden=denial
        calibrate.isEnabled=mode == .tracking
        if !active && !preview {
            update(pose:Pose(),dots:[],fps:0,ms:0)
        }
        needsDisplay=true
    }

    func update(pose:Pose,dots:[SIMD2<Float>],fps:Int,ms:Double) {
        trace.pose=pose; trace.dots=dots; trace.fps=fps; trace.ms=ms
        trace.needsDisplay=true
        meters.pose=pose; meters.enabled=(mode == .tracking && dots.count==478 || mode == .demo)
        meters.needsDisplay=true
    }

    override func layout() {
        super.layout()
        let l=PanelLayout(bounds.height)
        let x:CGFloat=25,w=bounds.width-2*x
        trace.frame=CGRect(x:x,y:l.cardY,width:w,height:l.exprY-15-l.cardY).integral
        meters.frame=CGRect(x:x,y:l.metersY,width:w,height:l.dividerY-l.metersY-5).integral
        calibrate.frame=CGRect(x:x+w-91,y:l.exprY-2,width:96,height:26).integral
        settings.frame=calibrate.frame
        mirror.frame=CGRect(x:x+w-71,y:l.cameraLabel-2,width:72,height:26).integral
        picker.frame=CGRect(x:x,y:l.cameraY,width:w,height:40).integral
        let tabWidth=(w-6)/3
        for (i,b) in options.enumerated() {
            b.frame=CGRect(x:x+3+tabWidth*CGFloat(i),y:l.tabsY+3,width:tabWidth,height:32).integral
        }
        primary.frame=CGRect(x:x,y:l.primaryY,width:w-101,height:45).integral
        demo.frame=CGRect(x:x+w-91,y:l.primaryY,width:91,height:45).integral
    }

    override func draw(_ dirtyRect:NSRect) {
        let x:CGFloat=25,w=bounds.width-2*x
        let l=PanelLayout(bounds.height)
        InkColor.paper.setFill(); bounds.fill()
        segment(CGPoint(x:0.5,y:0),CGPoint(x:0.5,y:bounds.height),InkColor.border)
        textLine("面部与手势",CGRect(x:x,y:l.top,width:160,height:30),22,.bold)
        let color:NSColor
        switch mode {
        case .demo: color=InkColor.purple
        case .tracking: color=InkColor.green
        case .error: color=InkColor.red
        default: color=InkColor.secondary
        }
        let status=mode.caption, width=CGFloat(status.count)*12+34
        let chip=CGRect(x:x+w-width,y:l.top+3,width:width,height:24)
        rounded(chip,12,color.withAlphaComponent(0.10))
        rounded(CGRect(x:chip.minX+11,y:chip.midY-3,width:6,height:6),3,color)
        textLine(status,CGRect(x:chip.minX+22,y:chip.minY,width:width-28,height:chip.height),12,.medium,color)
        let manual=mood != .natural
        let caption=manual ? "手动 · "+mood.title:(mode.capturing ? "表情跟随":"表情参数")
        textLine(caption,CGRect(x:x,y:l.exprY,width:w-100,height:23),15,.semibold,manual ? InkColor.purple:InkColor.ink)
        segment(CGPoint(x:x,y:l.dividerY+0.5),CGPoint(x:x+w,y:l.dividerY+0.5),InkColor.border)
        textLine("摄像头",CGRect(x:x,y:l.cameraLabel,width:107,height:22),14,.semibold)
        textLine("采集帧率",CGRect(x:x,y:l.rateLabel,width:103,height:22),14,.semibold)
        textLine("FPS",CGRect(x:x+w-44,y:l.rateLabel,width:44,height:22),11,.medium,InkColor.muted,.right)
        rounded(CGRect(x:x,y:l.tabsY,width:w,height:38),10,InkColor.field)
        symbol("lock.shield",CGPoint(x:bounds.midX-97,y:l.foot+9),11,InkColor.secondary)
        textLine("仅在本机处理，不显示或保存画面",CGRect(x:x+14,y:l.foot-1,width:w-10,height:20),
                 11,.regular,InkColor.secondary,.center)
    }
}
