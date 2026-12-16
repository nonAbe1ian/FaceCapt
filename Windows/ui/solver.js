'use strict';
const {min,max,abs,sin,cos,hypot,atan2,exp,tanh}=Math;
const clamp=(v,a=0,b=1)=>max(a,min(b,v));
function smooth(a,b,x) { const t=clamp((x-a)/(b-a)); return t*t*(3-2*t); }
const quiet=(x,d)=>Math.sign(x)*max(0,abs(x)-d);
const minus=(a,b)=>a.map((x,i)=>x-b[i]);
const plus=(a,b)=>a.map((x,i)=>x+b[i]);
const times=(a,k)=>a.map(x=>x*k);
const dot=(a,b)=>a.reduce((s,v,i)=>s+v*b[i],0);
const unit=a=>times(a,1/hypot(...a));
const mix=(a,b,k)=>plus(times(a,1-k),times(b,k));
const lift=p=>(p.form+.38)/(p.form<-.38?.62:1.38);
const form=k=>-.38+clamp(k,-1,1)*(k<0?.62:1.38);

// Capture/Measurements.swift in pixel space. Rotate into the local head basis
// before measuring eye and mouth gaps. Z uses the same units as image width.
function measure({p:points,scores,width,height}) {
  if(points?.length!==478) return null;
  const p=points.map(q=>[q.x*width,q.y*height,q.z*width]);
  const d=(i,j)=>minus(p[i],p[j]), length=(i,j)=>hypot(...d(i,j));
  const w=length(454,234), h=length(152,10), vertical=d(152,10);
  const x=unit(plus(plus(times(d(263,33),1.8),d(454,234)),times(d(356,127),.65)));
  const y=unit(minus(vertical,times(x,dot(x,vertical))));
  const flat=hypot(x[0],x[1]), deg=180/Math.PI;
  if(!(w>8 && h>8 && flat>.4 && y[1]>.13)) return null;
  const x2=[x[0]/flat,x[1]/flat,0], y2=[-x2[1],x2[0],0], foreshorten=max(.82,dot(y,y2));
  const mid=(...ids)=>times(ids.map(i=>p[i]).reduce(plus),1/ids.length);
  const gap=(i,j)=>dot(d(i,j),y2);
  const v={
    templeY:mid(234,454,127,356)[1],faceHeight:h,
    yaw:atan2(x[2],flat)*deg,roll:-atan2(x[1],x[0])*deg,
    pitch:-atan2(y[2],dot(y,y2))*deg*.79+(dot(minus(mid(10,152),p[1]),y2)/h+.055)*33,
    eyeX:0,eyeY:0,slant:dot(minus(mid(336,107),mid(293,63)),y)/h,
    wide:length(291,61)/w, open:max(0,(gap(14,13)*.6+gap(87,82)*.2+gap(317,312)*.2)/(w*foreshorten))
  };
  let weight=0;
  for(const side of ['L','R']) {
    const left=side==='L';
    const center=left?mid(362,263):mid(33,133), iris=p[left?473:468];
    const span=max(1,left?length(263,362):length(133,33));
    const g=left?gap(374,386)*.5+gap(380,385)*.27+gap(373,387)*.23:
                 gap(145,159)*.5+gap(153,158)*.27+gap(144,160)*.23;
    const ratio=v['eye'+side]=clamp(g/(span*foreshorten),0,.7);
    v['brow'+side]=dot(minus(center,left?mid(293,334,296,336):mid(63,105,66,107)),y)/h;
    const k=smooth(.06,.18,ratio);
    v.eyeX+=dot(minus(iris,center),x2)*k/span;
    v.eyeY+=dot(minus(left?mid(386,374):mid(159,145),iris),y2)*k/span;
    weight+=k;
  }
  v.eyeX/=max(.1,weight); v.eyeY/=max(.1,weight);
  const l=mix(p[291],p[308],.31),r=mix(p[61],p[78],.31);
  v.form=dot(minus(mix(p[13],p[14],.26),mix(l,r,.5)),y)/w;
  v.smirk=dot(minus(l,r),y)/w;
  const full=scores?.length===52, s=i=>full?clamp(scores[i]):0;
  Object.assign(v,{
    blinkL:s(9),blinkR:s(10),brightL:s(21),brightR:s(22),
    lookX:(s(15)-s(13)+s(14)-s(16))*.5,lookY:(s(17)-s(11)+s(18)-s(12))*.5,
    down:(s(1)+s(2))*.5,inner:s(3),outer:(s(4)+s(5))*.5,squintL:s(19),squintR:s(20),
    upL:.6*s(4)+.52*s(3)-.68*s(1),upR:.6*s(5)+.52*s(3)-.68*s(2),
    jaw:s(25)*(1-s(27)),smile:(s(44)+s(45))*.5,frown:(s(30)+s(31))*.5,
    round:max(s(38),s(32)*.94),pull:s(45)-s(44)+s(30)-s(31),
    press:(s(36)+s(37))*.5,stretch:(s(46)+s(47))*.5,full:+full
  });
  return Object.values(v).every(Number.isFinite)?v:null;
}

