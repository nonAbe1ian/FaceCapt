import Foundation

extension Traces {
    static let curlR=CutPath(438,594)
        .curve(453,638,487,632,512,678)
        .curve(523,700,523,708,509,716)
        .curve(502,687,449,665,438,612)
        .curve(436,651,442,665,441,687)
        .curve(447,701,470,706,486,716)
        .curve(477,714,450,713,450,726)
        .curve(450,733,449,739,451,744)
        .curve(448,755,448,761,452,766)
        .curve(444,764,448,783,470,788)
        .curve(489,804,472,810,456,820)
        .curve(449,825,448,831,450,835)
        .curve(445,849,457,861,476,857)
        .line(475,872)
        .curve(441,888,447,932,471,916)
        .curve(454,921,454,907,474,896)
        .curve(473,926,493,944,511,931)
        .curve(490,940,481,912,483,895)
        .curve(514,898,522,873,498,856)
        .curve(490,848,511,852,516,828)
        .curve(521,808,521,790,512,776)
        .curve(530,756,505,732,511,718)
        .curve(540,702,503,657,491,643)
        .line(486,594).line(472,594).line(476,634)
        .curve(463,622,451,608,448,594)
        .hole(452,728)
        .curve(468,700,525,731,500,759)
        .curve(489,748,452,735,452,728)
        .hole(504,760)
        .curve(511,752,512,742,509,733)
        .curve(520,747,522,757,510,766)
        .hole(499,868)
        .curve(503,870,509,873,508,880)
        .line(506,886).line(502,875)
        .matte(Art.ringR)
    static let curlL=CutPath(758,590)
        .curve(742,617,731,630,730,664)
        .curve(719,698,723,716,717,722)
        .curve(702,755,715,756,728,762)
        .curve(722,783,725,792,742,802)
        .curve(713,829,712,847,728,857)
        .curve(720,895,730,896,741,896)
        .curve(736,919,742,936,761,936)
        .curve(779,938,791,917,784,911)
        .curve(779,908,772,906,771,904)
        .curve(799,907,804,884,788,872)
        .line(777,866)
        .curve(788,858,783,838,772,831)
        .curve(786,822,795,803,783,782)
        .curve(775,774,765,774,749,763)
        .curve(807,730,813,748,800,702)
        .curve(810,690,796,670,796,670)
        .curve(804,689,756,693,735,741)
        .curve(742,685,785,681,801,631)
        .curve(808,616,813,598,812,589)
        .line(790,588).curve(785,610,777,614,760,632)
        .line(765,591)
        .hole(731,704)
        .curve(727,719,733,732,728,751)
        .curve(713,740,719,717,731,704)
        .hole(768,838)
        .curve(787,843,773,858,768,862)
        .curve(753,854,737,846,763,838)
        .hole(763,903)
        .curve(788,904,775,926,762,926)
        .curve(753,926,743,903,763,903)
        .matte(Art.ringL)
}

extension Art {
    static let castR=Patch(397,512,143,444,2496,2068)
    static let castL=Patch(676,512,190,444,2655,2068)
    static let coilR=Patch(397,512,143,444,2860,2068)
    static let coilL=Patch(676,512,190,444,3018,2068)

    /// Continue the actual painted blue fibres under a pink curl. Reflect the
    /// clean strip at the neck, preserving its irregular streaks at the seam.
    func hairFill(_ x:Double,_ y:Double) -> Ink {
        func reflect(_ t:Double,_ low:Double,_ high:Double) -> Int {
            let r=high-low
            let a=abs(t-low).truncatingRemainder(dividingBy:2*r)
            return Int(low+min(a,2*r-a))
        }
        let r=x<620
        let row=reflect(y,666,r ? 742:729)
        let column=reflect(x+0.13*(y-Double(row)),r ? 525:693,r ? 550:709)
        let sample=original(column,row)
        let b=original(reflect(x+y*0.035,r ? 524:693,r ? 552:710),reflect(y+16,674,732))
        return blend(sample,b,0.22)
    }

