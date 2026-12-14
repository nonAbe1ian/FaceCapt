import Foundation

extension Art {
    static let fringeR=Patch(366,140,462,440,8,2570)
    static let fringeL=Patch(366,140,462,440,484,2570)
    static let cheekLockR=Patch(296,330,250,268,961,2570)
    static let cheekLockL=Patch(690,323,244,280,1228,2570)
    static let crownR=Patch(220,0,356,722,1488,2570)
    static let crownL=Patch(626,0,474,722,1860,2570)
    static let headband=Patch(433,192,328,134,2350,2570)
    static let brooch=Patch(738,274,132,167,2692,2570)
    static let floating=Patch(243,150,269,257,2837,2570)
    static let outer=Patch(242,334,169,283,3120,2570)

    func cutPins() {
        let pin=CutPath(744,391)
            .line(764,394).curve(758,353,780,332,803,342)
            .line(813,339).line(804,315).line(821,331)
            .curve(829,320,836,305,839,285)
            .curve(841,308,839,322,832,340)
            .line(855,347).line(832,352).line(839,374).line(826,361)
            .curve(835,400,812,427,784,420)
            .line(770,429).line(773,411).line(765,398)
            .line(756,403).line(755,397)
            .matte(Art.brooch)
        peel(Art.base,Art.brooch,pin)
        // Five connected charcoal figures and the narrow band between them.
        pixels(Art.headband) {i,j,x,y in
            let d=(x-594)/151
            let arc=232+46*d*d
            let dark=base(i,j)
            let cut=smoothstep(157,76,dark.y)*smoothstep(39,25,abs(y-arc)) *
                smoothstep(442,461,x)*smoothstep(749,728,x)
            if cut==0 {return}
            let hair=blend(original(i,Int(arc-39)),original(i,Int(arc+42)),(y-arc+39)/81)
            extract(Art.headband,i,j,cut,hair)
        }
        // A large free arch on the viewer's left and its shorter neighbour.
        let up=CutPath(481,158)
            .curve(389,188,256,277,261,348)
            .curve(263,394,318,382,327,374)
            .curve(306,373,283,339,340,275)
            .curve(382,230,421,198,481,158)
            .matte(Art.floating)
        peel(Art.base,Art.floating,up) {x,y in smoothstep(181,243,y)*smoothstep(387,365,y)}
        let short=CutPath(323,372)
            .curve(278,410,228,499,299,542)
            .line(330,552).curve(286,528,257,465,326,374)
            .matte(Art.outer)
        peel(Art.base,Art.outer,short) {x,y in smoothstep(370,412,y)*smoothstep(543,510,y)}
    }

    func divideBangs() {
        let rightLine=[V(295,543),V(343,536),V(361,536),V(390,523),V(448,506),V(501,498)]
        let leftLine=[V(296,595),V(348,605),V(396,621),V(426,635),V(466,652),V(506,676)]
        jointSplit(Art.fringe,Art.fringeR) { x,y in smoothstep(7,-7,x-guide(rightLine,y)) }
        jointSplit(Art.fringe,Art.fringeL) { x,y in smoothstep(-7,7,x-guide(leftLine,y)) }
        jointSplit(Art.wispR,Art.cheekLockR) { x,y in
            smoothstep(395,429,x)*smoothstep(473,511,y)
        }
        jointSplit(Art.wispL,Art.cheekLockL) { x,y in
            smoothstep(829,795,x)*smoothstep(472,505,y)
        }
        let sideR=[V(107,554),V(146,530),V(192,498),V(256,459),V(334,435),V(484,451),V(582,469)]
        let sideL=[V(107,646),V(150,647),V(193,684),V(267,736),V(334,759),V(485,774),V(559,755)]
        jointSplit(Art.crown,Art.crownR) { x,y in smoothstep(9,-9,x-guide(sideR,y)) }
        jointSplit(Art.crown,Art.crownL) { x,y in smoothstep(-9,9,x-guide(sideL,y)) }
    }
}

