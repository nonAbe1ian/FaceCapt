import Foundation

/// Independent hanging elements. Along each transverse section, the field
/// is a translation (no stretch in width). The shoulder line is fixed in canvas
/// space and the cut ends at the lower frame edge keep their original height.
func drapeHair(_ rig:Puppet,_ parent:Int) {
    for right in [true,false] {
        let suffix=right ? "R":"L"
        let wave:Axis=right ? .waveR:.waveL, tip:Axis=right ? .flowR:.flowL
        let filament:Axis=right ? .fibreR:.fibreL, loop:Axis=right ? .loopR:.loopL
        func section(_ name:String,_ a:Patch,_ b:Patch,_ axes:[Axis],
                     _ offset:@escaping(V,Pose)->Double) {
            let patch=right ? a:b
            let grid=(max(5,patch.w/19),max(6,patch.h/18))
            rig.layer(name+suffix,.back,parent:parent,tile:patch.tile,grid:grid,axes:axes) { u,v,p in
                let q=patch.point(u,v)
                let x=offset(q,p)
                return q+V(x,0)
            }
        }
        section("Nape",Art.bedR,Art.bedL,[.rear,.ends]) { q,p in
            let ends=smoothstep(839,1244,q.y)
            let down=smoothstep(566,921,q.y)
            return (3.7*p[.rear]*(1-0.52*ends)+3.7*p[.ends]*ends)*down
        }
        section("BlueUnder",Art.blueR,Art.blueL,[.rear,.ends,tip]) { q,p in
            let k=smoothstep(954,1243,q.y)
            return mix(3.7*p[.rear],1.7*p[.rear]+3.7*p[.ends]+2.1*p[tip],k)
        }
        section("LooseLoop",Art.airR,Art.airL,[filament,wave]) { q,p in
            let k=smoothstep(573,736,q.y)
            return (6.1*p[filament]+1.7*p[wave])*k
        }
        section("InnerWave",Art.innerR,Art.innerL,[wave,.rear]) { q,p in
            let f=smoothstep(539,863,q.y)
            return (2.8*p[.rear]+4.2*p[wave])*f
        }
        section("ReturnLoop",Art.returnR,Art.returnL,[wave,loop,tip]) { q,p in
            let k=smoothstep(975,1171,q.y)
            return mix(5.3*p[wave]+2.1*p[loop],3.5*p[wave]+3.5*p[tip]+2.8*p[loop],k)
        }
        func path(_ q:V,_ p:Pose)->Double {
            let root=smoothstep(544,888,q.y)
            let bottom=smoothstep(1058,1292,q.y)
            return 7.6*p[wave]*root+(7.7*p[tip]-3.8*p[wave])*bottom
        }
        section("LongWave",Art.waveR,Art.waveL,[wave,tip],path)
        section("LongTip",Art.flowR,Art.flowL,[wave,tip],path)
        section("Filament",Art.fibreR,Art.fibreL,[wave,filament]) { q,p in
            let t=smoothstep(727,910,q.y)
            let flutter=sin(.pi*clamp((q.y-741)/186))
            return (3.8+4.0*t)*p[wave]+4.8*flutter*p[filament]
        }
    }
}
