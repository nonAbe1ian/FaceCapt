'use strict';
const $=id=>document.getElementById(id);
const all=s=>Array.from(document.querySelectorAll(s));
const icons={
  smile:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M8 14q4 5 8 0M9 9v1m6-1v1',
  hand:'M7 12V5a1.5 1.5 0 0 1 3 0v6V3a1.5 1.5 0 0 1 3 0v8V5a1.5 1.5 0 0 1 3 0v7V8a1.5 1.5 0 0 1 3 0v7q0 7-7 7-4 0-6-3l-4-6q-1-4 3-2l2 3z',
  camera:'M4 5h10q2 0 2 2v10q0 2-2 2H4q-2 0-2-2V7q0-2 2-2M16 10l6-4v12l-6-4',
  tune:'M3 6h4m4 0h10M3 12h10m4 0h4M3 18h4m4 0h10M7 6a2 2 0 1 1 4 0 2 2 0 1 1-4 0M13 12a2 2 0 1 1 4 0 2 2 0 1 1-4 0M7 18a2 2 0 1 1 4 0 2 2 0 1 1-4 0',
  panel:'M5 4h14q2 0 2 2v12q0 2-2 2H5q-2 0-2-2V6q0-2 2-2M14 4v16',
  zoom:'M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0M15 15l6 6M7 10h6m-3-3v6',
  down:'M6 9l6 6 6-6',prev:'M6 5v14M18 5L8 12l10 7z',next:'M18 5v14M6 5l10 7-10 7z',
  play:'M7 5v14l12-7z',pause:'M8 5v14m8-14v14',stop:'M6 6h12v12H6z',close:'M6 6l12 12m0-12L6 18',
  shield:'M12 2l8 3v7q0 6-8 10-8-4-8-10V5zM9 12l2 2 4-4',
  cross:'M20 12a8 8 0 1 1-16 0 8 8 0 1 1 16 0M12 2v5m0 10v5M2 12h5m10 0h5'
};
const icon=k=>'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="'+icons[k]+'"'+
  (['stop','play','next','prev'].includes(k)?' fill="currentColor"':'')+' /></svg>';
all('i[data-icon]').forEach(el=>el.outerHTML=icon(el.dataset.icon));
const time=()=>performance.now()/1000;
const native=location.hostname==='facecapt.invalid'?window.chrome?.webview:null;
const video=document.querySelector('video');
let fps=20,zoom=1,draw,mode='idle',playing=false,index=0,playStart=0,until=0,dirty=true;
let solver,hair=new Hair(),arms=new Arms(),moods=new Moods(),livePose=config.rest;
let worker,stream,session=0,busy=false,ready=false,lastFrame=-Infinity,lastTime=-1;
let faceFrame,palms=[],manual=0,side=0,rate=0,rateStart=0,frameCount=0;
let popup=null,outputState='closed',outputTimer,noticeTimer;
const live=()=>mode==='capture', demo=()=>mode==='demo';
const mirror=()=>$('mirror').checked;
const automatic=()=>$('hands').checked;
const follow=()=>automatic() && $('follow').checked && manual>0 && manual<4;
function invalidate(duration=0) { dirty=true; until=max(until,time()+duration); }
function message(s,sticky=false) {
  clearTimeout(noticeTimer); $('notice').textContent=s; $('notice').hidden=!s;
  if(!sticky) noticeTimer=setTimeout(()=>$('notice').hidden=true,6000);
}
function status(title,hint='') {
  $('status').textContent=title; $('status').classList.toggle('active',title==='追踪中');
  $('hint').textContent=hint; $('hint').hidden=!hint;
  $('calibrate').disabled=!live()||!ready;
  $('capture').disabled=!draw||live(); $('stop').disabled=mode==='idle';
  $('demo').hidden=demo(); $('transport').hidden=!demo();
  $('traceLabel').textContent=demo()?'模拟骨架':live()?'识别骨架':'面部骨架';
  $('actual').textContent=demo()?(playing?'30 FPS':'已暂停'):rate?rate+' FPS':'';
  $('handstate').textContent=!automatic()?'已关闭识别，可手动预览。':!live()?'面捕时可根据手型自动抬手。':
    palms.length?'已检测到 '+palms.length+' 只手':'请将手掌移入镜头范围。';
  invalidate();
}
function choose(group,index) {
  all('#'+group+' button').forEach((b,i)=>{ b.classList.toggle('selected',i===index); b.setAttribute('aria-pressed',i===index); });
}
function panel(id) {
  all('.pop').forEach(el=>el.hidden=el.id!==id||!el.hidden);
  if(all('.pop').some(el=>!el.hidden) && document.querySelector('aside').hidden) $('collapse').click();
  all('[data-panel]').forEach(b=>{
    const open=!$(b.dataset.panel).hidden;
    b.classList.toggle('selected',open); b.setAttribute('aria-expanded',open);
  });
}
all('.pop').forEach(el=>{
  const close=document.createElement('button');
  close.textContent='完成'; close.onclick=()=>panel(''); close.className='done';
  el.append(close);
});
all('[data-panel]').forEach(b=>b.onclick=()=>panel(b.dataset.panel));
document.addEventListener('pointerdown',e=>{if(!e.target.closest('.pop,[data-panel]')) panel('');});
$('collapse').onclick=()=>{
  const aside=document.querySelector('aside'); aside.hidden=!aside.hidden;
  $('collapse').classList.toggle('selected',aside.hidden); invalidate();
};
$('zoom').onclick=()=>{ zoom=zoom===1?1.37:1; $('zoom').classList.toggle('selected',zoom!==1); invalidate(); };

