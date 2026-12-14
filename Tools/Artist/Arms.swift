import Foundation

/// The seven original gesture cels stop at the cuff. Only the new Elbow
/// painting supplies the cable rows returning under the bent forearm.
private let signs=["Peace","FingerHeart","Palm"]
private let columns=[290.0,774.0,1245.0]
private func across(_ x:Double,_ right:Bool)->Double {right ? x:1240-x}
extension Art {
    static func solo(_ right:Bool,_ index:Int) -> Patch {
        let slot=index+(right ? 0:3)
        return Patch(right ? 55:809,525,376,550,794+slot*392,4012)
    }
    static let both=Patch(234,748,772,424,3212,3408)
    static func elbow(_ right:Bool,_ pair:Bool)->Patch {
        let cx=pair ? (right ? 397:843):(right ? 243:997)
        let n=(right ? 0:1)+(pair ? 2:0)
        return Patch(cx-146,pair ? 1100:1008,292,pair ? 466:536,800+304*n,4576)
    }

    static func elbowShadow(_ right:Bool,_ pair:Bool)->Patch {
        let p=elbow(right,pair)
        let n=(right ? 0:1)+(pair ? 2:0)
        return Patch(p.x,p.y,p.w,p.h,2040+304*n,4576)
    }
    func cutArms() {
        let art=Painting("Signs",1536,1024)
        let heart=Painting("Joined",1254,1254)
        let fabric=Painting("Elbow",801,1962)
        let a=Art.both
        pixels(a) {i,j,x,y in
            let u=(x-Double(a.x))*1254/772,v=(y-Double(a.y))*1254/772
            place(a,i,j,heart.color(u,v)*(1-smoothstep(1139,1156,y)))
        }
        for right in [true,false] {
            for pair in [false,true] {
                let part=Art.elbow(right,pair)
                let cx=Double(part.x+part.w/2)
                pixels(part) { i,j,x,y in
                    let px=(x-cx)*(right ? 1.0:-1.0)
                    let start=pair ? 1126.0:1025.0
                    let sy=469+(y-start)/(pair ? 0.302:0.340)
                    let sx=397+px/(pair ? 0.363:0.361)
                    if sy<416 {return}
                    // The new cable passes under the ruffled edge of the
                    // original cuff. Neither the hand nor its buttons move
                    // relative to that edge when the sleeve shortens.
                    let rim=smoothstep(427,465,sy)
                    place(part,i,j,fabric.color(sx,sy)*rim)
                }
                // Contact light follows the actual silhouette. Bake once,
                // clip to the upper sleeve at draw time (a normal ArtMesh).
                let shadow=Art.elbowShadow(right,pair)
                pixels(shadow) {i,j,x,y in
                    var coverage=0.0
                    for dy in [-10,-5,0,5,10] {
                        for dx in [-10,-5,0,5,10] {
                            let a=i+dx,b=j+dy
                            if a>=part.x && b>=part.y && a<part.x+part.w && b<part.y+part.h {
                                coverage+=sample(part,a,b).w/255
                            }
                        }
                    }
                    let opacity=coverage/25*0.31*smoothstep(2,32,y-Double(part.y))
                    place(shadow,i,j,Ink(71,54,132,255)*opacity)
                }
            }
            for index in signs.indices {
                let part=Art.solo(right,index)
                pixels(part) { i,j,x,y in
                    let px=(x-Double(part.x)-188)*(right ? 1.0:-1.0)
                    let sy=425+(y-908)/0.79,sx=columns[index]+px/0.79
                    if sy<0 || abs(sx-columns[index])>217 {return}
                    place(part,i,j,art.color(sx,sy)*(1-smoothstep(1037,1050,y)))
                }
            }
        }
    }
}

