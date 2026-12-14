import Foundation
import CoreGraphics
import ImageIO

/// Read-only, premultiplied painter's cels. Resampling happens once, before
/// packing. No raster processing or pose drawing code is linked into the app.
final class Painting {
    let image:CGContext
    let w,h:Int
    let data:UnsafeMutablePointer<SIMD4<UInt8>>
    init(_ name:String,_ width:Int,_ height:Int) {
        let url=URL(fileURLWithPath:"Artwork/Extension/Processed/"+name+".png")
        let file=CGImageSourceCreateWithURL(url as CFURL,nil)!
        let pic=CGImageSourceCreateImageAtIndex(file,0,nil)!
        w=pic.width;h=pic.height
        precondition(w==width && h==height,name)
        image=bitmap(w,h)
        image.draw(pic,in:CGRect(x:0,y:0,width:w,height:h))
        data=image.data!.assumingMemoryBound(to:SIMD4<UInt8>.self)
    }
    func color(_ x:Double,_ y:Double) -> Ink {
        guard x>=0,y>=0,x<Double(w),y<Double(h) else {return .zero}
        let u=clamp(x-0.5,0,Double(w-1)),v=clamp(y-0.5,0,Double(h-1))
        let a=min(w-2,Int(u)),b=min(h-2,Int(v))
        let d=u-Double(a),e=v-Double(b)
        let p=data+b*w+a
        return blend(blend(Ink(p[0]),Ink(p[1]),d),blend(Ink(p[w]),Ink(p[w+1]),d),e)
    }
}

extension Art {
    static let sleeveR=Patch(66,982,375,712,8,3408)
    static let sleeveL=Patch(784,982,375,712,400,3408)
    static let waist=Patch(235,1210,766,484,792,3408)
    static let lowerR=Patch(-24,1018,442,676,3310,2190)
    static let lowerL=Patch(809,1018,448,676,3770,2190)
}

private enum Extend {
    // Thin seams, pearl rows, side braids, center flower and curl tangents
    // registered to the source portrait. All correspondences are in art space.
    static let belt:[V]=[V(0,0),V(35,28),V(104,89),V(160,134),V(210,173),
        V(256,211),V(310,253),V(352,300),V(385,322),V(424,355),V(457,382),
        V(546,464),V(625,530),V(714,610),V(766,659),V(798,683),V(850,720),
        V(892,755),V(947,818),V(1000,864),V(1065,900),V(1120,944),V(1216,1024)]
    static let height:[V]=[V(0,1128),V(105,1130),V(210,1117),V(420,1119),V(534,1118),
        V(625,1120),V(798,1119),V(1015,1121),V(1124,1123),V(1216,1126)]
    static let splitR:[V]=[V(980,208),V(1010,236),V(1021,253),V(1040,269),
        V(1063,296),V(1087,321),V(1110,341),V(1140,359),V(1170,369),
        V(1200,375),V(1230,379),V(1260,382),V(1293,384),V(1346,362),
        V(1405,357),V(1440,361),V(1475,347),V(1538,335),V(1618,316),V(1694,297)]
    static let splitL:[V]=[V(980,1006),V(1010,983),V(1021,976),V(1040,953),
        V(1063,924),V(1087,904),V(1110,882),V(1140,866),V(1170,855),
        V(1200,846),V(1230,839),V(1260,836),V(1293,835),V(1346,853),
        V(1405,852),V(1440,854),V(1475,865),V(1538,881),V(1618,898),V(1694,916)]
    static let edgeR:[V]=[V(1210,217),V(1245,203),V(1285,191),V(1335,202),
        V(1375,191),V(1401,180),V(1464,165),V(1510,162),V(1550,145),
        V(1590,123),V(1624,118),V(1660,134),V(1694,149)]
    static let edgeL:[V]=[V(1210,1007),V(1245,1016),V(1285,1028),V(1335,1020),
        V(1375,1041),V(1401,1046),V(1464,1061),V(1510,1061),V(1550,1078),
        V(1590,1100),V(1624,1110),V(1660,1098),V(1694,1073)]

    static func source(_ x:Double,_ y:Double)->V {
        let t=smoothstep(1270,1440,y)
        let u=mix(guide(belt,x),x/1.1875,t)
        let v=mix(guide(height,x),1119,t)+(y-1239)*0.895
        if x<0 || x>=1216 {return V(-1,v)}
        return V(u,v)
    }
}