function selectMood(n) {
  moods.select(n===moods.index?0:n,time());
  choose('tiles',moods.index-1);
  invalidate(.3);
}
config.moods.slice(1).forEach(({title},i)=>{
  const tile=document.createElement('button'), pic=document.createElement('div');
  pic.style.backgroundPosition=(i%3)*50+'% '+Math.floor(i/3)*50+'%';
  tile.append(pic,title);tile.title='Ctrl+'+(i+1);tile.onclick=()=>selectMood(i+1);
  $('tiles').append(tile);
});
$('natural').onclick=()=>selectMood(0);
config.groups.forEach(({title},i)=>{
  $('levels').insertAdjacentHTML('beforeend','<label>'+title+'<input type="range" value="100" id="level'+i+'"><output for="level'+i+'"></output></label>');
});
function refreshHand() {
  $('follow').disabled=!automatic()||manual===4;
  if($('follow').disabled) $('follow').checked=false;
  choose('signs',manual-1); choose('sides',side);
  arms.clear(); invalidate(1);
}
all('#signs button').forEach((b,i)=>b.onclick=()=>{manual=manual===i+1?0:i+1; refreshHand();});
all('#sides button').forEach((b,i)=>b.onclick=()=>{side=i;refreshHand();});
$('follow').onchange=()=>{if($('follow').checked && !manual) manual=1; refreshHand();};
$('resetHands').onclick=()=>{manual=0;$('follow').checked=false;refreshHand();};
$('resetMotion').onclick=()=>{
  $('motion').checked=true;
  all('#levels input').forEach(el=>{el.value=100;el.oninput();});
};
function save() {
  try { localStorage.setItem('facecapt',JSON.stringify({fps,mirror:mirror(),hands:automatic(),gain:$('gain').value})); } catch {}
}
const rates=[15,20,30];
try {
  const prefs=JSON.parse(localStorage.getItem('facecapt')||'{}');
  if(rates.includes(prefs.fps)) fps=prefs.fps;
  for(const k of ['mirror','hands']) if(typeof prefs[k]==='boolean') $(k).checked=prefs[k];
  if(prefs.gain) $('gain').value=prefs.gain;
} catch {}
choose('fps',rates.indexOf(fps));
all('#fps button').forEach((b,i)=>b.onclick=()=>{
  if(fps===rates[i]) return;
  fps=rates[i]; choose('fps',i); save();
  if(live()) start(true);
});
all('output').forEach(out=>{
  const input=$(out.getAttribute('for'));
  input.oninput=()=>{out.value=input.value+'%';invalidate();save();};
  input.oninput();
});
$('motion').onchange=()=>invalidate();
$('mirror').onchange=()=>{save();arms.clear();invalidate();};
$('hands').onchange=()=>{
  save();palms=[];refreshHand();
  if(worker) worker.postMessage({type:'hands',on:automatic()});
};
['左眼','右眼','张口','嘴角'].forEach(name=>$('gauges').insertAdjacentHTML('beforeend',
  '<div class="gauge">'+name+'<b></b><div><span></span></div></div>'));
