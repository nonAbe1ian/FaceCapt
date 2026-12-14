#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit

extension StageArt {
    static func meetingBackground() throws -> CGImage {
        let w=1280,h=720
        guard let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                space:CGColorSpace(name:CGColorSpace.sRGB)!,
                bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {throw MeetingError.buffer}
        c.translateBy(x:0,y:CGFloat(h));c.scaleBy(x:1,y:-1)
        sky(c,CGRect(x:0,y:0,width:w,height:h))
        guard let img=c.makeImage() else {throw MeetingError.buffer}
        return img
    }
}

/// The visible label and colour stay on screen when the inspector is hidden.
final class OutputBadge:ActionButton {
    var live=false { didSet {
        title=live ? "输出中":"虚拟摄像头"
        setAccessibilityLabel(title+"，配置会议输出")
        needsDisplay=true
    } }
    init() {
        super.init("虚拟摄像头","",.stage,hint:"虚拟摄像头 · ⇧⌘V")
    }
    required init?(coder:NSCoder) {fatalError()}
    override func draw(_ dirtyRect:NSRect) {
        let box=bounds.insetBy(dx:0.5,dy:0.5)
        let fg=live ? InkColor.green:NSColor(0x505679)
        rounded(box,11,live ? NSColor(0xe0faf1,0.98):NSColor(0xffffff,hovering ? 0.97:0.81),
                outline:live ? NSColor(0x94d7bd):NSColor(0xffffff,0.85))
        if live {
            rounded(CGRect(x:15,y:bounds.midY-4,width:8,height:8),4,fg)
        } else {
            symbol("video",CGPoint(x:18,y:bounds.midY),14,fg)
        }
        textLine(title,CGRect(x:30,y:0,width:bounds.width-36,height:bounds.height),12,.semibold,fg,.center)
    }
}

final class MeetingPanel:TopView {
    let start=ActionButton("开始输出","video.fill",.primary)
    let utility=ActionButton("打开扩展","arrow.up.right",.link)
    let settings=ActionButton("系统设置","gear",.link)
    private let checked=ActionButton("","arrow.clockwise",.stage,hint:"重新检查相机扩展")
    var query:(()->Void)?
    private var active=false,available=false
    private var failure:String?
    override init(frame:NSRect) {
        super.init(frame:frame)
        for v in [start,utility,settings,checked] {addSubview(v)}
        checked.onPress={ [weak self] in self?.query?() }
        utility.onPress={
            let url=URL(fileURLWithPath:"/Applications/VirtualCamera4Mac.app")
            if FileManager.default.fileExists(atPath:url.path) {
                NSWorkspace.shared.openApplication(at:url,configuration:.init(),completionHandler:nil)
            } else if let web=URL(string:"https://github.com/m96-chan/VirtualCamera4Mac/releases") {
                NSWorkspace.shared.open(web)
            }
        }
        settings.onPress={
            if let url=URL(string:"x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        }
    }
    required init?(coder:NSCoder) {fatalError()}
    func update(active:Bool,available:Bool,error:String?) {
        self.active=active
        self.available=available
        failure=error
        start.title=active ? "停止输出":"开始输出"
        start.glyph=active ? "stop.fill":"video.fill"
        start.kind=active ? .danger:.primary
        start.isEnabled=active || available
        start.setAccessibilityLabel(start.title)
        start.needsDisplay=true
        utility.title=FileManager.default.fileExists(atPath:"/Applications/VirtualCamera4Mac.app") ? "打开扩展":"获取扩展"
        utility.needsDisplay=true
        needsDisplay=true
    }
    override func layout() {
        super.layout()
        start.frame=CGRect(x:20,y:213,width:bounds.width-40,height:42)
        checked.frame=CGRect(x:bounds.width-51,y:14,width:32,height:32)
        utility.frame=CGRect(x:18,y:260,width:126,height:32)
        settings.frame=CGRect(x:bounds.width-144,y:260,width:126,height:32)
    }
    override func draw(_ dirtyRect:NSRect) {
        InkColor.paper.setFill();bounds.fill()
        let w=bounds.width-40
        textLine("会议输出",CGRect(x:20,y:13,width:166,height:32),17,.semibold)
        let color=active ? InkColor.green:(available ? InkColor.purple:InkColor.secondary)
        let status=active ? "输出中":(available ? "就绪":"未启用")
        rounded(CGRect(x:20,y:60,width:w,height:61),11,color.withAlphaComponent(0.075))
        textLine(MeetingOutput.name,CGRect(x:33,y:65,width:w-97,height:24),14,.semibold)
        textLine(status,CGRect(x:bounds.width-108,y:65,width:74,height:24),12,.semibold,color,.right)
        textLine("1280 × 720   ·   仅角色和背景",CGRect(x:33,y:89,width:w-21,height:25),12,.medium,InkColor.secondary)
        if let failure {
            let style=NSMutableParagraphStyle()
            style.lineSpacing=4;style.lineBreakMode = .byCharWrapping
            (failure as NSString).draw(in:CGRect(x:20,y:135,width:w,height:72),withAttributes:[
                .font:typeface(12,.medium),.paragraphStyle:style,.foregroundColor:InkColor.red])
        } else {
            let lines=available ?
                ["在 Zoom 或腾讯会议的视频设置里，","将摄像头选为 VirtualCamera4Mac。","面捕和虚拟摄像头可以分别开关。"]:
                ["打开扩展，在菜单栏点 Install / Activate。","在系统设置的「相机扩展」中允许它。","启用后点击右上角重新检查。"]
            for (i,line) in lines.enumerated() {
                textLine(line,CGRect(x:20,y:132+CGFloat(i)*23,width:w,height:22),12,.medium,
                         i==2 ? InkColor.secondary:InkColor.ink)
            }
        }
    }
}
