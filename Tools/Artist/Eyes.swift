import Foundation

/// Traces in the original painting. A and B are in screen order. Using the
/// existing asymmetric contours is essential to keep the character's expression.
struct Eye {
    let leftOnScreen: Bool
    let top, bottom, roof, crease: [V]
    let side: String
    let x0,x1,cx,cy: Double
    let lid,liner,under,white,iris,fold:Patch
    var axis:Axis { leftOnScreen ? .eyeR:.eyeL }

    init(_ a:Bool) {
        leftOnScreen=a
        let x=a ? 420:640, y=a ? 450:442, u=a ? 1250:1450
        lid=Patch(x,y,172,96,u,12)
        liner=Patch(x,y,172,96,u,126)
        under=Patch(x,y,172,96,u,240)
        fold=Patch(x,y,172,96,u,354)
        white=Patch(x,y,172,96,u,468)
        iris=Patch(x,y,172,96,u,582)
        side=a ? "R":"L"
        if a {
            cx=523.5; cy=500.3; x0=468.5; x1=572
            top = [V(429,502),V(449,504),V(461,506),V(468.5,504),V(474,501.2),V(480,498.5),
                V(488,495.5),V(495,493),V(502,491.5),V(511,490),V(519,489.6),V(526,489.9),
                V(533,490.6),V(540,492.3),V(547,494.5),V(553,497),V(560,500),V(567,503.7),V(572,506.3)]
            bottom = [V(468.5,504),V(472,510),V(476,516),V(480,519),V(487,521.6),V(494,522.7),
                V(501,523.1),V(508,522.4),V(516,521.2),V(524,520),V(532,518.9),V(540,518),V(548,517.4),
                V(555,517.1),V(562,515.3),V(568,510.9),V(572,506.3)]
            roof=[V(427,499),V(439,497),V(446,496.3),V(449,489.1),V(455,487.7),V(458,484.8),
                  V(465,484),V(469,476.8),V(475,477.4),V(480,479.5),V(488,478.2),V(497,478),
                  V(511,475.6),V(522,476.8),V(535,478.6),V(544,480.6),V(557,482),V(562,490),
                  V(569,498),V(574,505)]
            crease=[V(465,479),V(475,474),V(485,471),V(504,468),V(520,467),V(534,469),V(548,473),V(566,483)]
        } else {
            cx=701; cy=492.5; x0=655; x1=755
            top=[V(655,500.2),V(660,496.3),V(668,491.7),V(675,488.6),V(683,485.8),V(690,483.7),
                 V(696,482.3),V(704,481.3),V(711,481.2),V(718,481.9),V(727,483.1),V(733,484.3),
                 V(740,486.1),V(748,489.2),V(755,491.7),V(766,491),V(790,485)]
            bottom=[V(655,500.2),V(660,504),V(665,507.3),V(672,511),V(681,512),V(693,512.4),
                    V(705,512.7),V(716,513.3),V(723,513.7),V(731,513.2),V(737,511.5),V(744,508),
                    V(750,502),V(755,491.7)]
            roof=[V(652,501),V(659,490),V(667,481),V(676,477),V(688,473),V(700,468.6),
                  V(708,465.1),V(713,465.1),V(717,468),V(722,464.5),V(728,468),V(739,470),
                  V(746,469),V(751,467),V(755,467.5),V(758,474),V(771,471.5),V(775,472),
                  V(780,480.7),V(794,481)]
            crease=[V(655,488),V(667,474),V(682,465),V(695,462),V(712,460),V(734,460),V(751,468)]
        }
    }
    // Independently traced closed and joyful eyelid centers on the two cels.
    var relaxed:[V] {
        if leftOnScreen {
            return [V(440,511),V(456,512),V(470,514),V(485,517),V(500,519),V(516,519),
                    V(530,517),V(545,513),V(560,508),V(573,504)]
        }
        return [V(652,503),V(665,505),V(680,510),V(696,513),V(711,515),V(725,514),
                V(739,512),V(752,507),V(765,505),V(780,502)]
    }
    var joyful:[V] {
        if leftOnScreen {
            return [V(440,511),V(456,512),V(470,512),V(485,506),V(501,501),V(516,498),
                    V(530,499),V(545,502),V(560,507),V(573,513)]
        }
        return [V(652,512),V(665,505),V(678,499),V(691,495),V(706,493),V(720,494),
                V(737,498),V(753,504),V(766,502),V(780,496)]
    }
    var happy:Patch { Patch(lid.x,lid.y,lid.w,lid.h,lid.ax,700) }
    var sleep:Patch { Patch(lid.x,lid.y,lid.w,lid.h,lid.ax,816) }
    var cutStart:Double { Double(lid.x)+4 }
    var cutEnd:Double { Double(lid.x+lid.w)-4 }
    var wing:[V] {
        if leftOnScreen { return [V(429,500.8),V(443,504.0),V(454,506.2),V(462,511.8),V(472,518.4),V(480,521.5)] }
        return [V(745,508.2),V(754,501.3),V(763,494.0),V(777,489.3),V(794,482.4)]
    }