const gauges=all('.gauge').map(el=>[el.querySelector('b'),el.querySelector('span')]);

// Camera sessions are independent. A pending permission request or inference
// reply cannot restart capture after Stop, a device change or minimization.
async function listCameras() {
  try {
    const list=(await navigator.mediaDevices.enumerateDevices()).filter(d=>d.kind==='videoinput' && d.deviceId);
    const sel=$('cameras'), id=stream?.getVideoTracks()[0]?.getSettings().deviceId??sel.value;
    sel.replaceChildren(new Option('系统默认摄像头',''));
    list.forEach((d,i)=>sel.add(new Option(d.label||'摄像头 '+(i+1),d.deviceId)));
    if(list.some(d=>d.deviceId===id)) sel.value=id;
  } catch {}
}
navigator.mediaDevices?.addEventListener('devicechange',listCameras);
$('cameras').onchange=()=>{ if(live()) start(true); };
function stop() {
  ++session;
  stream?.getTracks().forEach(t=>t.stop());
  stream=null; video.srcObject=null;
  worker?.terminate(); worker=null; ready=busy=playing=false;
  lastTime=-1;lastFrame=-Infinity;frameCount=rate=0;
  mode='idle'; faceFrame=null;palms=[];livePose=config.rest;
  solver=null;hair=new Hair();arms=new Arms();
  manual=0;$('follow').checked=false;refreshHand();
  status('待机','摄像头已关闭');
}
function failure(id,s) { if(id===session) { stop(); message(s,true); } }
let visionLoader;
function loadVision() {
  return visionLoader??=new Promise((resolve,reject)=>{
    const script=document.createElement('script');
    script.src='vision.js';script.onload=resolve;script.onerror=reject;
    document.head.append(script);
  });
}
async function start(restart=false) {
  const prevHand=manual,prevFollow=$('follow').checked;
  stop(); message('');
  if(!restart) selectMood(0);
  else { manual=prevHand; $('follow').checked=prevFollow;refreshHand(); }
  const id=session;
  mode='capture'; solver=new Solver(); status('授权中','请允许访问摄像头');
  try {
    const camera=$('cameras').value;
    const input=await navigator.mediaDevices.getUserMedia({audio:false,video:{
      ...(camera?{deviceId:{exact:camera}}:{}), width:{ideal:640},height:{ideal:480},frameRate:{ideal:fps}
    }});
    if(id!==session) {input.getTracks().forEach(t=>t.stop());return;}
    stream=input;video.srcObject=input;
    input.getVideoTracks()[0].onended=()=>failure(id,'摄像头已断开。请检查连接并重新启动面捕。');
    status('准备中','正在载入离线模型');
    listCameras();
    await Promise.all([video.play(),loadVision()]);
    if(id!==session) return;
    const url=URL.createObjectURL(window.inferenceSource);
    try { worker=new Worker(url); } finally {URL.revokeObjectURL(url);}
    worker.onerror=()=>failure(id,'离线模型启动失败。请完整解压后重试。');
    worker.onmessage=({data})=>{
      if(id!==session) return;
      if(data.type==='error') return failure(id,'识别中断。请检查图形加速是否可用，再重新启动。');
      if(data.type==='handError') {
        $('hands').checked=false;refreshHand();message('无法启动手势识别，已保留面捕。');return;
      }
      if(data.type==='ready') {
        ready=true; rateStart=performance.now(); status('寻找面部','请面向镜头'); return;
      }
      busy=false;
      faceFrame=data;
      livePose=solver.advance(data,mirror(),Number($('gain').value)/100);
      if(data.palms && automatic()) {
        palms=data.palms;
        arms.observe(data,mirror(),follow()?{side,sign:manual}:null);
      }
      frameCount++;
      if(data.now-rateStart>=1000) {
        rate=Math.round(frameCount*1000/(data.now-rateStart));frameCount=0;rateStart=data.now;
      }
      if(!data.p) status('寻找面部','请面向镜头');
      else if(!solver.zero) status('校准中','请自然睁眼，放松嘴角');
      else status('追踪中');
    };
    worker.postMessage({type:'init',fps,hands:automatic()});
    setTimeout(()=>{if(id===session && !faceFrame) failure(id,'未收到视频帧。请检查摄像头并重试。');},15000);
  } catch(e) {
    const msg={NotAllowedError:'未获摄像头授权。请在系统隐私设置和应用中允许相机访问后重试。',
      NotReadableError:'无法读取摄像头。请关闭占用设备的应用后重试。',
      NotFoundError:'未找到摄像头。请连接设备，或先试试动作演示。',
      OverconstrainedError:'所选设备不可用。请选择其他摄像头。'};
    failure(id,msg[e.name]||'无法启动面捕。请检查离线资源和相机权限。');
  }
}
async function sendFrame(now) {
  if(!ready || busy || video.readyState<2 || now-lastFrame<1000/fps-2 || lastTime===video.currentTime) return;
  const id=session;
  busy=true;
  lastTime=video.currentTime;
  lastFrame=now-lastFrame>200?now:max(now-10,lastFrame+1000/fps);
  try {
    const frame=await createImageBitmap(video);
    if(id!==session) { frame.close(); return; }
    worker.postMessage({type:'frame',frame,now},[frame]);
  } catch {failure(id,'读取视频帧失败。请重新启动面捕。');}
}
$('capture').onclick=()=>start();
$('stop').onclick=()=>{ stop();message(''); };
$('calibrate').onclick=()=>{solver?.calibrate();status('校准中','请自然睁眼，放松嘴角');};
function pause(on) {
  playing=!on; playStart=time()-index/config.fps;
  $('play').innerHTML=icon(playing?'pause':'play');status('演示中');
}
function seek(i) {
  index=(i+config.frames.length)%config.frames.length;
  $('timeline').value=index; $('frame').textContent=String(index+1).padStart(3,'0')+' / 360'; invalidate();
}
$('demo').onclick=()=>{
  if(demo()) return stop();
  stop();message('');selectMood(0);mode='demo';seek(0);pause(false);
};
$('endDemo').onclick=stop;
$('play').onclick=()=>pause(playing);
$('prev').onclick=()=>{pause(true);seek(index-1);};
$('next').onclick=()=>{pause(true);seek(index+1);};
$('timeline').oninput=()=>{pause(true);seek(Number($('timeline').value));};

