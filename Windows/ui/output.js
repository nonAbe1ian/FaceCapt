'use strict';
const host=location.hostname==='facecapt.invalid'?window.chrome?.webview:null;
function notify(name) {
  if(host) host.postMessage(name); else window.opener?.postMessage(name,'*');
}
let last=[config.rest,1],requested,serial=0,render;
function paint(){render?.(last[0],last[1],true);}
async function selectOutput(id) {
  const turn=++serial;
  requested=id;
  const old=document.querySelector('canvas'),next=old.cloneNode(false);
  old.hidden=true;
  try {
    const fresh=await makeRenderer(next,await models.load(id));
    if(turn!==serial){fresh.dispose();return;}
    next.hidden=false;
    old.replaceWith(next);
    render?.dispose();render=fresh;
    paint();notify('ready');
  } catch {
    if(turn===serial) {notify('closed');window.close();}
  }
}
function update({data}) {
  if(typeof data!=='string'||!data.startsWith('pose:'))return;
  const [values,zoom,id,companionTime]=JSON.parse(data.slice(5));
  last=[Object.fromEntries(config.keys.map((k,i)=>[k,values[i]])),zoom];
  if(Number.isFinite(companionTime))last[0].companionTime=companionTime;
  if(id!==requested)selectOutput(id);else paint();
}
if(host)host.addEventListener('message',update);
else window.addEventListener('message',e=>{if(e.source===window.opener)update(e);});
window.onresize=paint;
window.addEventListener('pagehide',()=>notify('closed'));
selectOutput(models.selected());
