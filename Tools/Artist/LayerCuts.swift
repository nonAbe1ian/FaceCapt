import Foundation

/// Working-space guides. Coordinates stay in the source drawing's pixel grid.
enum Silhouette {
    static let jaw:[V] = [
        V(220,500),V(324,519),V(375,548),V(411,562),V(436,581),V(458,596),
        V(474,606),V(487,608),V(496,605.5),V(503,616),V(511,626),V(523,637),
        V(539,648),V(551,656.2),V(560,661),V(577,669.9),V(597,679.6),V(611,685.8),
        V(618,688),V(624,688.8),V(629,687.5),V(641,681),V(654,673.4),V(668,665.2),
        V(684,654.5),V(700,644.6),V(713,635.6),V(726,623.5),V(734,612),V(744,593.9),
        V(754,596.4),V(770,591),V(788,576),V(823,553),V(870,539),V(950,495),V(1100,472)
    ]
    // A scan across the left and right silhouettes, from the back of the neck
    // to the outer edge of the cardigan. Each point stores (row, column).
    static let bodyLeft:[V]=[
        V(569,550),V(626,555.5),V(660,559.7),V(683,562.7),V(707,563.6),
        V(725,562.6),V(739,559.7),V(751,553.8),V(762,543.1),V(771,533),
        V(783,514),V(796,489),V(803,467),V(806,441),V(810,415),V(811,365),
        V(814,347),V(819,335),V(829,323),V(843,312),V(860,305),V(875,301),
        V(887,298),V(894,284),V(906,274),V(920,268),V(942,263),V(957,259),
        V(970,252),V(985,247),V(1000,245),V(1011,246),V(1021,254),V(1033,244),
        V(1047,240),V(1068,241),V(1083,244),V(1098,246),V(1118,231),V(1142,218),
        V(1169,212),V(1202,211),V(1225,201),V(1249,194),V(1293,176)
    ]
    static let bodyRight:[V]=[
        V(569,698),V(622,692),V(656,687.6),V(682,685.2),V(711,685.1),V(727,686.6),
        V(742,690),V(756,698),V(767,708),V(777,721),V(789,744),V(801,777),V(805,799),
        V(810,829),V(812,875),V(817,895),V(827,910),V(838,919),V(855,930),V(874,937),
        V(887,940),V(895,953),V(906,964),V(919,969),V(947,976),V(966,980),V(985,985),
        V(1001,985),V(1014,982),V(1020,977),V(1030,986),V(1049,990),V(1061,988),
        V(1080,984),V(1094,978),V(1107,982),V(1128,990),V(1153,995),V(1180,1002),
        V(1206,1005),V(1228,1016),V(1251,1025),V(1293,1033)
    ]
    static let faceLeft:[V]=[V(340,533),V(372,510),V(410,493),V(461,467),V(482,448),
                        V(526,458),V(545,465),V(560,476),V(580,484),V(605,495),V(690,513)]
    static let faceRight:[V]=[V(340,617),V(378,659),V(414,710),V(446,767),V(470,788),
                        V(503,777),V(527,766),V(551,757),V(575,748),V(596,742),V(690,721)]
    static let shoulderR=[V(308,849),V(317,836),V(327,826),V(338,818.7),V(353,812.7),
                          V(363,810.4),V(383,809.4),V(405,809.7),V(428,809.4),V(436,805.8),
                          V(444,804.8),V(453,806.7),V(478,798),V(492,793),V(518,782.9),
                          V(527,773),V(539,765.2),V(549,756.2)]
    static let shoulderL=[V(699,757),V(711,767.8),V(729,779.4),V(754,791.4),V(788,804.3),
                          V(796,804.6),V(807,807.2),V(812,810.9),V(855,811.4),V(868,812.4),
                          V(890,817.7),V(904,824),V(915,832.3),V(929,851)]
    // Loose limits outside the ringlets. Colour matting recovers the fine pink
    // strands, the blue negative spaces and the translucent cast shadow.
    static let leftBounds:[(Double,Double,Double)]=[
        (562,437,486),(605,436,494),(622,438,497),(651,437,510),(680,436,523),
        (703,432,528),(723,432,528),(752,442,523),(777,441,523),(802,456,526),
        (815,454,526),(825,446,526),(872,444,521),(927,444,520),(946,477,519)]
    static let rightBounds:[(Double,Double,Double)]=[
        (564,749,792),(595,740,811),(624,727,812),(665,720,802),
        (691,713,803),(716,711,809),(741,705,811),(774,711,797),
        (780,718,792),(806,720,791),(824,714,795),(854,709,798),
        (897,711,801),(925,723,795),(945,731,793)]
}