// Share a local model key and pose, never camera pixels.
function sendOutput(p) {
  if(outputState!=='ready') return;
  const msg='pose:'+JSON.stringify([config.keys.map(k=>p[k]),zoom,modelId,p.companionTime]);
  if(native) native.postMessage(msg);
  else if(popup && !popup.closed) popup.postMessage(msg,'*');
  else outputEvent('closed');
}
function outputEvent(msg) {
  if(msg==='minimize') { stop();closeOutput();return; }
  if(msg!=='ready' && msg!=='closed') return;
  clearTimeout(outputTimer);
  outputState=msg; if(msg==='closed') popup=null;
  $('output').textContent=msg==='ready'?'关闭会议画面':'打开会议画面';
  $('output').disabled=false;invalidate();
}
function closeOutput() {
  if(native) native.postMessage('close'); else popup?.close();
  outputEvent('closed');
}
native?.addEventListener('message',e=>outputEvent(e.data));
window.addEventListener('message',e=>{if(popup && e.source===popup) outputEvent(e.data);});
$('output').onclick=()=>{
  if(outputState!=='closed') return closeOutput();
  outputState='opening'; $('output').textContent='正在打开…';$('output').disabled=true;
  if(native) native.postMessage('open');
  else {
    popup=window.open('output.html','_blank','popup,width=960,height=540');
    if(!popup) {outputEvent('closed');message('请允许本地应用弹出会议窗口。');return;}
  }
  outputTimer=setTimeout(()=>{closeOutput();message('会议窗口启动失败，请重新打开。');},10000);
};
window.addEventListener('pagehide',()=>{stop();closeOutput();});
document.addEventListener('visibilitychange',()=>{
  if(document.hidden && !native) { stop();closeOutput(); }
});
document.addEventListener('keydown',e=>{
  if(e.key==='Escape') return panel('');
  if(e.ctrlKey) {
    const k=e.key.toLowerCase();
    const shortcuts={r:'capture',d:'demo',k:'calibrate',m:'mirror',i:'motion','=':'zoom','\\':'collapse'};
    if(k==='r' && live()) stop();
    else if(shortcuts[k]) $(shortcuts[k]).click();
    else if(/^\d$/.test(k)) selectMood(Number(k));
    else if(k==='o')panel('models');
    else if(['p','e','g','v'].includes(k)) panel(({p:'physics',e:'mood',g:'gesture',v:'meeting'})[k]);
    else return;
    e.preventDefault();
  } else if(demo() && !e.target.matches('input:not(#timeline),select')) {
    const cmd=({' ':'play',ArrowLeft:'prev',ArrowRight:'next'})[e.key];
    if(cmd) {e.preventDefault();$(cmd).click();}
  }
});

