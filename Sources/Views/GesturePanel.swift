#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit

final class GestureBadge:ActionButton {
    private var active=false
    private let moodButton:Bool
    var compact=false {didSet {needsDisplay=true}}
    init(mood:Bool=false) {
        moodButton=mood
        super.init(mood ? "表情":"手势",mood ? "face.smiling":"hand.raised",.stage,hint:mood ? "表情 · ⌘E":"手势与手臂 · ⌘G")
    }
    func mark(_ on:Bool) {if active != on {active=on;needsDisplay=true}}
    required init?(coder:NSCoder) {fatalError()}
    func update(_ pose:Pose) {
        let next=pose.handSignL != .relaxed || pose.handSignR != .relaxed
        if active != next { active=next;needsDisplay=true }
    }
    override func draw(_ dirtyRect:NSRect) {
        let fg=active ? InkColor.purple:NSColor(0x505679)
        rounded(bounds.insetBy(dx:0.5,dy:0.5),11,NSColor(0xffffff,hovering ? 0.97:0.81),
                outline:active ? NSColor(0xc7bcfe):NSColor(0xffffff,0.85))
        let icon=moodButton ? (active ? "face.smiling.fill":"face.smiling"):(active ? "hand.raised.fill":"hand.raised")
        symbol(icon,CGPoint(x:compact ? bounds.midX:18,y:bounds.midY),14,fg)
        if compact {return}
        textLine(title,CGRect(x:29,y:0,width:bounds.width-36,height:bounds.height),12,.semibold,fg,.center)
    }
}

/// The override is session-only. It can preview a cel without camera access.
final class GesturePanel:TopView {
    let toggle=ActionButton("自动识别","",.toggle)
    let reset=ActionButton("取消固定","",.link)
    let follow=ActionButton("单臂跟随掌心","",.toggle)
    let badges=[ActionButton("画面左侧","",.selectedTab),ActionButton("画面右侧","",.tab)]
    let choices=[HandSign.peace,.tinyHeart,.palm,.heart]
    private(set) var buttons=[ActionButton]()
    private(set) var enabled=true
    private(set) var manual:HandSign?
    private var atLeft=true
    private var label="双手放下"
    var diagnostic=HandDiagnostics() {didSet {if window?.isVisible==true {needsDisplay=true}}}
    var changed:(()->Void)?
    private(set) var following=true
    var live=false {didSet {needsDisplay=true}}
    var binding:HandBinding? {
        guard enabled,following,let manual else {return nil}
        return HandBinding(imageLeft:atLeft,sign:manual)
    }
    var isAutomatic:Bool {enabled && (manual==nil || binding != nil)}
    var isStatic:Bool {manual != nil && binding==nil}

