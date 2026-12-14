'use strict';
const host=location.hostname==='facecapt.invalid'?window.chrome?.webview:null;
function notify(name) {
  if(host) host.postMessage(name); else window.opener?.postMessage(name,'*');
}
makeRenderer(document.querySelector('canvas')).then(render=>{
  let last=[config.rest,1];
  function paint(){render(last[0],last[1],true);}
  function update({data}) {
    if(typeof data!=='string'||!data.startsWith('pose:')) return;
    const [values,zoom]=JSON.parse(data.slice(5));
    last=[Object.fromEntries(config.keys.map((k,i)=>[k,values[i]])),zoom]; paint();
  }
  if(host) host.addEventListener('message',update);
  else window.addEventListener('message',e=>{if(e.source===window.opener)update(e);});
  window.onresize=paint;
  paint();notify('ready');
}).catch(()=>{notify('closed');window.close();});
window.addEventListener('pagehide',()=>notify('closed'));