/// The coordinates here describe *projected* sleeve lengths in the original
/// illustration. The shoulder is anchored. The elbow travels much less than
/// the palm. Front and back sleeves meet at that same point at every key.
private struct ArmProjection {
    let right:Bool
    let sign,lift,ax,ay:Axis
    let side:Double
    init(_ r:Bool) {
        right=r;side=r ? 1:-1
        sign=r ? .signR:.signL;lift=r ? .liftR:.liftL
        ax=r ? .armXR:.armXL;ay=r ? .armYR:.armYL
    }
    func elbowDelta(_ p:Pose)->V {
        let x=side*p[ax],y=p[ay]
        return V(side*(43*x+8*y-5*x*x)+32*p[.heartX],58*y-14*x*x+31*p[.heartY])
    }
    func hinge(_ k:Double,_ pair:Bool)->V {
        let down=1-k,sweep=sin(.pi*down)
        return pair ? V(across(304-50*sweep,right),1424+956*down-48*sweep):
                      V(across(228-25*sweep,right),1376+1090*down-48*sweep)
    }
    func upper(_ q:V,_ p:Pose)->V {
        let pair=p[.heartLift]>p[lift]
        let k=max(p[.heartLift],p[lift])
        let e=hinge(k,pair)
        let join=smoothstep(0.38,0.96,k)
        let t=clamp((q.y-1016)/(1694-1016))
        let end=mix(1694,min(1694,e.y+18),smoothstep(0.38,0.74,k))
        // Shorten along the upper arm progressively, keeping a positive
        // derivative even at the uppermost projected elbow.
        let along=t*(1.58-0.58*t)
        let shrink=1-0.12*join*t*t
        let root=right ? 212.0:1010.0
        let dx=(e.x-root)*join-(q.x-root)*(1-shrink)
        let y=mix(q.y,1016+(end-1016)*along,join)
        return V(q.x+dx*t*t,y)
    }
    func forearm(_ q:V,_ p:Pose)->V {
        let down=1-p[lift],sweep=sin(.pi*down)
        let start=V(across(243,right),908)
        let w=start+V(132*p[ax]+side*49*sweep,147*p[ay]+1150*down)
        let e=hinge(p[lift],false)+elbowDelta(p)
        let d=w-e
        let theta=atan2(d.x,-d.y)
        let length=hypot(d.x,d.y)
        var v=q-start
        // Only the knit between cuff and elbow foreshortens. The hand,
        // button row and rounded underside are transported without bending.
        let t=clamp((q.y-1040)/(1376-1040))
        let depth=clamp((468-length)/142,-0.6,1)
        v.y+=(length-468)*t
        v.x*=1+0.055*depth*t
        return w+rotate(v,theta)
    }
    func paired(_ q:V,_ p:Pose)->V {
        let down=1-p[.heartLift]
        let top=V(across(397,right)+76*p[.heartX],1126+54*p[.heartY]+1000*down)
        let e=hinge(p[.heartLift],true)+V(32*p[.heartX],31*p[.heartY])
        let t=clamp((q.y-1137)/(1424-1137))
        let lateral=e.x-top.x
        // A planted pair keeps the heart opening unchanged. Each sleeve
        // independently converges on its own elbow under that shared cel.
        let u=q.x-across(397,right)
        // Preserve a positive Jacobian on the inner seam, including the
        // key where both elbows are still passing under the crop.
        let angle=atan2(-lateral,e.y-top.y)*0.68*clamp((q.y-1120)/305)
        let origin=V(top.x+lateral*t,top.y+(q.y-1126)+(e.y-top.y-298)*t)
        return origin+rotate(V(u,0),angle)
    }
}

func arms(_ rig:Puppet) {
    for right in [true,false] {
        let sleeve=right ? Art.sleeveR:Art.sleeveL,side=right ? "R":"L"
        let arm=ArmProjection(right)
        let shoulder=rig.warp("Shoulder"+side,CGRect(x:sleeve.x-70,y:945,width:552,height:783),2,19,
                              [arm.ax,arm.ay,.heartX,.heartY],world:true) {x,y,p in
            let k=clamp((y-1016)/343)
            return V(x,y)+arm.elbowDelta(p)*k
        }
        let upper=rig.layer("Sleeve"+side,.arms,parent:shoulder,tile:sleeve.tile,grid:(18,36),
                  axes:[arm.lift,.heartLift]) {u,v,p in arm.upper(sleeve.point(u,v),p)}
        let elbow=rig.warp("Elbow"+side,CGRect(x:right ? 34:786,y:480,width:420,height:1088),2,34,
                           [arm.ax,arm.ay,arm.lift],world:true) {x,y,p in arm.forearm(V(x,y),p)}
        let paired=Art.elbow(right,true)
        let returnArm=rig.warp("HeartElbow"+side,CGRect(x:paired.x-32,y:1088,width:356,height:496),3,21,
                               [.heartX,.heartY,.heartLift],world:true) {x,y,p in arm.paired(V(x,y),p)}
        for pair in [false,true] {
            let shade=Art.elbowShadow(right,pair)
            rig.layer((pair ? "HeartShade":"ElbowShade")+side,.arms,parent:pair ? returnArm:elbow,
                      tile:shade.tile,grid:(9,16),mask:upper,axes:[arm.sign,.heartHands],opacity:{
                pair ? $0[.heartHands]:($0[arm.sign]>0 && $0[.heartHands]==0 ? 1:0)
            }) {u,v,_ in shade.point(u,v)+V(17*arm.side,15)}
        }
        let forearm=Art.elbow(right,false)
        rig.layer("Forearm"+side,.arms,parent:elbow,tile:forearm.tile,grid:(11,22),
                  axes:[arm.sign,.heartHands],opacity:{$0[arm.sign]>0 && $0[.heartHands]==0 ? 1:0}) {u,v,_ in
            forearm.point(u,v)
        }
        for n in signs.indices {
            let part=Art.solo(right,n)
            rig.layer(signs[n]+side,.fingers,parent:elbow,tile:part.tile,grid:(10,15),axes:[arm.sign,.heartHands],
                      opacity:{$0[arm.sign]==Double(n+1) && $0[.heartHands]==0 ? 1:0}) {u,v,_ in
                part.point(u,v)
            }
        }
        rig.layer("HeartSleeve"+side,.arms,parent:returnArm,tile:paired.tile,grid:(12,22),
                  axes:[.heartHands],opacity:{$0[.heartHands]}) {u,v,_ in paired.point(u,v)}
    }
    let pair=Art.both
    let anchor=rig.warp("HeartAnchor",CGRect(x:205,y:703,width:830,height:506),1,1,
                        [.heartX,.heartY,.heartLift],world:true) {x,y,p in
        V(x+76*p[.heartX],y+54*p[.heartY]+1000*(1-p[.heartLift]))
    }
    rig.layer("HeartHands",.fingers,parent:anchor,tile:pair.tile,grid:(20,14),axes:[.heartHands],
              opacity:{$0[.heartHands]}) {u,v,_ in pair.point(u,v)}
}