    override init(frame:NSRect) {
        super.init(frame:frame)
        enabled=(UserDefaults.standard.object(forKey:"handGestures") as? Bool) ?? true
        for badge in badges {addSubview(badge)}
        addSubview(toggle);addSubview(reset);addSubview(follow)
        follow.onPress={ [weak self] in
            guard let self else {return}
            if !self.enabled { self.enabled=true;self.following=true }
            else {self.following.toggle()}
            UserDefaults.standard.set(self.enabled,forKey:"handGestures")
            self.refresh()
        }
        toggle.onPress={ [weak self] in
            guard let self else {return}
            self.enabled.toggle();self.manual=nil
            UserDefaults.standard.set(self.enabled,forKey:"handGestures")
            self.refresh()
        }
        for (i,item) in badges.enumerated() {
            item.onPress={ [weak self] in self?.atLeft=i==0;self?.refresh() }
        }
        for choice in choices {
            let button=ActionButton(choice.title)
            button.onPress={ [weak self] in self?.preview(choice) }
            addSubview(button);buttons.append(button)
        }
        reset.onPress={ [weak self] in self?.preview(nil) }
        refresh()
    }
    required init?(coder:NSCoder) {fatalError()}
    func preview(_ choice:HandSign?) {manual=manual == choice ? nil:choice;refresh()}
    func clear() {
        if manual != nil {manual=nil;refresh(false)}
        show(Pose())
    }
    private func refresh(_ notify:Bool=true) {
        toggle.state=enabled ? .on:.off
        toggle.needsDisplay=true
        follow.state=enabled && following ? .on:.off
        follow.needsDisplay=true
        reset.isEnabled=manual != nil
        for (i,b) in badges.enumerated() {b.kind=(i==0)==atLeft ? .selectedTab:.tab}
        for (i,b) in buttons.enumerated() {b.kind=manual==choices[i] ? .primary:.secondary}
        needsDisplay=true
        if notify {changed?()}
    }
    func apply(_ raw:Pose,live:Bool) -> Pose {
        var pose=raw
        if let manual, !live || binding==nil {
            pose.setHands(right:atLeft ? manual:.relaxed,left:atLeft ? .relaxed:manual)
        } else if live && !enabled {pose.lowerHands()}
        return pose
    }
    func show(_ pose:Pose) {
        let a=pose.handSignR,b=pose.handSignL
        let text:String
        if a == .heart {text="双手比心"}
        else if a == .relaxed && b == .relaxed {text="双手放下"}
        else {
            text=[a == .relaxed ? nil:"左侧 "+a.title,b == .relaxed ? nil:"右侧 "+b.title]
                .compactMap{$0}.joined(separator:"   ·   ")
        }
        if text != label {label=text;needsDisplay=true}
    }
    override func layout() {
        super.layout()
        let w=bounds.width
        toggle.frame=CGRect(x:w-143,y:14,width:123,height:33)
        reset.frame=CGRect(x:w-104,y:137,width:88,height:31)
        follow.frame=CGRect(x:w-178,y:317,width:158,height:31)
        for (i,b) in badges.enumerated() {
            let s=(w-46)/2
            b.frame=CGRect(x:23+CGFloat(i)*s,y:178,width:s,height:30)
        }
        let step=(w-32)/2
        for (i,b) in buttons.enumerated() {
            b.frame=CGRect(x:20+CGFloat(i%2)*step,y:224+CGFloat(i/2)*48,width:step-8,height:40)
        }
    }
    override func draw(_ dirtyRect:NSRect) {
        InkColor.paper.setFill();bounds.fill()
        let w=bounds.width-40
        textLine("手势与手臂",CGRect(x:20,y:14,width:160,height:32),17,.semibold)
        rounded(CGRect(x:20,y:58,width:w,height:65),12,InkColor.pale)
        let status:String
        let state=diagnostic.summary(pose:Pose()).components(separatedBy:"  ·").first!
        if live,let binding {
            status=(binding.imageLeft ? "左臂跟随":"右臂跟随")+"  ·  "+state
        } else if manual != nil {status="手动预览"}
        else {status=diagnostic.state == .off ? "当前动作":state}
        textLine(status,CGRect(x:34,y:63,width:w-30,height:23),11,.medium,InkColor.purple)
        textLine(label,CGRect(x:34,y:85,width:w-24,height:28),14,.semibold)
        textLine(live && enabled && following ? "固定手型":"手势预览",CGRect(x:20,y:137,width:156,height:30),13,.semibold)
        rounded(CGRect(x:20,y:175,width:w,height:36),10,InkColor.field)
        textLine("面捕时",CGRect(x:20,y:317,width:87,height:31),12,.medium)
        let note:String
        if manual == .heart {note="双手比心保持固定。取消固定后恢复自动动作。"}
        else if !enabled {note="自动识别已关闭，仍可手动预览。"}
        else if !following {note="手动预览会同步到会议。取消固定后恢复自动动作。"}
        else if manual==nil {note="选一侧和单手手型后，掌心可带动这条手臂。"}
        else if !live {note="启动面捕后举手，选中的手臂会跟着掌心移动。"}
        else {note="手型已锁定，移动掌心即可。移出画面后放下。"}
        textLine(note,CGRect(x:20,y:351,width:w,height:24),11.5,.regular,InkColor.secondary)
    }
}
