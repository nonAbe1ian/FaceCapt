'use strict';
// The user chooses a directory, never a URL. Imported resources are data only.
// Keep just the rig, PNGs and blink / lip-sync groups in this WebView profile.
const models=(()=>{
  let db;
  function open() {
    if(!db)db=new Promise((resolve,reject)=>{
      const req=indexedDB.open('FaceCapt-models',1);
      req.onupgradeneeded=()=>req.result.createObjectStore('models');
      req.onsuccess=()=>resolve(req.result);
      req.onerror=()=>reject(req.error);
    });
    return db;
  }
  async function run(command,...args) {
    const base=await open();
    return new Promise((resolve,reject)=>{
      const t=base.transaction('models',['get','getAllKeys'].includes(command)?'readonly':'readwrite');
      const req=t.objectStore('models')[command](...args);
      t.oncomplete=()=>resolve(req.result);
      t.onabort=()=>reject(t.error);
    });
  }
  function path(s) {
    if(typeof s!=='string'||!s||s.length>1024||/^[\\/]|[:\0]/.test(s))throw Error('不支持模型目录之外的资源。');
    const parts=s.replaceAll('\\','/').split('/').filter(p=>p && p!=='.');
    if(parts.includes('..'))throw Error('模型不能引用上级目录。');
    return parts.join('/').normalize('NFC');
  }
  function manifests(input) {
    const files=new Map();
    for(const f of input) {
      const name=path(f.webkitRelativePath||f.name);
      if(files.has(name))throw Error('文件夹中有重名文件。');
      files.set(name,f);
    }
    const entries=Array.from(files.keys()).filter(k=>/\.model3\.json$/i.test(k) && !k.split('/').some(p=>p.startsWith('.'))).sort();
    if(!entries.length)throw Error('请解压并选择含有 .model3.json、.moc3 和 PNG 贴图的文件夹。');
    return {entries,files};
  }
  async function read({entries,files},index) {
    const file=entries[index],entry=files.get(file);
    if(!entry || entry.size>2*1024*1024)throw Error('模型清单超出限制。');
    let data;
    try {data=JSON.parse(await entry.text());} catch {throw Error('无法读取 .model3.json 清单。');}
    const ref=data?.FileReferences,dir=file.slice(0,file.lastIndexOf('/')+1);
    if(!ref || !Array.isArray(ref.Textures) || !ref.Textures.length || ref.Textures.length>16)
      throw Error('清单需包含 FileReferences 和 1 至 16 张 PNG 贴图。');
    function resource(name,ext) {
      const rel=path(name);
      if(!rel.toLowerCase().endsWith(ext))throw Error('仅支持 '+ext+' 资源。');
      const f=files.get(dir+rel);
      if(!f)throw Error('缺少文件 '+rel+'。请保留贴图子目录和文件名。');
      if(!f.size||f.size>64*1024*1024)throw Error('文件为空或超过 64 MiB。');
      return f;
    }
    const moc=await resource(ref.Moc,'.moc3').arrayBuffer(),atlas=[];
    let pixels=0;
    for(const name of ref.Textures) {
      const f=resource(name,'.png'),header=new DataView(await f.slice(0,24).arrayBuffer());
      if(header.byteLength<24 || header.getUint32(0)!==0x89504e47 || header.getUint32(4)!==0x0d0a1a0a ||
         header.getUint32(12)!==0x49484452)throw Error('PNG 贴图格式无效。');
      const w=header.getUint32(16),h=header.getUint32(20);
      pixels+=w*h;
      if(!w||!h||w>8192||h>8192||pixels>96*1024*1024)throw Error('贴图尺寸过大。');
      atlas.push(new Blob([await f.arrayBuffer()],{type:'image/png'}));
    }
    const groups=(Array.isArray(data.Groups)?data.Groups:[]).filter(g=>['LipSync','EyeBlink'].includes(g?.Name) && Array.isArray(g.Ids));
    return {name:entry.name.slice(0,-12),moc,atlas,groups};
  }
  const selected=()=>{try{return localStorage.getItem('facecapt.model')||'';}catch{return '';}};
  const load=async id=>{
    if(!id)return null;
    const pack=await run('get',id);
    if(!pack)throw Error('找不到本机副本，请重新导入。');
    return pack;
  };
  return {run,selected,load,manifests,read};
})();