    func cutCurls() {
        for right in [true,false] {
            let outline=right ? Traces.curlR:Traces.curlL
            let patch=right ? Art.ringR:Art.ringL
            let shadow=right ? Art.castR:Art.castL
            let rows=right ? Silhouette.leftBounds:Silhouette.rightBounds
            let ll=rows.map { V($0.0,$0.1) }, rr=rows.map { V($0.0,$0.2) }
            let shoulder=right ? Silhouette.shoulderR:Silhouette.shoulderL
            pixels(patch) {i,j,x,y in
                if y<598 || y>946 {return}
                let edge=min(x-guide(ll,y),guide(rr,y)-x)
                if edge<=0 {return}
                let feather=smoothstep(0,3,edge)*smoothstep(945,937,y)*smoothstep(598,622,y)
                let dist=y-guide(shoulder,x)
                let old=original(i,j)
                let blue=smoothstep(-39,-14,old.x-old.z)*smoothstep(102,175,old.x)
                let trace=outline.at(i,j)
                let fringe=trace>0 ? trace:max(outline.at(i-1,j),outline.at(i+1,j))*0.28
                let pink=max(smoothstep(11,29,old.z-old.y),smoothstep(239,181,old.x))
                let inside=mix(max(blue,0.63*trace),max(trace,fringe*pink),smoothstep(712,762,y))
                let hair=hairFill(x,y)
                let at=Int(clamp(y,782,933))
                let col=original(right ? 532:709,at)
                let pale=blend(Ink(247,210,215,253),Ink(253,230,231,253),smoothstep(772,849,y))
                let skin=blend(pale,col,0.79)
                let revealed=blend(hair,skin,smoothstep(-0.5,1.1,dist))
                let fill=blend(revealed,Ink(78,29,60,253),0.82*falloff(dist,1.18))
                // Under the curl, no trace of its previous position may
                // remain on the blue plate, including its dark edges.
                let recede=smoothstep(-0.5,-6,dist)
                let near=max(fringe,outline.at(i,j-2),outline.at(i,j+2),outline.at(i-2,j),outline.at(i+2,j))
                let highlight=smoothstep(2,10,old.y-skin.y)
                let rim=max(highlight,pink)*near*smoothstep(-1,4,dist)
                let edgeInk=smoothstep(12,32,old.z-old.y)*smoothstep(0,1.5,near)
                let cut=clamp(max(inside,rim,edgeInk)*feather)
                if recede>0 {
                    let depth=max(cut,recede*feather)
                    separate(patch,i,j,max(0.003,cut),blend(old,fill,depth))
                    return
                }
                if cut>0 {
                    separate(patch,i,j,cut,blend(old,fill,cut))
                }
                // Only the layer clipped to the body receives skin shadows.
                // Never pick up the shoulder line or strap when the curl swings.
                if dist>2 && cut<1 {
                    let color=base(i,j)
                    let hue=clamp((color.z-color.y-0.5)/12)
                    let dark=smoothstep(3,22,skin.y-color.y)
                    let onSkin=right ? smoothstep(445,454,x):smoothstep(800,793,x)
                    let lace=right ? max(smoothstep(938,928,y),smoothstep(460,473,x)):smoothstep(944,935,y)
                    let w=smoothstep(2,6,dist)*feather*onSkin*lace
                    let shade=max(hue*0.74,dark,near)*w
                    if shade>0 {
                        let alpha=shade*clamp(0.12+(skin.y-color.y)/214,0.09,0.61)
                        separate(shadow,i,j,alpha,blend(color,skin,w))
                    }
                }
            }
            jointSplit(patch,right ? Art.coilR:Art.coilL) {x,y in
                smoothstep(737,758,y+(x-(right ? 483:755))*(right ? -0.45:0.43))
            }
        }
    }
}
