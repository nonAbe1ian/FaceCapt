#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit

enum Activity: Equatable {
    case idle, permission, loading, searching, calibrating, tracking, demo, error(String)
    var capturing:Bool {
        switch self { case .idle,.demo,.error: return false; default: return true }
    }
    var caption:String {
        switch self {
        case .idle: return "待机"
        case .permission: return "授权中"
        case .loading: return "准备中"
        case .searching: return "寻找面部"
        case .calibrating: return "校准中"
        case .tracking: return "追踪中"
        case .demo: return "演示中"
        case .error: return "已暂停"
        }
    }
    var hint:String {
        switch self {
        case .idle: return "摄像头已关闭"
        case .permission: return "请在系统提示中允许访问摄像头"
        case .loading: return "正在准备本机识别模型"
        case .searching: return "请面向镜头"
        case .calibrating: return "请自然睁眼，放松嘴角"
        case .error(let description): return description
        default: return ""
        }
    }
}

private struct Trace {
    let c:CGContext
    let area:CGRect
    private let stroke=NSColor(0xd7c9ff).cgColor
    private let web=NSColor(0xbca4f9,0.38).cgColor
    private let eye=NSColor(0x86ede5).cgColor
    private let mouth=NSColor(0xffadce).cgColor

    init(_ c:CGContext,_ box:CGRect) { self.c=c; area=box }
    private func path(_ pts:[CGPoint],_ ink:CGColor,width:CGFloat=1.05,dot:CGFloat=0,closed:Bool=false) {
        guard !pts.isEmpty else {return}
        c.beginPath(); c.addLines(between:pts)
        if closed {c.closePath()}
        c.setStrokeColor(ink); c.setLineWidth(width); c.setLineJoin(.round); c.setLineCap(.round); c.strokePath()
        if dot>0 {
            c.setFillColor(ink)
            for p in pts {c.fillEllipse(in:CGRect(x:p.x-dot,y:p.y-dot,width:dot*2,height:dot*2))}
        }
    }
    private func point(_ pos:CGPoint,_ ink:CGColor,_ r:CGFloat) {
        c.setFillColor(ink); c.fillEllipse(in:CGRect(x:pos.x-r,y:pos.y-r,width:2*r,height:2*r))
    }

    /// Contours use MediaPipe's 478-point index convention. The remaining
    /// landmarks are represented by dim points, never by a camera texture.
    func live(_ input:[SIMD2<Float>],pose:Pose) {
        guard input.count==478 else {return}
        var x0=CGFloat.infinity, x1 = -x0, y0=x0, y1=x1
        for p in input {
            x0=min(x0,CGFloat(p.x)); x1=max(x1,CGFloat(p.x))
            y0=min(y0,CGFloat(p.y)); y1=max(y1,CGFloat(p.y))
        }
        let scale=min(area.width/max(1,x1-x0),area.height/max(1,y1-y0))
        let q=input.map { p in
            CGPoint(x:area.midX+(CGFloat(p.x)-(x0+x1)/2)*scale,y:area.midY+(CGFloat(p.y)-(y0+y1)/2)*scale)
        }
        func draw(_ ids:[Int],_ color:CGColor,_ weight:CGFloat,_ r:CGFloat,_ loop:Bool=false) {
            path(ids.map { q[$0] },color,width:weight,dot:r,closed:loop)
        }
        for i in stride(from:0,to:468,by:2) { point(q[i],web,0.67) }
        let lines=[
            [10,9,168,6,197,4,1,2,0,13],[17,18,175,152],[67,105,159,145,50,61,136],
            [297,334,386,374,280,291,365],[127,70,105,107,9,336,334,300,356],
            [234,33,133,168,362,263,454],[93,50,98,2,327,280,323],
            [132,61,17,291,361],[50,33,127],[280,263,356],[50,133,98,61],[280,362,327,291],
            [10,105,168,334,10],[152,61,50,234],[152,291,280,454]
        ]
        for line in lines { draw(line,web,0.74,0) }
        draw([10,338,297,332,284,251,389,356,454,323,361,288,397,365,379,378,400,377,152,
              148,176,149,150,136,172,58,132,93,234,127,162,21,54,103,67,109],stroke,1.0,1.26,true)
        draw([70,63,105,66,107],stroke,1.35,1.16)
        draw([300,293,334,296,336],stroke,1.35,1.16)
        draw([168,6,197,195,5,4,1],stroke,0.85,0.9)
        draw([98,97,2,326,327],stroke,0.9,1.0)
        draw([33,246,161,160,159,158,157,173,133,155,154,153,145,144,163,7],eye,1.05,0.72,true)
        draw([263,466,388,387,386,385,384,398,362,382,381,380,374,373,390,249],eye,1.05,0.72,true)
        let flipped=q[33].x>q[263].x
        if pose[flipped ? .eyeL:.eyeR]>0.24 { point(q[468],eye,1.9) }
        if pose[flipped ? .eyeR:.eyeL]>0.24 { point(q[473],eye,1.9) }
        draw([61,185,40,39,37,0,267,269,270,409,291,375,321,405,314,17,84,181,91,146],mouth,1.0,0.78,true)
        draw([78,95,88,178,87,14,317,402,318,324,308,415,310,311,312,13,82,81,80,191],mouth,0.8,0,true)
    }

