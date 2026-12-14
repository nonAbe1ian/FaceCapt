#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit
import ImageIO

/// Retain native slider hit testing, keyboard input and accessibility.
/// Draw the same purple track for both the popover and the offscreen proof.
private final class MoodSlider:NSSlider {
    override func draw(_ dirtyRect:NSRect) {
        let inset:CGFloat=10
        let d=CGRect(x:inset,y:bounds.midY-2.5,width:bounds.width-2*inset,height:5)
        let level=CGFloat((doubleValue-minValue)/(maxValue-minValue))
        let x=d.minX+level*d.width
        rounded(d,2.5,InkColor.border)
        if x>d.minX {rounded(CGRect(x:d.minX,y:d.minY,width:x-d.minX,height:5),2.5,InkColor.purple)}
        rounded(CGRect(x:x-8,y:bounds.midY-8,width:16,height:16),8,InkColor.purple)
        rounded(CGRect(x:x-4,y:bounds.midY-4,width:8,height:8),4,.white)
    }
}

private final class MoodChoice:ActionButton {
    var preview:CGImage?
    override func draw(_ dirtyRect:NSRect) {
        guard let preview else {super.draw(dirtyRect);return}
        let selected=kind == .primary
        let area=bounds.insetBy(dx:1,dy:1)
        let shape=NSBezierPath(roundedRect:area,xRadius:11,yRadius:11)
        let c=NSGraphicsContext.current!.cgContext
        c.saveGState()
        shape.addClip()
        (selected ? InkColor.purple:(hovering ? InkColor.pale:InkColor.field)).setFill()
        area.fill()
        let h=area.height-27
        c.translateBy(x:area.minX,y:area.minY+h);c.scaleBy(x:1,y:-1)
        c.interpolationQuality = .high
        c.draw(preview,in:CGRect(x:0,y:0,width:area.width,height:h))
        c.restoreGState()
        (selected || hovering ? InkColor.purple:InkColor.border).setStroke()
        shape.lineWidth=selected ? 2:0.85;shape.stroke()
        textLine(title,CGRect(x:9,y:bounds.height-28,width:52,height:26),12.5,.semibold,
                 selected ? .white:InkColor.ink,.left)
        textLine("⌘"+String(tag),CGRect(x:bounds.width-40,y:bounds.height-28,width:29,height:26),
                 11,.medium,selected ? .white:InkColor.secondary,.right,digits:true)
    }
}
final class MoodPanel:TopView {
    var previewFile:URL?
    private var loaded=false
    private(set) var motion=MoodMotion()
    var changed:((Bool)->Void)?
    var sensitivityChanged:((Double)->Void)?
    private(set) var sensitivity=1.0
    let reset=ActionButton("取消预设","arrow.counterclockwise",.link,hint:"面捕时恢复自动跟随 · ⌘0")
    private let amount=MoodSlider(value:100,minValue:0,maxValue:100,target:nil,action:nil)
    private(set) var items=[ActionButton]()
    override init(frame:NSRect) {
        super.init(frame:frame)
        for m in Mood.allCases.dropFirst() {
            let b=MoodChoice(m.title,"",.secondary,hint:m.title+" · ⌘"+String(m.rawValue))
            b.tag=m.rawValue
            b.onPress={ [weak self] in self?.choose(m) }
            addSubview(b);items.append(b)
        }
        addSubview(reset);addSubview(amount)
        reset.onPress={ [weak self] in
            guard let self else {return}
            if self.motion.selected == .natural {
                self.setSensitivity(1)
                self.sensitivityChanged?(1)
                self.changed?(false)
            } else {self.choose(.natural)}
        }
        amount.target=self;amount.action=#selector(resizeEffect)
        amount.isContinuous=true
        amount.trackFillColor=InkColor.purple
        configureSlider()
    }
    required init?(coder:NSCoder) {fatalError()}
    func setSensitivity(_ value:Double) {
        sensitivity=value.isFinite ? max(0.50,min(1.80,value)):1
        if motion.selected == .natural {configureSlider()}
    }
    private func configureSlider() {
        let follow=motion.selected == .natural
        amount.minValue=follow ? 50:0
        amount.maxValue=follow ? 180:100
        amount.doubleValue=(follow ? sensitivity:motion.strength)*100
        amount.setAccessibilityLabel(follow ? "跟随灵敏度":"预设强度")
        amount.needsDisplay=true
        reset.title=follow ? "默认灵敏度":"取消预设"
        reset.setAccessibilityLabel(reset.title)
        reset.toolTip=follow ? "重置为 100%":"取消预设，恢复跟随 · ⌘0"
        reset.needsDisplay=true;needsDisplay=true
    }
    func choose(_ selection:Mood) {
        let mood=selection==motion.selected ? Mood.natural:selection
        motion.select(mood,now:CACurrentMediaTime())
        configureSlider()
        for (i,b) in items.enumerated() {b.kind=mood.rawValue==i+1 ? .primary:.secondary}
        needsDisplay=true
        changed?(true)
    }
    @objc private func resizeEffect() {
        if motion.selected == .natural {
            sensitivity=amount.doubleValue.rounded()/100
            sensitivityChanged?(sensitivity)
        } else {motion.strength=amount.doubleValue/100}
        amount.needsDisplay=true
        needsDisplay=true;changed?(false)
    }
    func loadPreviews() {
        guard !loaded,let url=previewFile,
              let src=CGImageSourceCreateWithURL(url as CFURL,nil),
              let sheet=CGImageSourceCreateImageAtIndex(src,0,nil) else {return}
        for (i,b) in items.enumerated() {
            let crop=CGRect(x:i%3*216,y:i/3*132,width:216,height:132)
            (b as? MoodChoice)?.preview=sheet.cropping(to:crop)
            b.needsDisplay=true
        }
        loaded=true
    }
    override func layout() {
        super.layout()
        let w=bounds.width
        reset.frame=CGRect(x:w-126,y:12,width:108,height:34)
        let dx=(w-32)/3
        for (i,b) in items.enumerated() {
            b.frame=CGRect(x:20+CGFloat(i%3)*dx,y:56+CGFloat(i/3)*99,width:dx-8,height:90)
        }
        amount.frame=CGRect(x:17,y:390,width:w-34,height:25)
    }
    override func draw(_ dirtyRect:NSRect) {
        InkColor.paper.setFill();bounds.fill()
        let w=bounds.width
        textLine(motion.selected == .natural ? "表情跟随":"表情预设",CGRect(x:20,y:12,width:130,height:34),17,.semibold)
        textLine(motion.selected == .natural ? "跟随灵敏度":"预设强度",CGRect(x:20,y:360,width:85,height:25),13,.semibold)
        textLine(String(Int(amount.doubleValue.rounded()))+"%",CGRect(x:w-94,y:360,width:74,height:25),13,.medium,
                 InkColor.purple,.right,digits:true)
        textLine(motion.selected == .natural ? "面捕时调节眉眼和嘴角。张口与眨眼幅度不变。":"预设已叠加，口型跟随说话。按 ⌘0 恢复跟随。",CGRect(x:20,y:425,width:w-40,height:24),12,.medium,InkColor.secondary)
    }
}
