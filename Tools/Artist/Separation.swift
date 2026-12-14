import Foundation

extension Art {
    /// Separate an illustrated overlap bottom-up in colour but top-down
    /// in draw order. The newly exposed margin continues the hidden colour
    /// along the local normal of the traced outline.
    func peel(_ parent:Patch,_ part:Patch,_ matte:Matte,
              _ weight:(Double,Double)->Double={_,_ in 1}) {
        let w=part.w,h=part.h
        var mask=[Double](repeating:0,count:w*h)
        var source=[Int](repeating:-1,count:w*h)
        var original=[Ink](repeating:.zero,count:w*h)
        func dist(_ from:Int,_ origin:Int) -> Int {
            let dx=from%w-origin%w,dy=from/w-origin/w
            return dx*dx+dy*dy
        }
        for y in 0..<h { for x in 0..<w {
            let i=x+part.x,j=y+part.y,a=y*w+x
            if i<parent.x || j<parent.y || i>=parent.x+parent.w || j>=parent.y+parent.h { continue }
            let color=sample(parent,i,j)
            original[a]=color
            let cut=matte.at(i,j)
            mask[a]=cut*weight(Double(i)+0.5,Double(j)+0.5)
            if cut<0.06 { source[a]=a }
        }}
        for d in [1,-1] {
            for y in stride(from:d==1 ? 0:h-1,to:d==1 ? h:-1,by:d) {
                for x in stride(from:d==1 ? 0:w-1,to:d==1 ? w:-1,by:d) {
                    let a=y*w+x
                    if source[a]==a {continue}
                    var best=source[a]
                    for dir in [(-d,0),(0,-d),(d,-d),(-d,-d)] {
                        let u=x+dir.0,v=y+dir.1
                        if u<0 || u>=w || v<0 || v>=h {continue}
                        let b=source[v*w+u]
                        if b<0 {continue}
                        if best<0 || dist(a,b)<dist(a,best) {best=b}
                    }
                    source[a]=best
                }
            }
        }
        for a in 0..<(w*h) where mask[a]>0 && original[a].w>0 {
            let x=a%w,y=a/w,i=x+part.x,j=y+part.y
            let old=original[a]
            let b=source[a]
            var background=Ink.zero
            if b>=0 {
                let len=max(1,sqrt(Double(dist(a,b))))
                let nx=Double(b%w-x)/len,ny=Double(b/w-y)/len
                for step in 2...5 {
                    let r=Int((Double(b%w)+nx*Double(step)).rounded())
                    let s=Int((Double(b/w)+ny*Double(step)).rounded())
                    background += original[min(h-1,max(0,s))*w+min(w-1,max(0,r))]*0.25
                }
            }
            overprint(parent,part,i,j,old,mask[a],background)
        }
    }

    func overprint(_ parent:Patch,_ part:Patch,_ x:Int,_ y:Int,_ old:Ink,_ amount:Double,_ fill:Ink) {
        if old.w<232 || fill.w<232 {
            if amount>=0.5 {
                place(part,x,y,old)
                place(parent,x,y,.zero)
            }
            return
        }
        let under=blend(old,fill,amount)
        var a=amount
        for i in 0..<3 {
            let d=old[i]-under[i]
            if d<0 { a=max(a,-d/max(1,under[i])) }
            if d>0 { a=max(a,d/max(1,255-under[i])) }
        }
        place(part,x,y,old-under*(1-clamp(a)))
        place(parent,x,y,under)
    }

    /// Split a continuous strand at a real hinge. The two meshes have the
    /// same map in a narrow overlap and diverge only outside this interval.
    func jointSplit(_ parent:Patch,_ part:Patch,_ amount:(Double,Double)->Double) {
        pixels(part) { i,j,x,y in
            if i<parent.x || j<parent.y || i>=parent.x+parent.w || j>=parent.y+parent.h {return}
            let k=amount(x,y)
            if k<=0 {return}
            let old=sample(parent,i,j)
            guard old.w>0 else {return}
            if old.w<230 {
                if k>0.5 {place(part,i,j,old);place(parent,i,j,.zero)}
                return
            }
            let a=old.w*k/255
            place(part,i,j,old*k)
            let base=old*((1-k)/max(0.00001,1-a))
            place(parent,i,j,base)
        }
    }

    func cutLongHair() {
        peel(Art.rear,Art.fibreR,Traces.fibreR) {x,y in smoothstep(248,200,x)*smoothstep(958,937,y)}
        peel(Art.rear,Art.fibreL,Traces.fibreL) {x,y in smoothstep(963,1014,x)*smoothstep(897,865,y)}
        peel(Art.rear,Art.waveR,Traces.waveR) {_,y in smoothstep(537,592,y)}
        peel(Art.rear,Art.waveL,Traces.waveL) {_,y in smoothstep(533,593,y)}
        peel(Art.rear,Art.returnR,Traces.returnR)
        peel(Art.rear,Art.returnL,Traces.returnL)
        peel(Art.rear,Art.innerR,Traces.innerR) {_,y in smoothstep(524,603,y)}
        peel(Art.rear,Art.innerL,Traces.innerL) {_,y in smoothstep(524,603,y)}
        peel(Art.rear,Art.airR,Traces.airR) {_,y in smoothstep(522,589,y)}
        peel(Art.rear,Art.airL,Traces.airL) {_,y in smoothstep(526,607,y)}
        peel(Art.rear,Art.blueR,Traces.blueR) {_,y in smoothstep(914,1014,y)}
        peel(Art.rear,Art.blueL,Traces.blueL) {_,y in smoothstep(908,1036,y)}
        jointSplit(Art.waveR,Art.flowR) {x,y in smoothstep(1000,1030,y+0.12*(x-180))}
        jointSplit(Art.waveL,Art.flowL) {x,y in smoothstep(1000,1030,y-0.11*(x-1050))}
        for patch in [Art.bedR,Art.bedL] {
            pixels(patch) {i,j,x,y in
                // The coat hides the interior of the matte. Retain generous
                // underlap behind the moving neck and either shoulder.
                let margin=min(x-guide(Silhouette.bodyLeft,y),guide(Silhouette.bodyRight,y)-x)
                let depth=smoothstep(668,730,y)*smoothstep(25,46,margin)
                if depth<1 { place(patch,i,j,sample(Art.rear,i,j)*(1-depth)) }
            }
        }
    }
}