    /// Draw a compact palm diagnostic in the appropriate gutter. This is
    /// the raw detection before sign thresholds. The avatar never uses
    /// these polylines or the joint angles.
    func palm(_ hand:HandFrame) {
        guard hand.points.count==21,hand.confidence.count==21 else {return}
        let q=hand.points
        let ids=q.indices.filter {hand.confidence[$0]>0.18}
        guard ids.count>=3 else {return}
        var lo=q[ids[0]],hi=lo
        for i in ids {
            lo=SIMD2(min(lo.x,q[i].x),min(lo.y,q[i].y))
            hi=SIMD2(max(hi.x,q[i].x),max(hi.y,q[i].y))
        }
        let mid=(lo+hi)*0.5
        let scale=min(area.width/max(1,hi.x-lo.x),area.height/max(1,hi.y-lo.y))
        let pts=q.map {CGPoint(x:area.midX+($0.x-mid.x)*scale,y:area.midY+($0.y-mid.y)*scale)}
        for chain in [[0,1,2,3,4],[5,6,7,8],[9,10,11,12],[13,14,15,16],[17,18,19,20],[0,5,9,13,17,0]] {
            for (a,b) in zip(chain,chain.dropFirst()) where hand.confidence[a]>0.18 && hand.confidence[b]>0.18 {
                path([pts[a],pts[b]],eye,width:1.1)
            }
        }
        for i in ids {point(pts[i],i>0 && i%4==0 ? mouth:stroke,i%4==0 ? 2:1.25)}
    }

