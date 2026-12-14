#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit

/// Changing a fader only remixes the current pose. This panel never owns a
/// timer and never requests new video frames, even when the demo is paused.
final class PhysicsPanel:TopView {
    private var sliders=[NSSlider]()
    private let enable=ActionButton("启用","",.toggle,hint:"开启或关闭全部物理摆动")
    private let reset=ActionButton("恢复默认","arrow.counterclockwise",.link)
    var mix=MotionMix() { didSet {refresh()} }
    var changed:((MotionMix)->Void)?

    override init(frame:NSRect) {
        super.init(frame:frame)
        enable.setAccessibilityRole(.checkBox)
        enable.onPress={ [weak self] in self?.toggle() }
        reset.onPress={ [weak self] in self?.set(MotionMix()) }
        addSubview(enable)
        addSubview(reset)
        for part in MovingPart.allCases {
            let s=NSSlider(value:100,minValue:0,maxValue:100,target:self,action:#selector(slide(_:)))
            s.tag=part.rawValue
            s.isContinuous=true
            s.controlSize = .small
            s.trackFillColor=InkColor.purple
            s.setAccessibilityLabel(part.title+"的物理强度")
            s.toolTip="只调节"+part.title+"的惯性与回摆"
            sliders.append(s)
            addSubview(s)
        }
        refresh()
    }
    required init?(coder:NSCoder) {fatalError()}
    func toggle() {
        var next=mix
        next.enabled.toggle()
        set(next)
    }
    private func set(_ value:MotionMix) {
        guard value != mix else {return}
        mix=value
        changed?(value)
    }
    private func refresh() {
        enable.state=mix.enabled ? .on:.off
        enable.setAccessibilityValue(mix.enabled ? "已开启":"已关闭")
        enable.needsDisplay=true
        for (i,s) in sliders.enumerated() {
            s.doubleValue=mix[MovingPart.allCases[i]]*100
            s.isEnabled=mix.enabled
        }
        needsDisplay=true
    }
    @objc private func slide(_ sender:NSSlider) {
        guard let part=MovingPart(rawValue:sender.tag) else {return}
        var next=mix
        next[part]=sender.doubleValue.rounded()/100
        set(next)
    }
    override func layout() {
        super.layout()
        enable.frame=CGRect(x:bounds.width-92,y:15,width:73,height:26)
        for (i,s) in sliders.enumerated() {
            s.frame=CGRect(x:109,y:66+CGFloat(i)*40,width:bounds.width-178,height:21)
        }
        reset.frame=CGRect(x:bounds.width-114,y:bounds.height-42,width:100,height:30)
    }
    override func draw(_ dirtyRect:NSRect) {
        InkColor.paper.setFill();bounds.fill()
        textLine("物理摆动",CGRect(x:19,y:13,width:152,height:29),16,.semibold)
        let line=InkColor.border
        segment(CGPoint(x:18,y:49.5),CGPoint(x:bounds.width-18,y:49.5),line)
        for (i,part) in MovingPart.allCases.enumerated() {
            let y=64+CGFloat(i)*40
            let box=CGRect(x:19,y:y,width:92,height:24)
            textLine(part.title,box,13,.medium,mix.enabled ? InkColor.ink:InkColor.muted)
            let value=String(Int((mix[part]*100).rounded()))+"%"
            textLine(value,CGRect(x:bounds.width-60,y:y,width:40,height:24),12,.semibold,
                     mix.enabled ? InkColor.purple:InkColor.muted,.right,digits:true)
        }
        let end=bounds.height-54
        segment(CGPoint(x:18,y:end),CGPoint(x:bounds.width-18,y:end),line)
        textLine("0% 可固定该部位的摆动",CGRect(x:19,y:end+13,width:204,height:27),11,.medium,InkColor.secondary)
    }
}
