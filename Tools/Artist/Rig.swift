import Foundation

func rotate(_ v:V,_ radians:Double) -> V {
    let c=cos(radians),s=sin(radians)
    return V(v.x*c-v.y*s,v.x*s+v.y*c)
}

private func translation(_ p:Pose) -> V {
    V(26*p[.yaw]/30,-14*p[.pitch]/30)
}

/// The jaw, cheek silhouette and chin stay rigid. Place the eye sockets,
/// the bridge and lips at different depth offsets within that contour.
private func turnFeatures(_ x:Double,_ y:Double,_ p:Pose) -> V {
    let t=p[.yaw]/30,sign=t<0 ? -1.0:1.0,h=abs(t)
    let dx=(x-616)*sign
    let eyeArc=guide([V(-215,11),V(-155,16.5),V(-48,21),V(28,20.7),
                      V(72,18),V(123,11),V(175,3),V(220,2)],dx)
    let brow=smoothstep(453,394,y)
    let mouth=smoothstep(535,583,y)
    let lx=19.7-clamp(dx,-48,48)*0.039
    let lateral=mix(eyeArc*(1-brow*0.37),lx,mouth)*sign*h
    let rise=1.9*clamp(dx/120,-1,1)*h*(1-mouth)
    let nod=p[.pitch]/30
    let zone=smoothstep(347,418,y)*(1-smoothstep(503,543,y))
    let tilt=clamp((87-abs(x-614))/51,-1,1)
    let slant=tilt*p[.slant]*zone*mix(4.9,9.5,brow)
    let mouthTilt=clamp((x-620)/36,-1,1)*p[.smirk]*5.2*mouth
    return V(x+lateral,y-rise-nod*mix(3,4.6,mouth)+slant+mouthTilt)+translation(p)
}

/// Decouple the fixed shoulder silhouette from the shorter crown strands.
private func hangingRoots(_ x:Double,_ y:Double,_ p:Pose) -> V {
    let q=V(x,y)
    let side=smoothstep(215,446,abs(x-620))
    let top=1-smoothstep(185,339,y)
    let distance=max(side,top)*smoothstep(25,190,hypot(x-620,y-525))
    let shift=translation(p)*(1-0.43*distance)
    let angle = -p[.roll]*0.52*Double.pi/180
    let tilted=pivot+rotate(q-pivot+shift,angle)
    let sideFall=smoothstep(154,329,abs(x-620))
    let drop=smoothstep(mix(599,319,sideFall),747,y)
    return q+(tilted-q)*(1-drop)
}

private func capSurface(_ x:Double,_ y:Double,_ p:Pose) -> V {
    let turn=p[.roll]*0.52*Double.pi/180
    return pivot+rotate(hangingRoots(x,y,p)-pivot,turn)
}

private func hangingSurface(_ x:Double,_ y:Double,_ p:Pose) -> V {
    let hinge=V(mix(467,766,smoothstep(555,683,x)),610)
    let drop=smoothstep(604,676,y)
    let angle=p[.roll]*0.52*Double.pi/180+translation(p).x/818
    let loose=hinge+translation(p)+rotate(V(x,y)-hinge,angle)
    return capSurface(x,y,p)*(1-drop)+loose*drop
}