    func target(_ x:Double,_ p:Pose) -> (upper:Double,lower:Double,closed:Double) {
        let joy=smoothstep(0.16,0.83,p[.form])
        let bridge=mix(guide(relaxed,x),guide(joyful,x),joy)
        let k=max(0,(p[axis]-0.033)/0.967)
        let top0=guide(top,x)
        let lo0=guide(bottom,x)
        let wave=sin(.pi*clamp((x-x0)/(x1-x0)))
        let rim=bridge+4.9*wave
        let hi=mix(rim,top0,k)-joy*1.1*wave*clamp(k)
        let lo=mix(rim,lo0,k)-joy*4.5*wave*clamp(k)
        return (hi,lo,bridge)
    }

    func cut(_ art:Art) {
        let screenA=leftOnScreen
        let outside=wing,closedLid=relaxed,smileLid=joyful
        art.pixels(lid) { i,j,x,y in
            let hi=guide(top,x), lo=guide(bottom,x)
            let outer=screenA ? x0-x:x-x1
            let inner=screenA ? x-x1:x0-x
            let orig=art.original(i,j)
            let inside = x>=x0 && x<=x1
            let toEdge=clamp((screenA ? 535-x:x-700)/72)
            var skin=blend(Ink(252,229,232,255),Ink(249,210,216,255),toEdge)
            skin=blend(skin,Ink(247,179,203,255),smoothstep(-3,16,outer))
            let weight=smoothstep(-2,4,x-cutStart)*smoothstep(-2,4,cutEnd-x) *
                       smoothstep(0,9,y-Double(lid.y))*smoothstep(0,9,Double(lid.y+lid.h)-y)
            if weight <= 0 { return }
            let outsideEdge=guide(outside,x)
            let roofY=guide(roof,x)
            let sleepY=guide(closedLid,x)
            let limit=weight*smoothstep(40,36,outer)*smoothstep(4,0,inner)
            let topEdge=smoothstep(-1.8,0.8,y-roofY)
            let underY=inside ? lo:outsideEdge
            let bottomEdge=1-smoothstep(inside ? 7:0.7,inside ? 13:2.2,y-underY)
            let total=topEdge*bottomEdge*limit
            // Extend only the lid's own underpaint. The original bangs and
            // crease above it stay pinned even at full closure.
            let clean=art.variation(i,j,false)
            let plain=smoothstep(10,18,sleepY-y)
            let underpaint=blend(skin,clean,plain*(0.87+0.13*smoothstep(-3,7,outer)))
            if total>0 {
                let up=inside ? smoothstep(1.9,0.4,y-hi):1
                let low=inside ? smoothstep(-2.0,-0.4,y-lo):0
                let rip=blend(orig,underpaint,total)
                if up==1 {
                    art.separate(liner,i,j,total,rip)
                } else if low==1 {
                    art.separate(under,i,j,total,rip)
                } else {
                    art.place(Art.base,i,j,rip)
                    if up>0 {art.place(liner,i,j,orig*(up*total))}
                    if low>0 {art.place(under,i,j,orig*(low*total))}
                }
                // Both strips have a one-pixel bleed at the shared corner.
                if abs(outer)<1.55 && y<outsideEdge {
                    art.place(liner,i,j,orig*total)
                    if y>=hi-0.5 { art.place(under,i,j,orig*total) }
                }
            }
            if inside && y>=hi-2 && y<=lo+2 {
                let z=clamp((y-hi)/max(1,lo-hi))
                let fill=blend(Ink(180,167,192,255),Ink(247,240,245,255),smoothstep(0.01,0.48,z))
                art.place(white,i,j,blend(orig,fill,1-smoothstep(30,33.5,abs(x-cx))))
            }
            if abs(x-cx)<35 && abs(y-cy)<36 {
                let dx=(x-cx)/32, dy=(y-cy)/31
                // The laminated dark rim belongs to the stationary eyelid.
                // Extend clean colour under it to allow an independent gaze.
                let sy=max(Int(ceil(hi+0.6)),min(Int(floor(lo-1.8)),j))
                let visible=sy==j
                var ink = visible ? orig : art.original(i,sy)
                if !visible && y<hi { ink=blend(ink,Ink(52,30,88,255),0.7*smoothstep(0,9,hi-y)) }
                if !visible && y>lo { ink=blend(ink,Ink(134,80,190,255),smoothstep(0,8,y-lo)) }
                let irisAlpha=visible ? 1-smoothstep(32,34.6,abs(x-cx)):1-smoothstep(0.98,1.08,dx*dx+dy*dy)
                art.place(iris,i,j,ink*irisAlpha)
            }
            // The alternate art only occurs in the tiny lid area. Soft edges
            // lie over matching strands, outside the maximum distance swept.
            let cover=weight*smoothstep(39,29,outer)*smoothstep(3,-2,inner)
            if cover>0 {
                let happyY=guide(smileLid,x)
                let a=1-smoothstep(8.7,14.0,abs(y-happyY))
                let b=1-smoothstep(9.0,14.5,abs(y-sleepY))
                art.place(happy,i,j,art.variation(i,j,true)*(cover*a))
                art.place(sleep,i,j,clean*(cover*b))
            }
        }
    }