class Solver {
  constructor() {
    this.pose={...config.rest}; this.closed={}; this.lastSeen=-Infinity;
    this.vertical={height:0,velocity:0,tip:0,speed:0};
    this.calibrate();
  }
  calibrate() { this.elevation=0; this.zero=null; this.start=null; this.samples=[]; }
  sample(v,t) {
    this.start??=t;
    const elapsed=t-this.start, readings=this.samples;
    if(min(v.eyeL,v.eyeR)>.082 && max(v.blinkL,v.blinkR)<.68) {
      readings.push(v);
      if(readings.length>96) readings.shift();
    }
    if(!((elapsed>=.72 && readings.length>=7)||(elapsed>=2.2 && readings.length>=3))) return;
    let best=readings.filter(m=>m.open<.027 && m.jaw<.14 && m.round<.5 && m.smile<.68);
    if(best.length<6) {
      if(elapsed<1.75) return;
      best=readings.slice().sort((a,b)=>a.open-b.open).slice(0,max(3,Math.floor(readings.length/3)));
    }
    const n=this.zero={};
    for(const k of Object.keys(v)) {
      const a=best.map(m=>m[k]).sort((a,b)=>a-b);
      n[k]=k==='eyeL'||k==='eyeR'?clamp(a[Math.floor(a.length*2/3)],.115,.48):a[Math.floor(a.length/2)];
    }
    n.open=min(n.open,.013); n.jaw=min(n.jaw,.08);
    n.blinkL=min(n.blinkL,.44); n.blinkR=min(n.blinkR,.44);
    this.samples=[];
  }
  solve(v) {
    const n=this.zero, full=v.full && n.full;
    const d=k=>v[k]-n[k], rel=k=>d(k)/max(.26,1-n[k]);
    const p={yaw:clamp(quiet(d('yaw'),.48)*1.22,-30,30),pitch:clamp(quiet(d('pitch'),.65)*1.32,-27,27),
      roll:clamp(quiet(d('roll'),.35)*1.48,-30,30)};
    for(const side of ['L','R']) {
      const k='eye'+side, ratio=v[k]/n[k];
      const level=smooth(.23,.97,ratio), known=full?smooth(.16,.81,rel('blink'+side)):0;
      this.closed[k]=max(1-level,known)>(this.closed[k]?.61:.86)||ratio<.32;
      const widen=max(smooth(1.12,1.54,ratio),smooth(.12,.60,d('bright'+side)));
      p[k]=this.closed[k]?0:clamp((full?level*.64+(1-known)*.36:level)+.16*widen,.14,1.16);
    }
    if(abs(p.eyeL-p.eyeR)<.3) {
      const avg=(p.eyeL+p.eyeR)*.5;
      p.eyeL=.18*p.eyeL+.82*avg; p.eyeR=.18*p.eyeR+.82*avg;
    }
    const shut=max(p.eyeL,p.eyeR)<.38;
    p.eyeX=shut?this.pose.eyeX:clamp(quiet(d('eyeX')*6.2*(full?.67:1)+.70*d('lookX'),.065),-.94,.94);
    p.eyeY=shut?this.pose.eyeY:clamp(quiet(d('eyeY')*10.3*(full?.56:1)+.75*d('lookY'),.092),-.8,.8);
    const turn=smooth(8,32,abs(d('yaw'))), nod=smooth(5,26,abs(d('pitch'))), oblique=max(turn,nod);
    const distance=max(0,d('open')-.005), jaw=max(0,d('jaw')-.016);
    p.open=clamp((full?distance*4.15+jaw*.39:distance*4.85)*smooth(.001,.013,distance));
    const speech=smooth(.003,.042,distance), narrow=smooth(.018,.10,-d('wide'));
    p.purse=clamp((full?.60*narrow+1.06*rel('round'):1.20*narrow)-.095-oblique*.09);
    const arc=d('form'), band=.0046+turn*.004+nod*.003;
    const rise=clamp((arc-band-.00048*max(0,-d('pitch')-4)-.0035*speech)*26);
    const drop=clamp((-arc-band-.15*min(.12,distance)-.003*speech)*31);
    const expand=clamp((d('wide')-.016)*14);
    let up=rise*(1.18-.26*speech)+expand*min(rise,.28), down=drop*1.22;
    if(full) {
      const raise=clamp((rel('smile')-.055-.045*speech-.045*oblique)*1.18);
      const lower=clamp((d('frown')-.018-oblique*.046)*5.3);
      up=(.73*raise+rise*(.51-.11*speech-.14*oblique)+.16*expand*max(raise,rise))*
        (1-.5*clamp(d('stretch')*2.2)*(1-raise));
      down=.91*drop+.76*lower+.20*clamp(d('press')*2)*max(drop,lower);
    }
    const signed=quiet(up-down,.029);
    p.form=form(clamp(signed*(signed<0?1.18:1.04),-1,1)*(1-(signed<0?.34:.91)*p.purse));
    const tilt=quiet(d('smirk'),.006+.016*turn+.005*nod);
    p.smirk=clamp(full?21*tilt+.87*quiet(d('pull'),.065+oblique*.115):31*tilt,-1,1)*
        (1-.86*p.purse)*(1-.43*oblique);
    p.blush=smooth(.45,.99,lift(p));
    const angle=quiet(d('slant'),.0036+nod*.005+turn*.003);
    const lowered=max(0,d('down')-.058-.13*oblique), raised=max(0,d('inner')-.72*max(0,d('outer'))-.042);
    p.slant=clamp((full?33*angle+1.18*lowered-1.22*raised:50*angle)*(1-.43*oblique),-1,1);
    for(const side of ['L','R']) {
      const g=d('brow'+side)*(full?15.8:22.5)+.88*d('up'+side);
      p['brow'+side]=clamp(quiet(g,.066+oblique*.078)*(1-.38*oblique),-1,1);
    }
    for(const side of ['L','R']) {
      const press=.18*max(0,p.slant)+.26*clamp(d('squint'+side)-.07);
      p['eye'+side]=clamp(p['eye'+side]*(1-press+.065*max(0,p.browL+p.browR-.58)),0,1.18);
    }
    return p;
  }
  advance(frame,mirror,gain) {
    const t=frame.now/1000,dt=clamp(t-(this.time??t-.05),.004,.12);
    this.time=t;
    const v=measure(frame);
    let target=config.rest;
    if(v) {
      this.lastSeen=t;
      if(!this.zero) this.sample(v,t);
      target=this.zero?this.solve(v):{...config.rest,form:-.38};
      if(this.zero) {
        const span=max(8,(v.faceHeight+this.zero.faceHeight)*.5);
        this.elevation=Math.tanh(quiet((this.zero.templeY-v.templeY)/span,.012)*4.4);
      }
    } else if(t-this.lastSeen<.115) target=this.pose;
    else { this.closed={}; this.elevation=0; if(!this.zero) this.calibrate(); }
    for(const k of config.keys.slice(0,15)) {
      const delta=target[k]-this.pose[k], a=abs(delta);
      let rate=8.8;
      if(v && this.zero) {
        if(k==='eyeL'||k==='eyeR') {
          if(target[k]===0) { this.pose[k]=0; continue; }
          rate=20+26*a;
        } else if(k==='open') rate=26+26*a;
        else if(k==='purse') rate=17+16*a;
        else if(k==='form') rate=10.5+12*min(1,a);
        else if(k==='eyeX'||k==='eyeY') rate=8+14*a;
        else if(k==='blush') rate=7.5;
        else if(['yaw','pitch','roll'].includes(k)) rate=8+min(32,a*2.4);
        else rate=10+9*a;
      }
      const next=this.pose[k]+(1-exp(-rate*dt))*delta;
      this.pose[k]=abs(target[k]-next)<.001?target[k]:next;
    }
    // Same bounded two-stage response as VerticalFollow on the Mac.
    const s=this.vertical, steps=max(1,Math.ceil(dt*120-1e-8)), h=dt/steps;
    for(let j=0;j<steps;j++) {
      s.velocity+=((this.elevation-s.height)*169-22.1*s.velocity)*h;
      s.height+=s.velocity*h;
      s.speed+=((s.height-s.tip)*67.24-9.35*s.speed)*h;
      s.tip+=s.speed*h;
    }
    const p={...this.pose,bodyLift:clamp(s.height,-1,1),hairBounce:clamp(1.37*(s.height-s.tip),-1,1)};
    if(mirror) {
      for(const k of ['yaw','roll','eyeX','smirk']) p[k]*=-1;
      [p.eyeL,p.eyeR]=[p.eyeR,p.eyeL]; [p.browL,p.browR]=[p.browR,p.browL];
    }
    if(v && this.zero) {
      p.form=form(lift(p)*gain);
      for(const k of ['smirk','slant','browL','browR']) p[k]=clamp(p[k]*gain,-1,1);
      p.purse=clamp(p.purse*(1+.5*(gain-1))); p.blush=clamp(p.blush*gain);
    }
    return p;
  }
}
