import Foundation

/// One topological outline, sampled from both paintings. The first and last
/// two rows protect lip ink and the highlight. Only the interior changes depth.
struct LipColumn {
    // Keep the slight asymmetry of the original stroke. Move its endpoints
    // to a dedicated relaxed key, then continue down on the frown branch.
    static func closedLine(_ source:Double,_ t:Double,_ f:Double,_ o:Double) -> Double {
        let arc=min(1,t*t)
        let relax=clamp(f/Pose.relaxedForm)
        let lower=clamp((Pose.relaxedForm-f)/(1+Pose.relaxedForm))
        let flat=mix(source,614.3+0.42*arc,relax*0.88)
        let stroke=flat+(7.25*lower-4.9*max(0,f))*arc
        return mix(stroke,614.2+(0.46*(relax-1)+3.55*lower)*arc,o)
    }
    let t:Double
    let arc:Double
    let smile, circle:V
    static func edges(_ fraction:Double,_ happy:Bool) -> V {
        let arg=asin(clamp(fraction,-1,1)*sin(1.29))/1.29
        let col=LipColumn((arg/1.25+1)/2)
        return happy ? col.smile:col.circle
    }

    init(_ u:Double) {
        let q=(u*2-1)*1.25
        let t=abs(q)>1 ? q:sin(1.29*q)/sin(1.29)
        self.t=t
        let t2=min(1,t*t)
        arc=t2
        let h=sqrt(max(0,1-t2))
        let a=600.0+3.88*pow(t2,1.58)+0.88*t2
        let b=604.9+31.0*pow(1-t2,0.702)+0.2*t
        smile=V(a,max(a+0.26,b))
        circle=V(615.65-15.08*h,615.97+14.73*h)
    }
    private func row(_ pair:V,_ v:Double,_ edge:Double=1) -> Double {
        let r=v*12
        if r<1 {return pair.x-edge*mix(6.8,1.25,r)}
        if r<2 {return pair.x-edge*1.25*(2-r)}
        if r<=10 {return mix(pair.x,pair.y,(r-2)/8)}
        if r<=11 {return pair.y+edge*1.45*(r-10)}
        return pair.y+edge*mix(1.45,7.2,r-11)
    }
    func uv(_ patch:Patch,_ happy:Bool,_ v:Double) -> V {
        let x=happy ? 620.3+33.02*t:619.99+11.87*t
        let y=row(happy ? smile:circle,v)
        return patch.tile.uv((x-Double(patch.x))/Double(patch.w),(y-Double(patch.y))/Double(patch.h))
    }
    func position(_ v:Double,_ p:Pose) -> V {
        let k=p[.open],f=p[.form],o=p[.purse]
        let width=mix(33.5+3.1*f-0.48*k,18.65-6.56*smoothstep(0,0.61,k),o)
        let line=guide(lipLine,620.45+33.5*t)
        let closed=Self.closedLine(line,t,f,o)
        // Shift both ink edges together. A neutral open syllable has level
        // corners, a smile lifts them, a frown stays down even while speaking.
        let relax=clamp(f/Pose.relaxedForm)
        let lower=clamp((Pose.relaxedForm-f)/(1+Pose.relaxedForm))
        let middle=0.5*(smile.x+smile.y)
        let neutral=617.25-0.55*arc
        let offset=(neutral-middle)*relax+(6.55*lower-1.55*max(0,f))*arc
        let edges=smile+V(repeating:offset)
        let open=edges+(circle-edges)*o
        let rest=V(closed-0.12,closed+0.12)
        let target=rest+(open-rest)*k
        // The normal to the lip becomes nearly horizontal at either corner.
        // Compress this margin with the opening to avoid vertical ink spurs.
        let edge=mix(1,0.13+0.87*k,smoothstep(0.48,1,arc))
        return V(620.4+width*t,row(target,v,edge))
    }
}

func bindLips(_ rig:Puppet,_ face:Int) {
    let axes:[Axis]=[.open,.purse,.form]
    rig.layer("ClosedMouth",.lips,parent:face,tile:Art.mouth.tile,grid:(32,6),axes:axes,
              opacity:{1-smoothstep(0.028,0.13,$0[.open])}) { u,v,p in
        let xy=Art.mouth.point(u,v)
        let t=clamp((xy.x-620.45)/33.5,-1,1)
        let f=p[.form], o=p[.purse]
        let width=mix(33.5+3.1*f,18.65,o)
        let line=guide(lipLine,xy.x)
        let lift=LipColumn.closedLine(line,t,f,o)-line
        return V(620.45+(xy.x-620.45)*(width/33.5),xy.y+lift)
    }
    // The opaque base remains in place for the entire vowel transition.
    // Both meshes have exactly the same vertices in every parameter cell.
    let grid=Grid(cols:40,rows:12)
    for (patch,happy) in [(Art.open,true),(Art.round,false)] {
        let i=rig.layer(happy ? "MouthOpen":"MouthRound",.lips,parent:face,tile:patch.tile,
                        grid:(grid.cols,grid.rows),axes:axes,opacity:{ p in
            let blend=smoothstep(0.19,0.88,p[.purse])*smoothstep(0.13,0.62,p[.open])
            return smoothstep(0,0.089,p[.open])*(happy ? 1:blend)
        }) { u,v,p in LipColumn(u).position(v,p) }
        rig.meshes[i].uv=grid.coords.map { LipColumn($0.x).uv(patch,happy,$0.y) }
    }
}