function monitor(p) {
  for(const k of ['yaw','pitch','roll']) $(k).textContent=Math.round(p[k])+'°';
  const corner=live() && solver.zero?lift(p):p.form;
  [p.eyeL,p.eyeR,p.open,corner].forEach((value,i)=>{
    const [label,bar]=gauges[i],n=Math.round(abs(value)*100);
    label.textContent=(i===3 && n?(value<0?'下撇 ':'上扬 '):'')+n+'%';
    bar.style.width=min(100,n)*(i===3?.5:1)+'%';
    if(i===3) bar.style.marginLeft=(50+min(0,value)*50)+'%';
  });
  const el=$('trace'),c=el.getContext('2d'),w=el.clientWidth,h=el.clientHeight;
  if(!w || !h) return;
  if(el.width!==2*w || el.height!==2*h){el.width=2*w;el.height=2*h;}
  c.setTransform(2,0,0,2,0,0);c.clearRect(0,0,w,h);c.lineJoin='round';
  const eye='#86ede5',stroke='#d8ceff',mesh='#ac9be278',lip='#ffaccf';
  function line(arr,color,close=false,thick=1) {
    c.strokeStyle=color;c.lineWidth=thick;c.beginPath();
    arr.forEach(([x,y])=>c.lineTo(x,y));
    if(close)c.closePath();c.stroke();
  }
  function dotAt([x,y],r,color){ c.fillStyle=color;c.beginPath();c.arc(x,y,r,0,7);c.fill(); }
  const list=(n,fn)=>Array.from({length:n},(_,i)=>fn(i,i*2*Math.PI/n));
  const size=$('hint').hidden?h-15:h-40;
  function place(points,x,y,maxWidth,maxHeight) {
    const q=points.map(v=>[(mirror()?1-v.x:v.x)*faceFrame.width,v.y*faceFrame.height]);
    const xs=q.map(v=>v[0]),ys=q.map(v=>v[1]);
    const s=min(maxWidth/max(1,max(...xs)-min(...xs)),maxHeight/max(1,max(...ys)-min(...ys)));
    const cx=(max(...xs)+min(...xs))/2,cy=(max(...ys)+min(...ys))/2;
    return q.map(([u,v])=>[x+s*(u-cx),y+s*(v-cy)]);
  }
  if(live() && faceFrame?.p) {
    const pts=place(faceFrame.p,w/2,size/2+8,w*.48,size);
    pts.forEach((pt,i)=>{if(i%2===0)dotAt(pt,.8,mesh);});
    const trace=(ids,color,close=true)=>line(ids.map(i=>pts[i]),color,close);
    trace([10,338,297,332,284,251,389,356,454,323,361,288,397,365,379,378,400,377,152,
      148,176,149,150,136,172,58,132,93,234,127,162,21,54,103,67,109],stroke);
    trace([33,160,159,158,133,153,145,144],eye);trace([263,387,386,385,362,380,374,373],eye);
    trace([70,63,105,66,107],stroke,false);trace([300,293,334,296,336],stroke,false);
    trace([168,6,197,195,5,4,1],stroke,false);
    trace([61,40,37,0,267,270,291,321,314,17,84,91],lip);
    trace([78,95,87,14,317,324,308,310,312,13,82,80],lip);
    [468,473].forEach(i=>dotAt(pts[i],1.8,eye));
  } else {
    c.save();
    if(!demo()) c.globalAlpha=.6;
    c.translate(w/2,size*.5+8);c.rotate(-p.roll*Math.PI/180);
    const xy=(x,y)=>[size*.49*(x+p.yaw/140*(1-y*y)),size*.49*(y-p.pitch/130*(1-x*x))];
    const outline=list(36,(_,a)=>xy(.8*sin(a)*(1-.15*max(0,-cos(a))),-cos(a)));
    line(outline,stroke,true); outline.forEach(pt=>dotAt(pt,1,stroke));
    const grid=[-.73,-.42,-.12,.18,.46,.71].map(y=>list(7,j=>xy((j-3)*.25*Math.sqrt(1-y*y),y+.02*abs(j-3))));
    grid.forEach(row=>line(row,mesh));
    for(let i=1;i<6;i++) {
      line([outline[0],...grid.map(row=>row[i]),outline[18]],mesh);
      grid.slice(0,-1).forEach((row,j)=>line([row[i],grid[j+1][i+(i<3?1:-1)]],mesh,false,.55));
    }
    for(const d of [-1,1]) {
      const x=d*.32,open=d>0?p.eyeL:p.eyeR;
      line(list(7,i=>xy(x+(i-3)*.06,-.29+.008*(i-3)**2-(d>0?p.browL:p.browR)*.08)),stroke);
      line(list(18,(_,a)=>xy(x+.18*cos(a),-.09+.085*open*sin(a))),eye,true);
      if(open>.35)dotAt(xy(x+.06*p.eyeX,-.09-.035*p.eyeY),1.7,eye);
    }
    line(list(24,(_,a)=>xy((.25-.14*p.purse)*cos(a),.46+(.035+.12*p.open)*sin(a)-.08*p.form*cos(a)**2)),lip,true);
    c.restore();
  }
  if(live() && faceFrame) palms.forEach(hand=>{
    const left=(hand[0].x<.5)!==mirror();
    const pts=place(hand,w*(left?.15:.85),h*.55,w*.21,h*.46);
    for(const a of [1,5,9,13,17]) line([0,a,a+1,a+2,a+3].map(i=>pts[i]),stroke);
    line([5,9,13,17].map(i=>pts[i]),stroke); pts.forEach(pt=>dotAt(pt,1.35,eye));
  });
}

