#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit

extension NSColor {
    convenience init(_ rgb:Int, _ alpha:Double=1) {
        self.init(srgbRed:CGFloat((rgb>>16)&255)/255,green:CGFloat((rgb>>8)&255)/255,
                  blue:CGFloat(rgb&255)/255,alpha:alpha)
    }
}

enum InkColor {
    static let paper=NSColor(0xfdfdff)
    static let ink=NSColor(0x27283e)
    static let secondary=NSColor(0x666b84)
    static let muted=NSColor(0x84889f)
    static let border=NSColor(0xe5e5f0)
    static let field=NSColor(0xf2f2f9)
    static let purple=NSColor(0x6e57d9)
    static let pale=NSColor(0xeeeaff)
    static let red=NSColor(0xb54161)
    static let green=NSColor(0x187765)
}

class TopView:NSView {
    override var isFlipped:Bool { true }
}

func rounded(_ box:CGRect, _ r:CGFloat,_ color:NSColor, outline:NSColor?=nil, line:CGFloat=1) {
    let path=NSBezierPath(roundedRect:box,xRadius:r,yRadius:r)
    color.setFill()
    path.fill()
    if let outline { outline.setStroke(); path.lineWidth=line; path.stroke() }
}

func segment(_ a:CGPoint,_ b:CGPoint,_ color:NSColor,_ width:CGFloat=1) {
    color.setStroke()
    let path=NSBezierPath()
    path.move(to:a); path.line(to:b); path.lineWidth=width
    path.lineCapStyle = .round; path.stroke()
}

func typeface(_ size:CGFloat, _ weight:NSFont.Weight = .regular, digits:Bool=false) -> NSFont {
    if digits { return .monospacedDigitSystemFont(ofSize:size,weight:weight) }
    return .systemFont(ofSize:size,weight:weight)
}

func textLine(_ text:String,_ box:CGRect, _ size:CGFloat, _ weight:NSFont.Weight = .regular,
              _ color:NSColor=InkColor.ink, _ align:NSTextAlignment = .left,
              digits:Bool=false, spacing:CGFloat=0) {
    let style=NSMutableParagraphStyle()
    style.alignment=align; style.lineBreakMode = .byTruncatingTail
    let f=typeface(size,weight,digits:digits)
    let attrs:[NSAttributedString.Key:Any]=[.font:f,.foregroundColor:color,.kern:spacing,.paragraphStyle:style]
    let height=ceil((text as NSString).size(withAttributes:attrs).height)
    let at=CGRect(x:box.minX,y:round(box.midY-height/2),width:box.width,height:height+1)
    (text as NSString).draw(in:at,withAttributes:attrs)
}