    /// Stylized diagnostic glyph for the clearly labelled, camera-free demo.
    func illustration(_ p:Pose) {
        let yaw=p[.yaw]/30, tilt = -p[.roll]*0.66*Double.pi/180, nod=p[.pitch]/30
        let r=area.height*0.495
        func xy(_ x:Double,_ y:Double) -> CGPoint {
            let z=max(0,1-x*x*1.45-y*y)
            let u=x*(1-abs(yaw)*0.07)+0.275*yaw*z, v=y-0.21*nod*z
            return CGPoint(x:area.midX+r*(cos(tilt)*u-sin(tilt)*v),y:area.midY+r*(cos(tilt)*v+sin(tilt)*u))
        }
        let outline=(0..<36).map { i -> CGPoint in
            let a=Double(i)*Double.pi/18, y = -cos(a)
            return xy(0.792*sin(a)*(1-0.16*max(0,y)),y)
        }
        path(outline,stroke,width:1.05,dot:1.21,closed:true)
        let rows=[-0.70,-0.37,-0.105,0.19,0.47,0.74]
        var grid=[[CGPoint]]()
        for y in rows {
            let w=sqrt(1-y*y)*0.79*(1-0.16*max(0,y))
            let band=(-3...3).map { j in xy(Double(j)*w/3,y+0.025*Double(abs(j))) }
            grid.append(band)
            path(band,web,width:0.72,dot:1.18)
        }
        for j in 1...5 {
            path([outline[0]]+grid.map { $0[j] }+[outline[18]],web,width:0.72)
            for i in 0..<5 {path([grid[i][j],grid[i+1][j+(j<3 ? 1 : -1)]],web,width:0.62)}
        }
        for sign in [-1.0,1.0] {
            let x=sign*0.32, gap=p[sign>0 ? .eyeL:.eyeR], raise=p[sign>0 ? .browL:.browR]
            let brow=(-3...3).map { j in xy(x+Double(j)*0.065,-0.297+0.008*Double(j*j)-raise*0.088) }
            path(brow,stroke,width:1.1,dot:1)
            let lid=(0..<18).map { i -> CGPoint in
                let a=Double(i)*Double.pi/9
                return xy(x+0.177*cos(a),-0.092+0.083*gap*sin(a)-0.034*(1-gap)*sin(a)*sin(a))
            }
            path(lid,eye,width:1.2,dot:0.7,closed:true)
            if gap>0.35 { point(xy(x+p[.eyeX]*0.063,-0.092-0.035*p[.eyeY]),eye,2) }
        }
        path([xy(0,-0.12),xy(0,0.04),xy(0,0.16)],stroke,width:0.86,dot:1)
        path([xy(-0.117,0.18),xy(0,0.22),xy(0.117,0.18)],stroke,dot:1)
        let lips=(0..<20).map { i -> CGPoint in
            let a=Double(i)*Double.pi/10
            let height=0.032+0.12*p[.open]
            return xy((0.258-0.14*p[.purse])*cos(a),0.464+height*sin(a)-0.076*p[.form]*cos(a)*cos(a))
        }
        path(lips,mouth,width:1.2,dot:0.8,closed:true)
    }
}

final class SkeletonView: TopView {
    var mode:Activity = .idle
    var dots=[SIMD2<Float>]()
    var pose=Pose()
    var fps=0
    var ms=0.0
    var hands=HandDiagnostics() { didSet {needsDisplay=true} }
    var overrideSign=false