let lastPaint=0;
function tick(ms) {
  const now=ms/1000;
  if(live()) sendFrame(ms);
  if(playing) {
    const target=Math.floor((now-playStart)*config.fps);
    if(target>=0 && target%config.frames.length!==index) seek(target);
  }
  if(live() && (manual || palms.length || arms.arms.some(a=>a.height)) && ms-lastPaint>=32) dirty=true;
  const companion=draw.restOpening!==undefined;
  if(companion && mode==='idle' && ms-lastPaint>=1000/24-1) dirty=true;
  if(dirty || now<until) {
    const dt=clamp((ms-lastPaint)/1000,0,.12);
    lastPaint=ms;dirty=false;
    let p={...(live()?livePose:config.rest)};
    if(demo()) config.keys.forEach((k,i)=>p[k]=config.frames[index][i]);
    else if(live()) hair.apply(p,dt);
    if(companion) {
      // Both windows share a playhead. Paused demos must keep the pet still.
      p.companionTime=demo()?index/config.fps:Math.max(0,now-draw.companionStart);
      if(mode==='idle') {
        const frame=config.companionIdle[Math.floor(p.companionTime*config.fps)%config.companionIdle.length];
        config.keys.forEach((k,i)=>p[k]=frame[i]);
        p.open=draw.restOpening;
      }
    }
    const fixed=manual && !(live() && follow());
    if(!demo() || fixed) {
      const signs=[0,0,0];
      signs[manual===4?2:side]=manual;
      arms.apply(p,now,dt,fixed?signs:null);
    }
    monitor(live()?livePose:p);
    config.groups.forEach(({axes},i)=>{
      const weight=$('motion').checked?Number($('level'+i).value)/100:0;
      if(weight!==1) for(const k of axes)p[k]*=weight;
    });
    moods.apply(p,now,live(),Number($('strength').value)/100);
    draw(p,zoom);sendOutput(p);
  }
  requestAnimationFrame(tick);
}
new ResizeObserver(()=>invalidate()).observe($('stage'));