    func bind(_ rig:Puppet,_ parent:Int) {
        let motion:[Axis]=[axis,.form]
        let mask=rig.layer("Sclera"+side,.eyes,parent:parent,tile:white.tile,grid:(46,5),
                           axes:motion,opacity:{ smoothstep(0.04,0.114,$0[axis]) }) { u,v,p in
            let x=mix(x0,x1,u)
            let t=target(x,p)
            return V(x,mix(t.upper-0.65,t.lower+0.65,v))
        }
        rig.meshes[mask].uv=Grid(cols:46,rows:5).coords.map { point in
            let x=mix(x0,x1,point.x)
            let y=mix(guide(top,x)-0.65,guide(bottom,x)+0.65,point.y)
            return white.tile.uv((x-Double(white.x))/Double(white.w),(y-Double(white.y))/Double(white.h))
        }
        rig.layer("Iris"+side,.eyes,parent:parent,tile:iris.tile,grid:(9,6),mask:mask,
                  axes:[.eyeX,.eyeY,axis],opacity:{ smoothstep(0.04,0.114,$0[axis]) }) { u,v,p in
            iris.point(u,v)+V(p[.eyeX]*10,-p[.eyeY]*5.5+1.9*(1-p[axis]))
        }
        for upper in [true,false] {
            let patch=upper ? liner:under
            rig.layer((upper ? "UpperLash":"LowerLash")+side,.eyes,parent:parent,tile:patch.tile,
                      grid:(57,4),axes:motion,opacity:{ p in
                upper ? smoothstep(0.0,0.074,p[axis]):smoothstep(0.052,0.32,p[axis])
            }) { u,v,p in
                let pt=patch.point(u,v)
                let x=pt.x
                let ref=upper ? guide(top,x):guide(bottom,x)
                let t=target(x,p)
                let dst=upper ? t.upper:t.lower
                // A column translates without changing ink thickness. No
                // independent freeform stretching of the surrounding skin.
                return V(x,pt.y+dst-ref)
            }
        }
        for smile in [false,true] {
            let patch=smile ? happy:sleep
            let line=smile ? joyful:relaxed
            rig.layer((smile ? "EyeSmile":"EyeClose")+side,.eyes,parent:parent,tile:patch.tile,
                      grid:(32,14),axes:motion,opacity:{ p in
                let blend=smoothstep(0.16,0.83,p[.form])
                // The bottom closed cel stays opaque while the other fades over it.
                return (1-smoothstep(0.044,0.113,p[axis]))*(smile ? blend:1)
            }) { u,v,p in
                let point=patch.point(u,v)
                let y=guide(line,point.x)
                let warp=target(point.x,p).closed-y
                return V(point.x,point.y+warp)
            }
        }
    }
}
