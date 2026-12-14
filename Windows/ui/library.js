'use strict';
let modelId='',switching=false,folderSelection;
const modelPick=$('modelPick'),folder=$('modelFolder'),variants=$('variants');
function modelNote(text) {$('modelNote').textContent=text;}
async function modelMenu() {
  const keys=await models.run('getAllKeys');
  modelPick.replaceChildren(new Option('达妮娅 · 内置',''));
  for(const id of keys)modelPick.add(new Option(id.slice(37),id));
  modelPick.value=modelId;
}
function contextLoss(e) {
  if(e.target!==$('portrait'))return;
  e.preventDefault();stop();closeOutput();location.reload();
}
async function switchModel(id,pack=null) {
  if(switching)return;
  switching=true;
  const old=$('portrait'),next=old.cloneNode(false);
  modelPick.disabled=$('browseModel').disabled=$('removeModel').disabled=$('useVariant').disabled=true;
  try {
    modelNote('正在检查模型与贴图…');
    const fresh=!!pack;
    if(!fresh)pack=await models.load(id);
    const render=await makeRenderer(next,pack);
    // Test the new renderer before touching the live canvas or remembered model.
    render(config.rest,1);
    if(fresh) {
      id=crypto.randomUUID()+'|'+pack.name;
      await models.run('put',pack,id);
    }
    if(id)localStorage.setItem('facecapt.model',id);else localStorage.removeItem('facecapt.model');
    const previous=draw;
    old.replaceWith(next);
    next.addEventListener('webglcontextlost',contextLoss);
    modelId=id;draw=render;
    previous?.dispose();
    const title=pack?.name||'达妮娅';
    next.setAttribute('aria-label',title+'角色');
    document.title='FaceCapt · '+title;
    document.querySelector('.signature b').textContent=title;
    document.querySelector('.signature em').textContent=id?'':'蓝铃午梦';
    document.querySelector('.signature small').textContent=id?'LIVE2D':'DENIA';
    modelNote(id?(render.mapped?'已绑定 '+render.mapped+' 个参数，识别范围取决于模型。':'没有匹配的标准参数，当前只能静态预览。'):'内置模型支持全部动作、表情与手势。');
    invalidate();
    if(fresh)await modelMenu();else modelPick.value=id;
  } catch(e) {
    modelPick.value=modelId;
    next.getContext('webgl2')?.getExtension('WEBGL_lose_context')?.loseContext();
    modelNote('保留原角色。'+(e.message||'无法导入，请检查模型。'));
    throw e;
  } finally {
    switching=false;
    modelPick.disabled=$('browseModel').disabled=$('useVariant').disabled=false;
    $('removeModel').disabled=!modelId;
  }
}
$('browseModel').onclick=()=>folder.click();
modelPick.onchange=()=>switchModel(modelPick.value).catch(()=>{});
$('removeModel').onclick=async()=>{
  const previous=modelId;
  if(!previous || !confirm('移除当前模型的本机副本？原文件夹会保留。'))return;
  try {await switchModel('');await models.run('delete',previous);await modelMenu();}
  catch {modelNote('未能移除模型副本。');}
};
function clearFolder() {
  folder.value='';folderSelection=null;
  variants.replaceChildren();$('variantBox').hidden=true;
}
async function importSelection() {
  try {
    const pack=await models.read(folderSelection,variants.selectedIndex);
    await switchModel('',pack);
  } catch(e) {modelNote('导入失败，保留原角色。'+(e.message||'请检查模型。'));}
  finally {clearFolder();}
}
$('useVariant').onclick=importSelection;
folder.onchange=async()=>{
  try {
    if(!folder.files.length)return;
    folderSelection=models.manifests(folder.files);
    variants.replaceChildren();
    for(const path of folderSelection.entries)variants.add(new Option(path));
    if(folderSelection.entries.length===1)await importSelection();
    else {$('variantBox').hidden=false;modelNote('找到多个模型，请选择要导入的清单。');}
  } catch(e){clearFolder();modelNote(e.message);}
};
async function startLibrary() {
  // Restore in a single GPU context. If the local copy is missing or
  // incompatible, fall back to the included character on a fresh canvas.
  try {
    await modelMenu();
    const saved=models.selected();
    if(saved)await switchModel(saved);
  } catch {
    try{localStorage.removeItem('facecapt.model');}catch{}
    modelNote('本机模型不可用，已恢复内置角色。');
  }
  if(!draw) {
    draw=await makeRenderer($('portrait'));
    $('portrait').addEventListener('webglcontextlost',contextLoss);
  }
  $('browseModel').disabled=false;
  $('progress').hidden=true;
  refreshHand();status('待机','摄像头已关闭');
  listCameras();requestAnimationFrame(tick);
}
startLibrary().catch(e=>{$('progress').textContent=e.message||'无法载入角色，请重新解压。';});
