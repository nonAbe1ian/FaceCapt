import Foundation

extension Art {
    static let ahogeArc=Patch(369,0,245,184,1048,2068)
    static let ahogeTip=Patch(369,0,245,184,1308,2068)
    static let topPetal=Patch(688,0,172,244,1568,2068)
    static let sidePetal=Patch(860,300,233,166,1750,2068)
    static let shortTie=Patch(839,324,89,299,1992,2068)
    static let longTie=Patch(853,315,201,312,2091,2068)
    static let bowKnot=Patch(746,171,177,207,2304,2068)

    func splitAhoge() {
        jointSplit(Art.antenna,Art.ahogeArc) { x,y in
            max(smoothstep(489,459,x),smoothstep(141,104,y))
        }
        jointSplit(Art.ahogeArc,Art.ahogeTip) { x,y in
            smoothstep(465,511,x)*smoothstep(112,94,y)
        }
    }
    func cutBow() {
        // The brooch, pink bow, two white petals, two trailing strips and
        // the pink lock behind the tails each keep their own silhouettes.
        let knot=CutPath(761,218).curve(767,211,778,205,798,194)
           .curve(817,175,828,229,830,262)
           .curve(839,252,844,271,848,278)
           .curve(862,282,886,298,897,320)
           .curve(895,337,869,350,855,359)
           .curve(842,353,842,323,838,310)
           .line(834,292).line(826,286).line(822,273)
           .curve(793,254,779,245,761,218)
           .matte(Art.bowKnot)
        peel(Art.base,Art.bowKnot,knot)
        let bow=CutPath(799,215)
           .curve(840,155,879,111,942,148)
           .curve(989,185,1033,273,1012,318)
           .curve(995,349,995,361,955,362)
           .curve(912,363,886,346,879,334)
           .line(810,264).matte(Art.ribbon)
        peel(Art.base,Art.ribbon,bow)
        let top=CutPath(692,121).line(700,0).line(821,0).line(857,112)
           .curve(841,142,843,192,810,229)
           .line(778,224)
           .curve(744,205,719,164,690,149).matte(Art.topPetal)
        peel(Art.base,Art.topPetal,top)
        let petal=CutPath(875,324)
           .line(1014,321).line(1086,372).line(1086,456)
           .line(972,457)
           .curve(944,449,933,421,910,390)
           .curve(901,368,898,355,875,340)
           .matte(Art.sidePetal)
        peel(Art.base,Art.sidePetal,petal)
        let outer=CutPath(876,336)
           .curve(911,350,952,419,959,443)
           .curve(986,482,1027,532,1026,585)
           .curve(1018,565,985,538,982,519)
           .curve(995,548,1004,567,1010,596)
           .line(972,582).line(942,605)
           .curve(921,529,918,492,903,459)
           .curve(932,429,896,379,876,336)
           .matte(Art.longTie)
        peel(Art.base,Art.longTie,outer) {_,y in smoothstep(349,417,y)}
        let inner=CutPath(850,349)
           .curve(878,358,884,430,899,487)
           .line(913,563).line(897,574).line(877,606)
           .curve(871,571,875,527,870,492)
           .curve(860,434,845,400,850,349)
           .matte(Art.shortTie)
        peel(Art.base,Art.shortTie,inner) {_,y in smoothstep(504,542,y)}
    }
}

func hairOrnaments(_ rig:Puppet,_ hair:Int) {
    // Never hinge a rectangular cut at its centre. The two pivots are the
    // actual attachment and the bend near the top of the drawn curve.
    for (id,part) in [("AhogeRoot",Art.antenna),("AhogeArc",Art.ahogeArc),("AhogeTip",Art.ahogeTip)] {
        rig.layer(id,.bangs,parent:hair,tile:part.tile,grid:(27,21),axes:[.antenna,.antennaEnd]) { u,v,p in
            let q=part.point(u,v),origin=V(482,150),elbow=V(494,16)
            let base=max(smoothstep(477,429,q.x),smoothstep(129,46,q.y))
            let tip=smoothstep(480,571,q.x)*smoothstep(117,88,q.y)
            let swing=0.095*base*p[.antenna]
            let sway=(p[.antennaEnd]-0.36*p[.antenna])*0.116*tip
            let moved=elbow+rotate(q-elbow,sway)
            return origin+rotate(moved-origin,swing)
        }
    }
    for (name,part) in [("RibbonNear",Art.shortTie),("RibbonFar",Art.longTie)] {
        rig.layer(name,.bow,parent:hair,tile:part.tile,grid:(14,23),axes:[.ribbon,.tail]) { u,v,p in
            let q=part.point(u,v)
            let d=smoothstep(491,615,q.y)
            let far=smoothstep(414,600,q.y)
            let root=V(885,390)
            let s=part.x==Art.shortTie.x ? 0.020*d:0.048*far
            return root+rotate(q-root,-s*(p[.tail]-0.23*p[.ribbon]))
        }
    }
    rig.layer("RibbonSidePetal",.bow,parent:hair,tile:Art.sidePetal.tile,grid:(14,10),
              axes:[.ribbon,.plume]) { u,v,p in
        let q=Art.sidePetal.point(u,v),base=V(901,357)
        return base+rotate(q-base,0.048*(p[.ribbon]-0.82*p[.plume])*smoothstep(922,1063,q.x))
    }
    rig.layer("RibbonTopPetal",.bow,parent:hair,tile:Art.topPetal.tile,grid:(12,16),
              axes:[.plume]) { u,v,p in
        let q=Art.topPetal.point(u,v),base=V(797,208)
        return base+rotate(q-base,0.047*p[.plume]*smoothstep(172,63,q.y))
    }
    rig.layer("HairRibbon",.bow,parent:hair,tile:Art.ribbon.tile,grid:(26,38),axes:[.ribbon]) { u,v,p in
        let q=Art.ribbon.point(u,v),root=V(834,273)
        let follow=smoothstep(41,156,hypot(q.x-root.x,q.y-root.y))
        return root+rotate(q-root,0.044*follow*p[.ribbon])
    }
    rig.layer("RibbonKnot",.bow,parent:hair,tile:Art.bowKnot.tile,grid:(12,14)) {u,v,_ in Art.bowKnot.point(u,v)}
}