extension Art {

    func cutAccessories() {
        let tuft=Traces.antenna
        pixels(Art.antenna) { i,j,x,y in
            let alpha=tuft.at(i,j)
            if alpha==0 {return}
            let root=guide([V(410,159),V(466,150),V(512,120),V(558,113),V(604,117)],x)
            let fill:Ink = y<root-2 ? .zero : original(i,min(213,j+14))
            extract(Art.antenna,i,j,alpha,fill)
        }
        cutBow()
        splitAhoge()
    }

    func cutFringe() {
        let front=Traces.centerBang
        pixels(Art.fringe) { i,j,x,y in
            let a=front.at(i,j)*smoothstep(308,354,y)
            if a<=0 {return}
            let t=clamp((x-465)/314)
            let plain=blend(Ink(249,218,220,255),Ink(254,230,232,255),sin(.pi*t))
            let skin=blend(plain,Ink(250,211,216,255),smoothstep(469,557,y))
            let fill=blend(base(i,j),skin,smoothstep(308,427,y))
            extract(Art.fringe,i,j,a,fill)
        }
        for (cut,mask) in [(Art.wispR,Traces.lockR),(Art.wispL,Traces.lockL)] {
            pixels(cut) { i,j,x,y in
                let a=mask.at(i,j)*smoothstep(362,451,y)
                if a<=0 {return}
                let skin=blend(Ink(244,183,195,255),Ink(253,215,223,255),smoothstep(156,102,abs(x-620)))
                let edge=smoothstep(171,147,abs(x-620))
                let low=smoothstep(468,545,y)
                let backing=blend(original(i,min(595,j+6)),skin,edge*low)
                extract(cut,i,j,a,blend(base(i,j),backing,low))
            }
        }
    }

    func cutJewels() {
        let star=CutPath(614,842).line(622,833).line(631,842).line(649,850)
            .line(638,864).line(642,881).line(623,876).line(605,881)
            .line(606,865).line(596,851).matte(Art.pendant)
        pixels(Art.pendant) { i,j,x,y in
            let a=star.at(i,j)
            if a<=0 {return}
            let skin=blend(original(597,j),original(652,j),(x-598)/52)
            extract(Art.pendant,i,j,a,skin)
        }
        let jewel=CutPath(621,1102).line(630,1102).line(631,1137)
            .curve(636,1155,649,1166,642,1178)
            .curve(638,1191,616,1197,607,1180)
            .curve(600,1166,617,1151,619,1137)
            .matte(Art.crystal)
        pixels(Art.crystal) { i,j,x,y in
            let a=jewel.at(i,j)*smoothstep(1110,1129,y)
            if a<=0 {return}
            extract(Art.crystal,i,j,a,blend(original(604,j),original(644,j),(x-604)/40))
        }
    }

    /// Detect the thin original contour close to the manually drawn jaw
    /// guide. The artist's ink goes with the head, never on the exposed neck.
    func jawEdge(_ x:Double) -> Double {
        let expected=guide(Silhouette.jaw,x)
        guard x>=496 && x<=744 else {return expected}
        let cx=Int(x)
        var best=Double.infinity, cut=expected
        for j in Int(expected-4)...Int(expected+4) {
            let c=original(cx,j)
            let score=(c.x+c.y+c.z)/3+2.1*pow(Double(j)+0.5-expected,2)
            if score<best {best=score; cut=Double(j)+1.86}
        }
        return cut
    }

