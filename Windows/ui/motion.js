'use strict';
// Same two-link equations and 1/120 s upper integration step as Motion.swift.
// The coefficients and anchors are exported directly from Strands.swift.
class Hair {
  constructor() {
    this.chains=config.rig.map(()=>({angle:[0,0],speed:[0,0],base:[0,0]}));
  }
  apply(p,dt) {
    const tilt=p.roll*.52*Math.PI/180;
    const steps=max(1,Math.ceil(dt*120-1e-8)), h=dt/steps;
    config.rig.forEach(([x,y,gain,bias,mass,a,b],i)=>{
      const state=this.chains[i], {angle:q,speed:v,base}=state;
      const pivot=[gain*(p.yaw*26/30+x*(cos(tilt)-1)+y*sin(tilt)),
                   gain*(-p.pitch*14/30+y*(cos(tilt)-1)-x*sin(tilt))];
      const velocity=times(minus(pivot,state.last??pivot),1/max(.001,dt));
      state.last=pivot;
      for(let k=1;k<=steps && h>1e-7;++k) {
        const pull=bias*(tilt+((this.tilt??tilt)-tilt)*(1-k/steps));
        const f=[sin(pull),cos(pull)].map((dir,j)=>{
          const dv=(velocity[j]-base[j])*(1-exp(-h*23));
          base[j]+=dv;
          return config.gravity*dir-tanh(dv/(h*3100))*3100;
        });
        const force=(j,l)=>(f[0]*cos(q[j])-f[1]*sin(q[j]))/l;
        const acc=[force(0,a[1])-a[2]*q[0]-a[3]*v[0],0];
        if(b.length) {
          const r=b[1]/a[1], d=q[0]-q[1], c=cos(d),s=sin(d);
          const twist=b[2]*d+b[3]*(v[0]-v[1])*.58;
          const u=acc[0]-mass*r*(s*v[1]*v[1]+r*twist);
          const z=force(1,b[1])+s*v[0]*v[0]/r+twist-.42*b[3]*v[1];
          acc[0]=(u-mass*r*c*z)/(1-mass*c*c);
          acc[1]=(z-c*u/r)/(1-mass*c*c);
        }
        for(let j=0;j<2;++j) {
          v[j]+=h*acc[j]; q[j]+=h*v[j];
          if(abs(q[j])>.43) { q[j]=Math.sign(q[j])*.43; v[j]=0; }
        }
      }
      p[a[0]]=tanh(sin(q[0])*a[1]/a[4]);
      if(b.length) p[b[0]]=tanh(sin(q[1])*b[1]/b[4]);
    });
    this.tilt=tilt;
  }
}

class Moods {
  constructor() { this.index=0; this.start=-Infinity; this.from=config.moods.map(()=>0); }
  weights(t) {
    const k=smooth(0,.245,t-this.start);
    return this.from.map((w,i)=>w*(1-k)+(i===this.index?k:0));
  }
  select(i,t) { this.from=this.weights(t); this.index=i; this.start=t; }
  apply(p,t,live,strength) {
    const raw={...p};
    this.weights(t).forEach((weight,i)=>{
      if(!i || !weight) return;
      const v=config.moods[i].pose;
      for(const k of config.keys.slice(3,15)) {
        const x=raw[k], y=v[k];
        let target=y+.28*x;
        if(k==='eyeL'||k==='eyeR') target=clamp(y*x,0,1.18);
        else if(k==='eyeX'||k==='eyeY') target=clamp(y+x*(1-abs(y)*.65),-1,1);
        else if(k==='open') target=live?x:y+(1-y)*x;
        else if(k==='purse') target=live?clamp(y*(1-.75*x)+x):y;
        else if(k==='blush') target=max(x,y);
        else target=clamp(target,-1,1);
        p[k]+=(target-x)*weight*strength;
      }
    });
  }
}

function palm(points,width,height,mirror) {
  if(points.length!==21) return null;
  const q=points.map(v=>[(mirror?1-v.x:v.x)*width,v.y*height]);
  const size=hypot(...minus(q[0],q[9]));
  if(!(size>max(8,min(width,height)*.045) && size<max(width,height)*.8)) return null;
  const len=(i,j)=>hypot(...minus(q[i],q[j]))/size;
  const center=[0,5,9,13,17].map(i=>q[i]).reduce(plus);
  const straight=i=>len(i,i+3)>.78*(len(i,i+1)+len(i+1,i+2)+len(i+2,i+3))
    && len(0,i+3)>len(0,i+1)+.16 && len(0,i+3)>1.24;
  const [index,middle,ring,little]=[5,9,13,17].map(straight);
  let sign=0;
  if(index && middle && len(5,17)>.18) {
    if(ring && little && len(4,8)>.49 && len(5,17)>.38 && len(8,20)>.54 && len(8,12)>.17 && len(4,17)>.91) sign=3;
    if(!ring && !little && len(8,12)>.32 && len(8,12)>len(6,10)*1.12 && len(0,16)<1.34 && len(0,20)<1.36) sign=1;
  } else if(!middle && !ring && !little) {
    const axis=unit(minus(q[9],q[0])), tip=mix(q[4],q[8],.5);
    const proj=a=>dot(minus(tip,a),axis)/size;
    const cross=(a,b)=>a[0]*b[1]-a[1]*b[0];
    const u=minus(q[4],q[2]),v=minus(q[8],q[5]),o=minus(q[5],q[2]),den=cross(u,v);
    const intersects=abs(den)>.04*size*size && [cross(o,v)/den,cross(o,u)/den].every(k=>k>=.08 && k<=1.12);
    const reach=min(len(0,8),len(0,4)),sep=len(4,8);
    if(((sep<.55 && reach>1.18 && len(5,8)>.39)||(intersects && sep<.86 && reach>1.36 && len(2,4)>.45)) &&
        sep>.025 && proj(q[0])>1.11 && proj(mix(q[3],q[6],.5))>.055 &&
        len(0,12)<1.37 && len(0,16)<1.28 && len(0,20)<1.24) sign=2;
  }
  return {q,size,sign,xy:[center[0]/(5*width),center[1]/(5*height)]};
}
function joined(a,b) {
  const l=a.q,r=b.q, span=(a.size+b.size)*.5;
  const dist=i=>hypot(...minus(l[i],r[i]))/span;
  const index=dist(8), thumb=dist(4), top=mix(l[8],r[8],.5);
  const [dx,dy]=times(minus(mix(l[4],r[4],.5),top),1/span);
  const w=(r[0][0]-l[0][0])/span;
  return min(a.size,b.size)>.48*max(a.size,b.size) && w>.86 && w<4.85 && abs(r[0][1]-l[0][1])<1.12*span &&
    index<.62 && thumb<.73 && index+thumb<1.08 && dy>.31 && dy<2.05 && abs(dx)<.7 &&
    top[0]>l[0][0]+.21*span && top[0]<r[0][0]-.21*span && l[5][0]<top[0]+.09*span &&
    r[5][0]>top[0]-.09*span && [l,r].every(p=>hypot(...minus(p[4],p[8]))>.37*span);
}