extension Art {
    func extendPortrait() {
        let art=Painting("Half",1024,1536)
        let back=Painting("Behind",1024,1536)
        func covered(_ x:Double,_ y:Double) -> Ink {
            let q=Extend.source(x,y)
            if q.x<0 {return .zero}
            // Follow the painted cardigan hem, complementary hair and
            // bluebell pleats of the concealed (arms-behind) drawing.
            let d=abs(x-620)
            let trim=smoothstep(1152,1306,q.y)*(1-smoothstep(1306,1536,q.y))
            let inner=1-smoothstep(264,432,d)
            let v=q.y-48*trim*inner
            let shift=16*smoothstep(1288,1365,y)*(1-smoothstep(1400,1577,y))
            let sign=x<620 ? 1.0:-1.0
            var u=q.x+sign*inner*shift
            if v<1148 {
                // Stay on the hair side of the tucked-away arms.
                let limit=guide([V(915,243),V(1050,292),V(1150,341)],v)
                let dx=x<620 ? u:1045-u
                if dx>limit-56 {u-=sign*0.66*(dx-limit+56)*(1-smoothstep(1090,1148,v))}
            }
            return back.color(u,v)
        }
        func color(_ x:Double,_ y:Double) -> Ink {
            let src=Extend.source(x,y)
            return art.color(src.x,src.y)
        }
        // Put both sleeves on their own pivots. The interior colour bleed
        // belongs to the bodice and only shows when the shoulder rotates.
        for right in [true,false] {
            let sleeve=right ? Art.sleeveR:Art.sleeveL
            let lower=right ? Art.lowerR:Art.lowerL
            let side=right ? 1.0:-1.0
            let split=right ? Extend.splitR:Extend.splitL
            let edge=right ? Extend.edgeR:Extend.edgeL
            pixels(sleeve) {i,j,x,y in
                let boundary=guide(split,y),dist=(boundary-x)*side
                guard dist>=0 else {return}
                var pixel=Ink.zero
                if j<1293 && i>=Art.torso.x && i<Art.torso.x+Art.torso.w {
                    pixel=sample(Art.torso,i,j)
                    if pixel.w>0 {
                        let bleed=sample(Art.torso,Int(boundary+side*min(26,6+dist*0.42)),j)
                        place(Art.torso,i,j,bleed*(1-smoothstep(2,6,dist)))
                    }
                }
                if y>=1246 {
                    let newer=color(x,y)*smoothstep(-0.9,0.7,(x-guide(edge,y))*side)
                    pixel=blend(pixel,newer,smoothstep(1246,1284,y))
                }
                place(sleeve,i,j,pixel)
            }
            pixels(lower) {i,j,x,y in
                let d=(x-guide(split,y))*side
                let edgeX=y<1210 ? guide(right ? Silhouette.bodyLeft:Silhouette.bodyRight,y):guide(edge,y)
                let hidden=smoothstep(-34,-1,(x-edgeX)*side)*smoothstep(1029,1079,y)
                let t=max(hidden,smoothstep(1240,1283,y))
                if t>0 && d<33 {
                    place(lower,i,j,covered(x,y)*t*(1-smoothstep(14,32,d)))
                }
            }
        }
        // The transition band is compiled once. Its two ends share identical
        // texels. Neither the head nor any part of the face uses the new cel.
        pixels(Art.waist) {i,j,x,y in
            let l=guide(Extend.splitR,y),r=guide(Extend.splitL,y)
            let d=max(l-x,x-r)
            if d>30 {return}
            let backing=covered(x,y)
            let t=smoothstep(0,24,-d)
            let pixel=blend(backing,color(x,y),t)
            place(Art.waist,i,j,pixel*smoothstep(1253,1285,y)*(1-smoothstep(10,29,d)))
        }
        for part in [Art.bedR,Art.bedL,Art.waveR,Art.waveL,Art.flowR,Art.flowL,Art.blueR,Art.blueL] {
            pixels(part) {i,j,_,y in
                guard y>1277 else {return}
                place(part,i,j,sample(part,i,j)*(1-smoothstep(1277,1291,y)))
            }
        }
    }
}

func lowerBody(_ rig:Puppet) {
    for right in [true,false] {
        let part=right ? Art.lowerR:Art.lowerL,name=right ? "R":"L"
        let wave:Axis=right ? .waveR:.waveL, tip:Axis=right ? .flowR:.flowL
        rig.layer("Cascade"+name,.back,parent:-1,tile:part.tile,grid:(13,23),
                  axes:[wave,tip]) {u,v,p in
            let q=part.point(u,v)
            // Match each long lock through its overlap. Translate the entire
            // cross section together, including the portion behind the sleeve.
            return q+V(3.8*p[wave]+(7.7+2.3*smoothstep(1292,1640,q.y))*p[tip],0)
        }
    }
}
func dress(_ rig:Puppet) {
    let waist=Art.waist
    rig.layer("Dress",.dress,parent:-1,tile:waist.tile,grid:(15,10)) {u,v,_ in waist.point(u,v)}
}