func makeRig(_ rig:Puppet) {
    let head=rig.warp("HeadAnchor",CGRect(x:240,y:0,width:800,height:762),2,2,[.yaw,.pitch]) { x,y,p in
        V(x,y)+translation(p)
    }
    let features=rig.warp("FaceTurn",CGRect(x:366,y:330,width:500,height:390),25,20,
                          [.yaw,.pitch,.slant,.smirk],mapping:turnFeatures)
    let hair=rig.warp("HairDepth",CGRect(x:166,y:-36,width:962,height:804),36,32,
                      [.yaw,.pitch,.roll],mapping:capSurface)
    let hanging=rig.warp("Drape",CGRect(x:-48,y:412,width:1312,height:912),40,38,
                         [.yaw,.pitch,.roll],world:true,mapping:hangingRoots)
    let locks=rig.warp("CurlRoots",CGRect(x:335,y:482,width:560,height:527),14,16,
                       [.yaw,.pitch,.roll],mapping:hangingSurface)

    // Body coordinates are in canvas space. This deliberately bypasses the
    // head rotation deformer, so the collar does not breathe on intermediate keys.
    func layer(_ id:String,_ group:Group,_ src:Patch,_ parent:Int,_ grid:(Int,Int),_ axes:[Axis]=[],
               _ action:@escaping(V,Pose)->V = {pt,_ in pt}) {
        rig.layer(id,group,parent:parent,tile:src.tile,grid:grid,axes:axes) { u,v,p in
            action(src.point(u,v),p)
        }
    }
    drapeHair(rig,hanging)
    lowerBody(rig)
    layer("Shoulders",.body,Art.torso,-1,(32,40),[.yaw,.pitch,.roll]) { q,p in
        let neck=1-smoothstep(621,787,q.y)
        let root=translation(p)*V(0.46,0.21)+V(-p[.roll]*0.16,0)
        return q+root*neck
    }
    let shoulderIdx=rig.meshes.count-1
    let piece=Art.shadow
    rig.layer("ChinShadow",.neck,parent:-1,tile:piece.tile,grid:(16,12),mask:shoulderIdx,
              axes:[.yaw,.pitch,.roll]) { u,v,p in
        let q=piece.point(u,v)
        let rest=V(620,681)
        let position=translation(p)*V(0.70,0.65)
        let turn = -p[.roll]*0.28*Double.pi/180
        return rest+rotate(q-rest,turn)+position
    }
    func curl(_ right:Bool,_ name:String,_ patch:Patch,_ mask:Int?=nil) {
        let upper:Axis=right ? .curl:.ringL,end:Axis=right ? .tipR:.tipL
        rig.layer(name+(right ? "R":"L"),.curls,parent:locks,tile:patch.tile,
                  grid:(14,36),mask:mask,axes:[upper,end]) {u,v,p in
            let q=patch.point(u,v)
            let a=smoothstep(618,799,q.y)
            let b=smoothstep(726,942,q.y)
            let move=(8.5*a-3.4*b)*p[upper]+11.7*b*p[end]
            let lift=1.2*p[upper]*a+1.6*p[end]*b
            return q+V(move,lift*(right ? -1:1))
        }
    }
    curl(true,"CurlShade",Art.castR,shoulderIdx)
    curl(false,"CurlShade",Art.castL,shoulderIdx)
    for (name,patch,joint,key,angle) in [
        ("Pendant",Art.pendant,V(624,839),Axis.pendant,0.174),
        ("Crystal",Art.crystal,V(624,1107),Axis.crystal,0.112)
    ] {
        layer(name,.gems,patch,-1,(5,8),[key]) { q,p in
            joint+rotate(q-joint,-angle*p[key]*smoothstep(-6,10,q.y-joint.y))
        }
    }
    dress(rig)
    crownLayers(rig,hair)
    layer("FacePlate",.head,Art.face,head,(16,14))
    for (id,patch) in [("CheekR", Art.flushR),("CheekL",Art.flushL)] {
        rig.layer(id,.head,parent:head,tile:patch.tile,grid:(4,3),axes:[.blush],
                  opacity:{$0[.blush]}) { u,v,_ in patch.point(u,v) }
    }
    foreheadLayers(rig,hair,head)
    hairOrnaments(rig,hair)
    layer("BluebellPin",.gems,Art.brooch,hair,(11,14))
    curl(true,"Ringlet",Art.ringR)
    curl(false,"Ringlet",Art.ringL)
    curl(true,"SpiralTip",Art.coilR)
    curl(false,"SpiralTip",Art.coilL)
    bindFeatures(rig,features,features)
    arms(rig)
}