func crownLayers(_ rig:Puppet,_ root:Int) {
    func fixed(_ name:String,_ patch:Patch,_ grid:(Int,Int)) {
        rig.layer(name,.back,parent:root,tile:patch.tile,grid:grid) {u,v,_ in patch.point(u,v)}
    }
    fixed("Crown",Art.crown,(44,36))
    for (name,part,axis) in [("CrownR",Art.crownR,Axis.fringeR),("CrownL",Art.crownL,Axis.fringeL)] {
        rig.layer(name,.back,parent:root,tile:part.tile,grid:(24,38),axes:[axis]) {u,v,p in
            let q=part.point(u,v)
            let k=smoothstep(209,320,abs(q.x-620))*smoothstep(198,359,q.y)*smoothstep(539,404,q.y)
            return q+V(p[axis]*1.85*k,0)
        }
    }
    for (name,part,top) in [("FlyawayHigh",Art.floating,true),("FlyawayLow",Art.outer,false)] {
        rig.layer(name,.bangs,parent:root,tile:part.tile,grid:(16,18),axes:[.fibreR,.fringeR]) {u,v,p in
            let q=part.point(u,v)
            let k=top ? smoothstep(394,272,q.x)*smoothstep(374,328,q.y):
                        smoothstep(404,456,q.y)*smoothstep(531,488,q.y)
            return q+V((3.1*p[.fibreR]+1.4*p[.fringeR])*k,0)
        }
    }
}

func foreheadLayers(_ rig:Puppet,_ hair:Int,_ head:Int) {
    for right in [true,false] {
        let axis:Axis=right ? .fringeR:.fringeL
        let tip:Axis=right ? .templeR:.templeL
        let sign=right ? -1.0:1.0
        let side=right ? "R":"L"
        for cheek in [false,true] {
            let patch=right ? (cheek ? Art.cheekLockR:Art.wispR):(cheek ? Art.cheekLockL:Art.wispL)
            rig.layer((cheek ? "CheekLock":"Temple")+side,.bangs,parent:hair,tile:patch.tile,
                      grid:(22,24),axes:[axis,tip,.yaw]) {u,v,p in
                let q=patch.point(u,v)
                let weight=smoothstep(471,564,q.y)*smoothstep(219,116,abs(q.x-620))
                var shift=weight*(p[axis]*3.7-0.077*p[.yaw])
                if cheek {
                    let free=smoothstep(507,562,q.y)*smoothstep(194,127,abs(q.x-620))
                    shift+=free*3.3*p[tip]
                } else {
                    let free=smoothstep(391,493,q.y)*smoothstep(548,498,q.y)*smoothstep(192,241,abs(q.x-620))
                    shift+=free*2.5*p[tip]
                }
                return q+V(shift,shift*sign*0.24)
            }
        }
    }
    for (name,patch,axis) in [("FringeR",Art.fringeR,Axis.fringeR),("FringeL",Art.fringeL,Axis.fringeL),
                              ("Forelock",Art.fringe,Axis.fringe)] {
        let extra:[Axis]=axis == .fringe ? []:[axis]
        rig.layer(name,.bangs,parent:head,tile:patch.tile,grid:(36,32),axes:[.fringe,.yaw,.pitch]+extra) {u,v,p in
            let q=patch.point(u,v)
            let root=smoothstep(303,524,q.y)
            let inner=smoothstep(461,535,q.x)*smoothstep(796,677,q.x)
            var shift=(p[.fringe]*4.2+p[.yaw]*0.137)*root*inner
            if axis != .fringe {
                let free=smoothstep(382,487,q.y)*smoothstep(807,713,q.x)
                shift+=free*2.38*p[axis]
            }
            return q+V(shift,-shift*0.17-p[.pitch]*0.028*root*inner)
        }
    }
    rig.layer("Headband",.gems,parent:hair,tile:Art.headband.tile,grid:(24,11)) {u,v,_ in Art.headband.point(u,v)}
}

