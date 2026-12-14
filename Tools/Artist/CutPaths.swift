import CoreGraphics
import Foundation

// Hand traced directly on Denia.png, in the original drawing's coordinate
// system. Unlike a grid cell these contours have actual transparent interiors.
struct CutPath {
    let shape=CGMutablePath()
    init(_ x:Double,_ y:Double) { shape.move(to:CGPoint(x:x,y:y)) }
    @discardableResult func line(_ x:Double,_ y:Double) -> Self {
        shape.addLine(to:CGPoint(x:x,y:y)); return self
    }
    @discardableResult func curve(_ x0:Double,_ y0:Double,_ x1:Double,_ y1:Double,_ x:Double,_ y:Double) -> Self {
        shape.addCurve(to:CGPoint(x:x,y:y),control1:CGPoint(x:x0,y:y0),control2:CGPoint(x:x1,y:y1))
        return self
    }
    @discardableResult func hole(_ x:Double,_ y:Double) -> Self {
        shape.closeSubpath(); shape.move(to:CGPoint(x:x,y:y)); return self
    }
    func matte(_ patch:Patch) -> Matte {
        shape.closeSubpath()
        let c=bitmap(patch.w,patch.h)
        c.translateBy(x:-CGFloat(patch.x),y:CGFloat(patch.h+patch.y))
        c.scaleBy(x:1,y:-1)
        c.addPath(shape)
        c.setFillColor(rgba(0xffffff))
        c.drawPath(using:.eoFill)
        return Matte(image:c,rect:patch)
    }
}
struct Matte {
    let image:CGContext,rect:Patch
    func at(_ i:Int,_ j:Int) -> Double {
        let x=i-rect.x,y=j-rect.y
        if x<0 || x>=rect.w || y<0 || y>=rect.h { return 0 }
        let index=4*(y*rect.w+x)
        return Double(image.data!.assumingMemoryBound(to:UInt8.self)[index+3])/255.0
    }
}

enum Traces {
    static let centerBang=CutPath(541,149)
        .curve(502,169,504,262,463,318)
        .curve(464,373,457,432,454,463)
        .line(461,476).line(470,475)
        .curve(475,407,519,391,531,365)
        .curve(534,359,536,355,537,353)
        .curve(541,421,554,455,576,484)
        .curve(595,511,621,526,636,511)
        .curve(632,513,630,513,626,513)
        .curve(637,513,654,514,669,511)
        .curve(670,506,669,502,668,499)
        .curve(663,500,658,502,655,497)
        .curve(639,477,631,452,635,426)
        .curve(640,441,649,461,662,477)
        .line(671,472)
        .curve(682,465,697,466,706,466)
        .curve(697,459,668,435,644,381)
        .curve(673,429,710,458,757,464)
        .curve(798,472,811,460,819,451)
        .curve(756,433,741,383,709,290)
        .curve(685,213,622,154,585,155).line(566,156)
        .matte(Art.fringe)

    static let lockR=CutPath(384,336)
        .curve(340,371,313,441,337,495)
        .curve(348,537,361,567,404,572)
        .curve(395,569,387,562,381,553)
        .curve(397,564,413,571,436,566)
        .curve(421,564,411,560,402,551)
        .curve(425,568,456,564,475,565)
        .curve(497,573,516,568,525,559)
        .curve(497,577,461,532,456,515)
        .curve(451,509,444,507,438,502)
        .curve(429,491,428,464,442,449)
        .curve(423,421,410,373,428,344)
        .matte(Art.wispR)
    static let lockL=CutPath(796,333)
        .curve(824,369,867,405,908,418)
        .curve(920,426,917,442,901,453)
        .curve(898,467,905,469,920,478)
        .curve(902,488,896,486,885,489)
        .curve(896,498,910,496,919,487)
        .curve(906,508,882,508,864,506)
        .curve(864,512,874,515,883,514)
        .curve(876,526,863,527,851,524)
        .curve(858,530,864,532,875,528)
        .curve(846,544,827,531,804,521)
        .curve(795,538,788,551,772,556)
        .curve(743,569,717,559,706,550)
        .curve(739,568,762,527,768,495)
        .curve(784,490,792,485,793,468)
        .curve(794,451,774,430,763,397)
        .matte(Art.wispL)

    static let antenna=CutPath(380,1)
        .line(608,1).line(608,95)
        .curve(563,99,518,124,493,136)
        .curve(524,154,559,136,584,178)
        .curve(550,144,530,178,468,153).line(381,165)
        .matte(Art.antenna)


}