    override func draw(_ dirtyRect:NSRect) {
        let c=NSGraphicsContext.current!.cgContext
        let w=bounds.width,h=bounds.height,footer:CGFloat=42
        c.saveGState()
        let background=NSBezierPath(roundedRect:bounds,xRadius:16,yRadius:16)
        background.addClip()
        NSGradient(starting:NSColor(0x222139),ending:NSColor(0x38345a))!.draw(in:bounds,angle:18)
        let grid=NSColor(0xcdd2ff,0.067)
        for x in stride(from:w/2-200,through:w,by:20) {
            segment(CGPoint(x:x,y:0),CGPoint(x:x,y:h-footer),grid,0.65)
        }
        for y in stride(from:CGFloat(1),through:h-footer,by:20) {
            segment(CGPoint(x:0,y:y),CGPoint(x:w,y:y),grid,0.65)
        }
        let label=NSColor(0xd3d2f3)
        let live=mode.capturing && mode != .permission && mode != .loading
        let text=mode == .demo ? "模拟骨架":(live ? "识别骨架":"面部骨架")
        textLine(text,CGRect(x:14,y:9,width:76,height:18),11,.medium,label)
        let traces=live && !overrideSign ? hands.traces:[]
        let feedback=overrideSign ? "手动预览":hands.summary(pose:pose)
        if live && mode != .calibrating {
            let color=NSColor(hands.state == .failure ? 0xffacba:(traces.isEmpty ? 0xd3d2f3:0x91eee4))
            textLine(feedback,CGRect(x:66,y:h-footer-24,width:w-80,height:18),10,.medium,color,.right)
        }
        let occupied = !traces.isEmpty
        if occupied {
            let sorted=traces.sorted { ($0.points.first?.x ?? 0)<($1.points.first?.x ?? 0) }
            for (i,hand) in sorted.enumerated() {
                guard let first=hand.points.first else {continue}
                let left=sorted.count>1 ? i==0:first.x<hand.width*0.5
                let rect=CGRect(x:left ? 11:w*0.735,y:32,width:w*0.235,height:max(24,h-footer-62))
                Trace(c,rect).palm(hand)
            }
        }
        let hasFace = mode == .demo || dots.count == 478
        let rate = fps>0 ? String(fps):"–"
        let status=mode == .demo && fps==0 ? "已暂停":rate+" FPS"
        textLine(status,CGRect(x:w-81,y:9,width:67,height:18),11,.semibold,label,.right,digits:true)
        let mid=(h-footer)*0.5+3
        if hasFace {
            let space:CGFloat=live ? 28:9
            let side=occupied ? 0.272:0.24
            let trace=Trace(c,CGRect(x:w*side,y:10,width:w*(1-2*side),height:h-footer-10-space))
            if mode == .demo {trace.illustration(pose)} else {trace.live(dots,pose:pose)}
            if mode == .calibrating {
                textLine(mode.hint,CGRect(x:0,y:h-footer-26,width:w,height:18),11,.medium,.white,.center)
            }
            if mode == .tracking {
                textLine(String(format:"%.1f ms",ms),CGRect(x:10,y:h-footer-24,width:83,height:18),10,.medium,label,.left,digits:true)
            }
        } else {
            let failure:Bool
            if case .error=mode {failure=true} else {failure=false}
            symbol(failure ? "exclamationmark.circle":"faceid",CGPoint(x:w/2,y:mid-15),33,
                   NSColor(failure ? 0xffb4c6:0xc6bcff),.regular)
            let paragraph=NSMutableParagraphStyle(); paragraph.alignment = .center
            let s=NSAttributedString(string:mode.hint,attributes:[.font:typeface(12,.medium),
                           .foregroundColor:NSColor(0xd9d8f4),.paragraphStyle:paragraph])
            s.draw(with:CGRect(x:15,y:mid+15,width:w-30,height:41),options:[.usesLineFragmentOrigin,.usesFontLeading])
        }
        NSColor(0x141426,0.3).setFill()
        CGRect(x:0,y:h-footer,width:w,height:footer).fill()
        segment(CGPoint(x:0,y:h-footer+0.5),CGPoint(x:w,y:h-footer+0.5),NSColor(0xffffff,0.09))
        for (i,a) in [Axis.yaw,.pitch,.roll].enumerated() {
            let x=w/3*(CGFloat(i)+0.5),y=h-footer
            textLine(["转头","俯仰","侧倾"][i],CGRect(x:x-34,y:y,width:28,height:footer),11,.medium,NSColor(0xb7bcde))
            let reading=hasFace ? String(Int(pose[a].rounded()))+"°":"—"
            textLine(reading,CGRect(x:x-4,y:y,width:40,height:footer),13,.semibold,.white,.center,digits:true)
            if i>0 {segment(CGPoint(x:x-w/6,y:y+14),CGPoint(x:x-w/6,y:h-14),NSColor(0xffffff,0.13))}
        }
        c.restoreGState()
    }
}

extension HandDiagnostics {
    func summary(pose:Pose) -> String {
        switch state {
        case .off:return "手势识别已关闭"
        case .loading:return "正在准备手势识别"
        case .failure:return "手势识别出错 (\(errorCode ?? -1))"
        case .looking:return "等待手部入镜"
        case .detected:
            let label:String
            if pose.handSignR == .heart {label="双手比心"}
            else {
                let names=[pose.handSignR,pose.handSignL].filter { $0 != .relaxed }.map(\.title)
                label=names.isEmpty ? "识别手型中":names.joined(separator:" · ")
            }
            return "\(traces.count) 只手  ·  "+label
        @unknown default:return "手势"
        }
    }
}