class Arms {
  constructor() {
    this.arms=Array.from({length:3},()=>({sign:0,height:0,xy:[0,0],velocity:[0,0]}));
    this.clear();
  }
  clear() { this.tracks=[{},{},{}]; this.last=null; this.origin=null; }
  observe({palms,width,height,now},mirror,binding) {
    const t=now/1000;
    const seen=palms.map(p=>palm(p,width,height,mirror)).filter(Boolean).sort((a,b)=>a.xy[0]-b.xy[0]);
    if(!this.last || t-this.last.t>.31) { this.last=null; this.origin=null; }
    const goals=[null,null,null];
    const drive=(i,sign,xy,origin)=>{
      const x=(xy[0]-origin)*(i===2||binding?4:4.2), y=(xy[1]-(i===2?.62:.53))*(i===2?4:3.15);
      goals[i]={sign,xy:[clamp(x,-1,1),clamp(y,-1,1)]};
    };
    if(binding && seen.length) {
      const i=binding.side, near=this.last?.xy??[i?.725:.275,.53];
      const dist=h=>hypot(...minus(h.xy,near));
      const point=seen.sort((a,b)=>dist(a)-dist(b))[0];
      if(dist(point)>.34) this.origin=null;
      const x=point.xy[0];
      this.origin=clamp(this.origin??x,x-.25,x+.25);
      drive(i,binding.sign,point.xy,this.origin);
      this.last={t,i,xy:point.xy};
    } else if(seen.length===2) {
      this.last=null;
      if(joined(...seen)) drive(2,4,mix(seen[0].xy,seen[1].xy,.5),.5);
      else seen.forEach(({sign,xy},i)=>drive(i,sign,xy,i?.725:.275));
    } else if(seen.length) {
      const {sign,xy}=seen[0];
      const i=this.last && hypot(...minus(xy,this.last.xy))<.27?this.last.i:+(xy[0]>.5);
      this.last={t,i,xy}; drive(i,sign,xy,i?.725:.275);
    }
    goals.forEach((g,i)=>{
      const tr=this.tracks[i];
      if(g) { tr.seen=t; tr.xy=g.xy; }
      if(g?.sign && (tr.candidate===g.sign || tr.active===g.sign)) {
        tr.active=g.sign; tr.hit=t;
        if(i===2) { this.tracks[0]={}; this.tracks[1]={}; }
        else this.tracks[2]={};
      }
      tr.candidate=g?.sign;
    });
  }
  apply(p,t,dt,manual) {
    const goals=this.tracks.map((tr,i)=>{
      if(manual) return {sign:manual[i],xy:[0,0]};
      if(t-tr.seen>.31 || t-tr.hit>.57) tr.active=0;
      return {sign:tr.active||0,xy:tr.xy??[0,0]};
    });
    const [r,l,both]=this.arms;
    if(goals[2].sign) { goals[0].sign=goals[1].sign=0; if(r.height||l.height) goals[2].sign=0; }
    if(both.height) goals[0].sign=goals[1].sign=0;
    this.arms.forEach((arm,i)=>{
      const {sign,xy}=goals[i];
      if(arm.sign && arm.sign!==sign) {
        arm.height=max(0,arm.height-dt/(sign?.285:.355));
        if(!arm.height) arm.sign=0;
      } else if(sign) {
        if(!arm.sign) { arm.sign=sign; arm.xy=xy; arm.velocity=[0,0]; }
        arm.height=min(1,arm.height+dt/(i===2?.42:.385));
        const diff=minus(arm.xy,xy), w=21+min(11,hypot(...diff)*20), e=exp(-w*dt);
        const z=times(plus(arm.velocity,times(diff,w)),dt);
        arm.velocity=times(minus(arm.velocity,times(z,w)),e);
        arm.xy=plus(times(plus(diff,z),e),xy);
      }
      const k=smooth(0,1,arm.height);
      const keys=[['signR','liftR','armXR','armYR'],['signL','liftL','armXL','armYL'],
                  ['heartHands','heartLift','heartX','heartY']][i];
      [i===2?+!!arm.sign:arm.sign,k,arm.xy[0]*k,arm.xy[1]*k].forEach((v,j)=>p[keys[j]]=v);
    });
  }
}
