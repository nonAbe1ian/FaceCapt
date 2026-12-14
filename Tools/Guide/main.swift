import AppKit

// Non-shipping artwork inspection grid. All coordinates are in original texels.
let args=CommandLine.arguments
let base=URL(fileURLWithPath:args.count>6 ? args[6]:"Artwork/Denia.png")
let values=args[1...5].map {Int($0)!}
let x=values[0],y=values[1],w=values[2],h=values[3],s=values[4]
let asset=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(base as CFURL,nil)!,0,nil)!
let region=asset.cropping(to:CGRect(x:x,y:y,width:w,height:h))!
let W=w*s,H=h*s
let c=bitmap(W,H)
c.setFillColor(rgba(0xcad7ff)); c.fill(CGRect(x:0,y:0,width:W,height:H))
c.interpolationQuality = .none
c.draw(region,in:CGRect(x:0,y:0,width:W,height:H))
let g=NSGraphicsContext(cgContext:c,flipped:false)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current=g
func label(_ t:Int,_ x:Int,_ y:Int) {
    (String(t) as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[.font:NSFont.monospacedSystemFont(ofSize:11,weight:.medium),
            .backgroundColor:NSColor.white.withAlphaComponent(0.78),.foregroundColor:NSColor.black])
}
let spacing = args.contains("--plain") ? 10000:(s>=4 ? 10:20)
for j in 0...h where (y+j)%spacing==0 {
    let thick=(y+j)%100==0
    c.setFillColor(rgba(0x0755b3,thick ? 0.68:0.32)); c.fill(CGRect(x:0,y:H-j*s,width:W,height:1))
    for u in stride(from:0,to:W,by:600) {label(y+j,u,H-j*s)}
}
for i in 0...w where (x+i)%spacing==0 {
    let thick=(x+i)%100==0
    c.setFillColor(rgba(0x0755b3,thick ? 0.68:0.32)); c.fill(CGRect(x:i*s,y:0,width:1,height:H))
    for v in stride(from:0,to:H,by:480) {label(x+i,i*s,H-v-14)}
}
NSGraphicsContext.restoreGraphicsState()
try savePNG(c.makeImage()!,to:URL(fileURLWithPath:"Build/Grid.png"))
if args.contains("--stats") {
    let c=bitmap(w,h)
    c.draw(region,in:CGRect(x:0,y:0,width:w,height:h))
    let p=c.data!.assumingMemoryBound(to:SIMD4<UInt8>.self)
    var bins=Array(repeating:0,count:256)
    for i in 0..<w*h {bins[Int(p[i].w)]+=1}
    print("alpha",bins[240...],"zero",bins[0],"1-200",bins[1...200].reduce(0,+))
}