func symbol(_ name:String,_ center:CGPoint,_ size:CGFloat,_ color:NSColor,_ weight:NSFont.Weight = .medium) {
    let config=NSImage.SymbolConfiguration(pointSize:size,weight:weight)
        .applying(.init(paletteColors:[color]))
    guard let img=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(config) else {return}
    let box=CGRect(x:round(center.x-img.size.width/2),y:round(center.y-img.size.height/2),
                   width:img.size.width,height:img.size.height)
    img.draw(in:box,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
}

class ActionButton:NSButton {
    enum Appearance { case primary, danger, secondary, link, picker, tab, selectedTab, stage, toggle, step, play }
    var kind:Appearance { didSet {needsDisplay=true} }
    var glyph:String { didSet {needsDisplay=true} }
    var onPress:(()->Void)?
    var hovering=false
    private var area:NSTrackingArea?
    override var isFlipped:Bool {true}
    override var allowsVibrancy:Bool {false}

    init(_ caption:String, _ glyph:String="",_ kind:Appearance = .secondary, hint:String?=nil) {
        self.kind=kind; self.glyph=glyph
        super.init(frame:.zero)
        isBordered=false; bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        target=self; action=#selector(pressed)
        setAccessibilityLabel(hint ?? caption)
        title=caption
        toolTip=hint
        focusRingType = .exterior
    }
    required init?(coder:NSCoder) { fatalError() }
    @objc private func pressed() { onPress?() }
    override func updateTrackingAreas() {
        if let area { removeTrackingArea(area) }
        let t=NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.activeInKeyWindow,.inVisibleRect],owner:self)
        addTrackingArea(t); area=t
        super.updateTrackingAreas()
    }
    override func mouseEntered(with event:NSEvent) { hovering=true; needsDisplay=true }
    override func mouseExited(with event:NSEvent) { hovering=false; needsDisplay=true }
    override func resetCursorRects() {
        if isEnabled {addCursorRect(bounds,cursor:.pointingHand)}
    }

    override func draw(_ dirtyRect:NSRect) {
        let box=bounds.insetBy(dx:0.5,dy:0.5)
        let active=hovering && isEnabled
        var fg=InkColor.ink, size:CGFloat=13, fontWeight:NSFont.Weight = .semibold
        switch kind {
        case .primary:
            let gradient=NSGradient(starting:NSColor(active ? 0x7a69f4:0x7664ea),ending:NSColor(active ? 0x7150e1:0x634acc))!
            gradient.draw(in:NSBezierPath(roundedRect:box,xRadius:12,yRadius:12),angle:20)
            fg = .white; size=14
        case .danger:
            rounded(box,12,NSColor(active ? 0xfadce5:0xfce7ef),outline:NSColor(0xf6d4e1))
            fg=InkColor.red; size=14
        case .secondary:
            rounded(box,12,active ? InkColor.pale:InkColor.field,outline:InkColor.border)
            fg=InkColor.purple
        case .link:
            if active { rounded(box,7,InkColor.pale) }
            fg=InkColor.purple; size=12; fontWeight = .medium
        case .picker:
            rounded(box,10,active ? NSColor(0xefeefa):NSColor(0xf7f7fc),outline:InkColor.border)
            symbol(glyph,CGPoint(x:21,y:box.midY),14,InkColor.secondary)
            textLine(title,CGRect(x:39,y:0,width:box.width-70,height:bounds.height),13,.medium,
                     isEnabled ? InkColor.ink:InkColor.muted)
            symbol("chevron.up.chevron.down",CGPoint(x:box.maxX-18,y:box.midY),10,InkColor.secondary,.semibold)
            return
        case .tab,.selectedTab:
            if kind == .selectedTab {
                rounded(box,8,.white,outline:NSColor(0xe0dff1))
            } else if active { rounded(box,8,NSColor(0xeae9fa)) }
            fg=kind == .tab ? InkColor.secondary:InkColor.purple
            size=12; fontWeight=kind == .tab ? .medium:.semibold
        case .stage:
            rounded(box,11,NSColor.white.withAlphaComponent(active ? 0.94:0.67),outline:NSColor(0xffffff,0.81))
            symbol(glyph,CGPoint(x:bounds.midX,y:bounds.midY),14,NSColor(0x505679),.semibold)
            return
        case .step,.play:
            let main=kind == .play
            if main || active || isHighlighted {
                rounded(box,box.height/2,main ? (active ? NSColor(0x8368eb):InkColor.purple):InkColor.pale)
            }
            symbol(glyph,CGPoint(x:bounds.midX+(glyph=="play.fill" ? 1:0),y:bounds.midY),
                    main ? 12:11,main ? .white:InkColor.purple,.semibold)
            return
        case .toggle:
            let on=state == .on
            let track=CGRect(x:bounds.maxX-33,y:box.midY-10,width:32,height:20)
            rounded(track,10,on ? InkColor.purple:NSColor(0xcaccd9))
            rounded(CGRect(x:track.minX+(on ? 14:2),y:track.minY+2,width:16,height:16),8,.white)
            textLine(title,CGRect(x:0,y:0,width:bounds.width-38,height:bounds.height),12,.medium,InkColor.secondary,.right)
            return
        }
        if !isEnabled {fg=fg.withAlphaComponent(0.42)}
        if isHighlighted { rounded(box,10,NSColor(0x251c4d,0.08)) }
        let pad:CGFloat = glyph.isEmpty ? 0:(kind == .link ? 18:23)
        let textWidth=ceil((title as NSString).size(withAttributes:[.font:typeface(size,fontWeight)]).width)
        let start=round((bounds.width-(textWidth+pad))/2)
        if !glyph.isEmpty {
            symbol(glyph,CGPoint(x:start+(pad-7)*0.5,y:box.midY),size,fg)
        }
        textLine(title,CGRect(x:start+pad-2,y:0,width:textWidth+5,height:bounds.height),size,fontWeight,fg,.center)
    }
}
