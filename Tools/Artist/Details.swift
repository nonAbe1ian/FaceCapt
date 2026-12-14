import Foundation

let eyes=[Eye(true),Eye(false)]
let lipLine=[V(586,610.5),V(590,611.8),V(596,613.3),V(604,614.0),V(614,614.4),
                     V(626,614.3),V(634,613.5),V(641,612.6),V(647,611.3),V(654,608.5)]

struct Brow {
    let patch:Patch, axis:Axis, nodes:[V]
    func cut(_ art:Art) {
        // Follow the hairline through the brow, instead of transporting
        // pixels from the fringe as the arch moves. Two rows outside the
        // pigment give the missing underpaint, including the original ink
        // of a strand. Keep only the extra colour of the brow on this cel.
        let tangent = axis == .browR
            ? [V(439,0.12),V(456,0.03),V(474,-0.06),V(491,-0.30),
               V(503,-0.36),V(520,0),V(541,0.16),V(565,0.26)]
            : [V(642,0.30),V(652,0.48),V(669,0.88),V(686,0.96),
               V(712,0.92),V(746,0.81),V(763,0.86)]
        art.pixels(patch) { i,j,x,y in
            let a=nodes.first!.x,b=nodes.last!.x,h=guide(nodes,x)
            let width=axis == .browR ? mix(2.95,5.20,smoothstep(449,503,x)):mix(4.42,2.6,smoothstep(710,752,x))
            let extent=smoothstep(a-2.6,a+1,x)*smoothstep(b+3,b-1,x)
            let mask=(1-smoothstep(width,width+1.7,abs(y-h)))*extent
            guard mask>0 else {return}
            let slope=guide(tangent,x)
            func row(_ dy:Double)->Ink {
                let v=Int((h+dy).rounded(.down))
                let u=Double(i)+slope*(Double(v-j))
                let l=Int(u.rounded(.down))
                return blend(art.original(l,v),art.original(l+1,v),u-Double(l))
            }
            let radius=width+2.7
            let upper=row(-radius),lower=row(radius)
            let through=blend(upper,lower,0.5+(y-h)/(2*radius))
            let original=art.original(i,j)
            let darkness=through.y-original.y
            let skin=smoothstep(201,221,min(upper.y,lower.y))
            let weight=mask*mix(smoothstep(-1,7,darkness),1,skin)
            guard weight>0 else {return}
            let under=blend(original,through,weight)
            let opacity=weight*clamp(darkness/155,0.015,0.78)
            art.separate(patch,i,j,opacity,under)
        }
    }
}
private let brows=[
    Brow(patch:Art.leftBrow,axis:.browR,nodes:[V(443,441.7),V(453,436.4),V(466,430.7),V(479,426.9),
        V(495,422.6),V(509,419.85),V(524,418.55),V(538,418.65),V(549,419.7),V(563,423.2)]),
    Brow(patch:Art.rightBrow,axis:.browL,nodes:[V(652,418.9),V(661,416.1),V(674,414.2),V(687,413),
        V(704,413.4),V(721,415.1),V(739,418.6),V(753,421.9),V(761,424.3)])
]

func cutFace(_ art:Art) {
    for patch in [Art.flushR,Art.flushL] {
        art.pixels(patch) { i,j,x,y in
            let rgb=art.original(i,j)
            let t=hypot((x-Double(patch.x)-56)/52,(y-Double(patch.y)-34)/29)
            let pigment=Ink(rgb.x,rgb.y*0.61,rgb.z*0.82,rgb.w)
            let skin=smoothstep(224,250,rgb.x)*smoothstep(166,211,rgb.y)
            art.place(patch,i,j,pigment*((1-smoothstep(0.12,1,t))*skin*0.31))
        }
    }
    eyes.forEach { $0.cut(art) }
    brows.forEach { $0.cut(art) }
    art.pixels(Art.nose) { i,j,x,y in
        let r=hypot((x-618)/20,(y-562)/23)
        if r>=1 {return}
        let a=1-smoothstep(0.69,1,r)
        let clean=blend(art.original(597,j),art.original(639,j),(x-597)/42)
        art.separate(Art.nose,i,j,a,blend(art.original(i,j),clean,a))
    }
    art.pixels(Art.mouth) { i,j,x,y in
        let alpha=smoothstep(575,586,x)*smoothstep(666,655,x)*(1-smoothstep(6,12,abs(y-guide(lipLine,x))))
        if alpha<=0 {return}
        let h=guide(lipLine,x)
        let fill=blend(art.original(i,Int(h-11)),art.original(i,Int(h+11)),(y-h+11)/22)
        art.separate(Art.mouth,i,j,alpha,blend(art.original(i,j),fill,alpha))
    }
    for (patch,happy) in [(Art.open,true),(Art.round,false)] {
        // Small feathered cut, never the full alternate illustration.
        art.pixels(patch) { i,j,x,y in
            let dx=abs(x-620)
            let fraction=happy ? (x-620.3)/33.02:(x-619.99)/11.87
            let col=LipColumn.edges(fraction,happy)
            let d=max(col.x-y,y-col.y)
            let alpha=smoothstep(6.35,2.2,d)*smoothstep(happy ? 40:15,happy ? 36:13,dx)
            art.place(patch,i,j,art.variation(i,j,happy)*alpha)
        }
    }
}

func bindFeatures(_ rig:Puppet, _ face:Int,_ master:Int) {
    rig.layer("Nose",.head,parent:face,tile:Art.nose.tile,grid:(4,4),axes:[.yaw,.pitch]) { u,v,p in
        Art.nose.point(u,v)+V(10.8*p[.yaw]/30,-2.0*p[.pitch]/30)
    }
    for brow in brows {
        let s = brow.axis == .browL ? 1.0 : -1.0
        rig.layer(brow.axis == .browL ? "BrowL":"BrowR",.brows,parent:master,tile:brow.patch.tile,
                  grid:(24,13),axes:[brow.axis,.form]) { u,v,p in
            let t=s*(u-0.5), pt=brow.patch.point(u,v)
            let dz=abs(pt.y-guide(brow.nodes,pt.x))
            let power=smoothstep(0.04,0.23,u)*smoothstep(0.96,0.77,u)*(1-smoothstep(5,20,dz))
            // Limit motion where an actual strand crosses the eyebrow.
            return pt+V(0,(-4.8*p[brow.axis]-t*(4*max(0,-p[brow.axis])+2*p[.form]))*power)
        }
    }
    for eye in eyes { eye.bind(rig,face) }

    bindLips(rig,face)
}
