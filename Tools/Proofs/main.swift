import Foundation
import CoreGraphics

let model = try DeniaModel(at:URL(fileURLWithPath:"Model/Denia"))
let atlas = try model.textureURLs.indices.map(model.texturePixels)
let args = CommandLine.arguments
let upper = args.contains("--upper")
let full = args.contains("--full") || upper
let side = upper ? 1600:(full ? 1240:872)
let height = upper ? 1748:(full ? 1390:788)
let scale = full ? 1240.0:1488.0
let cx=Double(side)*0.5, cy=full ? 695.0:564.0

func draw(_ p: Pose, _ name: String) throws {
    model.update(p)
    let aa=2, w=side*aa, h=height*aa
    let dst=bitmap(w,h)
    let mask=bitmap(w,h)
    for i in model.order {
        drawTriangles(model.handle,Int32(i),Float(scale*Double(aa)),Float(cx*Double(aa)),Float(cy*Double(aa)),
                      Int32(w),Int32(h),atlas[model.pages[i]].data!.assumingMemoryBound(to:UInt8.self),
                      dst.data!.assumingMemoryBound(to:UInt8.self),mask.data!.assumingMemoryBound(to:UInt8.self),
                      model.masking.contains(i) ? 1:0)
    }
    let out=bitmap(side,height)
    let box = CGRect(x:0,y:0,width:side,height:height)
    out.setFillColor(rgba(0xe9e8ff)); out.fill(box)
    out.interpolationQuality = .high
    out.draw(dst.makeImage()!,in:box)
    try savePNG(out.makeImage()!,to:URL(fileURLWithPath:"Review/"+name+".png"))
}

var p=Pose()
try draw(p,full ? "Neutral":"Head")
if !args.contains("--one") {
    p[.eyeL]=0; p[.eyeX]=0.55; p[.form]=0.96; p[.open]=0.52; p[.browL]=0.33;p[.browR]=0.11; p[.blush]=1
    try draw(p,"Wink")
    p[.eyeR]=0;p[.eyeL]=0; p[.open]=0.2;p[.roll]=19
    try draw(p,"Laugh")
    p=Pose();p[.roll] = -13;p[.yaw]=28;p[.pitch]=14;p[.eyeX]=0.86;p[.eyeY]=0.68;p[.open]=1;p[.browR]=0.81
    try draw(p,"Right")
    p=Pose();p[.roll]=17;p[.yaw] = -27;p[.pitch] = -22;p[.eyeX] = -0.86;p[.eyeY] = -0.7;p[.open]=0.64;p[.purse]=1;p[.browL] = -0.65
    try draw(p,"Left")
    p=Pose();p[.eyeR]=1.28;p[.eyeL]=1.28;p[.open]=0.91;p[.browL]=1;p[.browR]=1;p[.purse]=0.65
    try draw(p,"Surprise")
}
if args.contains("--gestures") {
    try gestureProof(model,atlas)
    for sign in [HandSign.peace,.tinyHeart,.palm,.heart] {
        var pose=Pose()
        pose.setHands(right:sign,left:sign)
        pose[.form]=0.76;pose[.blush]=0.68;pose[.open]=0.11
        try draw(pose,["Rest","Peace","FingerHeart","Wave","Heart"][sign.rawValue])
    }
}
if args.contains("--elbows") {try elbowProof(model,atlas)}
if args.contains("--tracking") {try trackingProof(model,atlas)}
if args.contains("--moods") {try moodProof(model,atlas)}
if args.contains("--turn") {try showTurns(model,atlas)}
if args.contains("--compare") { try compare(model,atlas) }
if args.contains("--sweep") {
    for (i,k) in [0.0,0.14,0.22,0.33,0.46,0.57,0.74,0.92].enumerated() {
        p=Pose()
        p[.eyeL]=k;p[.eyeR]=k;p[.open]=k;p[.form]=0;p[.purse]=0.32
        try draw(p,"Lids"+String(i))
    }
}
if args.contains("--sheet") { try contactSheet(model,atlas) }
if args.contains("--curves") { try vowels(model,atlas,curves:true) }
if args.contains("--vowels") { try vowels(model,atlas) }
if args.contains("--stress") {
    let frames=Demo.sequence()
    for frame in [46,106,168,252] {try draw(frames[frame],"Check"+String(frame))}
    for dir in [1.0,-1.0] {
        var drive=HairMotion()
        var pose=Pose()
        for j in 0...20 {
            let t=Double(j)/20
            pose[.yaw]=dir*smoothstep(0.19,0.64,t)*26
            pose[.pitch]=dir*smoothstep(0.33,0.87,t)*16
            pose[.roll] = -dir*smoothstep(0.28,0.81,t)*26
            drive.apply(&pose,dt:1/30)
            if j==12 || j==20 { try draw(pose,"Speed"+(dir>0 ? "R":"L")+String(j)) }
        }
    }
}