    func cutHeadAndTorso() {
        let jaw=(0..<1216).map {jawEdge(Double($0)+0.5)}
        // The skin and the nape share the jaw silhouette. Only the skin
        // carries the moving line. The neck and the dress have separate UVs.
        pixels(Art.face) { i,j,x,y in
            let l=guide(Silhouette.faceLeft,y), r=guide(Silhouette.faceRight,y)
            let d=min(x-l,r-x,y-344,jaw[i]-y)
            if d<=0 {return}
            let top=base(i,j)
            place(Art.face,i,j,top)
            if d>=1.7 || y>595 {place(Art.base,i,j,.zero)}
        }
        pixels(Art.crown) { i,j,x,y in
            let edge=jaw[i]
            if y>=edge {return}
            let top=base(i,j)
            place(Art.crown,i,j,top)
            if y<460 {place(Art.base,i,j,.zero);return}
            let inner=smoothstep(448,483,x)*smoothstep(794,754,x)
            if inner<0.01 {
                if edge-y>2 || top.w<236 {place(Art.base,i,j,.zero)}
                return
            }
            let left=guide(Silhouette.bodyLeft,y), right=guide(Silhouette.bodyRight,y)
            let distance=min(x-left,right-x)
            let hair=hairFill(x,y)
            let neck=blend(Ink(221,159,170,255),Ink(247,197,203,255),smoothstep(68,27,abs(x-623)))
            let neckEdge=blend(neck,Ink(90,47,81,254),0.95*falloff(distance,1.18))
            let backing=blend(hair,neckEdge,smoothstep(-1.6,0.05,distance))
            if y<564 {
                place(Art.base,i,j,.zero)
            } else {
                let fill=blend(hair,backing,smoothstep(568,585,y))
                place(Art.base,i,j,fill)
            }
        }
        // The short cast shadow has its own plane. The upper part is hidden
        // under the face, continuing it upward avoids a gap on a small nod.
        pixels(Art.shadow) { i,j,x,y in
            let left=guide(Silhouette.bodyLeft,y), right=guide(Silhouette.bodyRight,y)
            let dist=min(x-left,right-x)
            let mask=smoothstep(4,15,dist)*smoothstep(626,648,y)*(1-smoothstep(707,726,y))
            if mask<=0 {return}
            let light=original(max(564,min(684,i)),732)
            let fill=blend(Ink(239,189,198,255),light,smoothstep(642,719,y))
            extract(Art.shadow,i,j,mask,fill)
        }
        pixels(Art.torso) { i,j,x,y in
            let left=guide(Silhouette.bodyLeft,y), right=guide(Silhouette.bodyRight,y)
            let leftShelf=x>315 && x<547 && y>723 && y<866
            let rightShelf=x>701 && x<920 && y>723 && y<866
            let shelf=leftShelf || rightShelf
            let line=x<620 ? Silhouette.shoulderR:Silhouette.shoulderL
            let margin=shelf ? y-guide(line,x):min(x-left,right-x)
            let weight=smoothstep(-3.9,-1.65,margin)
            if weight<=0 {return}
            let real=base(i,j)
            if real.w<1 {return}
            let sampleX=x<620 ? Int(left)-12:Int(right)+12
            let sx=x+(x<620 ? 1.0 : -1.0)*0.53*clamp(margin,0,40)
            let sampleY=Int(clamp(guide(line,sx)-6,646,851))
            let continuation=shelf ? base(Int(sx),sampleY):base(sampleX,j)
            let fallback=hairFill(x,y)
            let extra=blend(continuation,fallback,smoothstep(2,38,margin))
            let padding=extra.w<249 ? hairFill(x,y):extra
            extract(Art.torso,i,j,weight,padding)
        }
        pixels(Art.rear) { i,j,_,_ in place(Art.rear,i,j,base(i,j)) }
    }

    func separateLayers() {
        cutCurls()
        cutPins()
        cutAccessories()
        cutJewels()
        cutFringe()
        cutHeadAndTorso()
        cutLongHair()
        divideBangs()
    }
}
