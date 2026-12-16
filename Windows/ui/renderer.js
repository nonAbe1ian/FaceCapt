'use strict';
function bytes(base64) {
  return Uint8Array.fromBase64 ? Uint8Array.fromBase64(base64) :
    Uint8Array.from(atob(base64), ch => ch.charCodeAt(0));
}

function bindingFor(id,groups) {
  const key=id.toLowerCase().replace(/[-_ ]/g,'');
  if(Object.hasOwn(config.aliases,key)) return config.aliases[key];
  const eyes=groups.find(g=>g.Name==='EyeBlink' && g.Ids.includes(id))?.Ids;
  if(eyes) return [eyes[0]===id?'eyeL':'eyeR',eyes.length===1?'both':'eye'];
  if(groups.some(g=>g.Name==='LipSync' && g.Ids.includes(id)))return ['open','unit'];
  return [null,''];
}
function parameter([key,mode],p,low,rest,high) {
  if(key===null) return rest;
  if(mode==='hover'||mode==='starTail') {
    const t=p.companionTime;
    if(!Number.isFinite(t)) return rest;
    const phase=(t%8)*Math.PI/4;
    const m=mode==='hover'?.5-.5*Math.cos(2*phase):.56*Math.sin(3*phase)+.25*Math.sin(5*phase);
    return rest+m*(m<0?rest-low:high-rest);
  }
  let v=p[key]??config.rest[key];
  const limit=x=>Math.max(low,Math.min(high,x));
  switch(mode) {
    case 'direct':return limit(v);
    case 'both':v=(v+(p.eyeR??1))/2; // fall through
    case 'eye':return limit(low+v*((rest>low?rest:high)-low));
    case 'unit':return limit(low+v*(high-low));
    case 'angle':v/=30;break;
    case 'body':v/=60;break;
    case 'smile':v=Math.max(0,v);break;
    case 'mouth':v=(v+.38)/(v<-.38?.62:1.38);break;
  }
  return limit(rest+v*(v<0?rest-low:high-rest));
}

// Keep the actual WebAssembly instance isolated per model, including for
// the second window. Reject incomplete input before replacing the old canvas.
async function makeRenderer(canvas,pack=null) {
  const {instance:{exports:w}}=await WebAssembly.instantiate(bytes(assets.wasm));
  w._initialize();
  const memory=w.memory.buffer,raw=new Uint8Array(memory);
  const model=pack?new Uint8Array(pack.moc):bytes(assets.moc);
  const atlas=pack?pack.atlas:assets.atlas;
  if(model.length<1984 || model.length>64*1024*1024 || model[0]!==77 || model[1]!==79 ||
      model[2]!==67 || model[3]!==51)throw Error('模型需要有效的 .moc3 文件。');
  raw.set(model,w.input());
  const count=w.load(model.length,atlas.length);
  if(count<0) throw Error('暂不支持含离屏合成的模型。请使用兼容导出版本。');
  if(!count) throw Error('模型不完整或版本不受支持。请检查 .moc3 和贴图。');
  const n=w.parameterCount();
  const ids=Array.from({length:n},(_,i)=>{
    const addr=w.name(i),end=raw.indexOf(0,addr);
    if(!addr || end<addr || end-addr>256) throw Error('参数名称无效。');
    return new TextDecoder().decode(raw.subarray(addr,end));
  });
  const keys=ids.map(id=>id.toLowerCase().replace(/[-_ ]/g,''));
  const companion=!!pack && keys.includes('parambreath') && keys.includes('paramorbittail');
  const tracksBodyLift=companion && keys.includes('parambodylift');
  const bindings=ids.map((id,i)=>{
    if(companion && keys[i]==='parambodylift') return ['bodyLift','signed'];
    if(companion && keys[i]==='paramhairbounce') return ['hairBounce','signed'];
    if(companion && keys[i]==='parambreath') return ['companionTime','hover'];
    if(companion && keys[i]==='paramorbittail') return ['companionTime','starTail'];
    return pack ? bindingFor(id,pack.groups) : [config.names[id]??null,'direct'];
  });
  const floats=(offset,len)=>new Float32Array(memory,offset,len);
  const values=floats(w.values(),n),lo=floats(w.low(),n),hi=floats(w.high(),n),rest=floats(w.defaults(),n);
  const vertices=floats(w.points(),w.vertexCount()*2);
  const alpha=floats(w.update(),count);
  const order=new Int32Array(memory,w.order(),count);
  const multiply=floats(w.multiply(),count*4),screen=floats(w.screenColors(),count*4);
  const layers=Array.from({length:count},(_,i)=>{
    const [base,offset,size,page,flags,k]=new Int32Array(memory,w.mesh()+24*i,6);
    const clips=Array.from(new Int32Array(memory,w.masks(i),k));
    return {i,base,offset:4*offset,size,page,flags,clips,group:clips.join(',')};
  });
  let x0=Infinity,y0=Infinity,x1=-Infinity,y1=-Infinity;
  for(const l of layers) {
    if(alpha[l.i]<=.002 || !l.size) continue;
    const end=layers[l.i+1]?.base??w.vertexCount();
    for(let j=l.base*2;j<2*end;j+=2) {
      x0=Math.min(x0,vertices[j]);x1=Math.max(x1,vertices[j]);
      y0=Math.min(y0,vertices[j+1]);y1=Math.max(y1,vertices[j+1]);
    }
  }
  if(!(x1>x0 && y1>y0 && Number.isFinite(x1-x0+y1-y0))) throw Error('找不到模型的可见网格。');
  const ordered=layers.slice().sort((a,b)=>order[a.i]-order[b.i]);
  const gl = canvas.getContext('webgl2',{stencil:true,alpha:true,premultipliedAlpha:true,antialias:false});
  if (!gl || !gl.getContextAttributes().stencil) throw Error('无法启动 WebGL 2。请启用图形加速或更新显卡驱动。');
  const program = gl.createProgram();
  function shader(type,source) {
    const s = gl.createShader(type);
    gl.shaderSource(s,source); gl.compileShader(s);
    if (!gl.getShaderParameter(s,gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(s));
    gl.attachShader(program,s);
  }
  shader(gl.VERTEX_SHADER,`#version 300 es
    in vec2 pos,uv;
    out vec2 tex;
    uniform vec4 view;
    void main(){
      gl_Position=vec4(pos*view.xy+view.zw,0,1);
      tex=vec2(uv.x,1.0-uv.y);
    }`);
  shader(gl.FRAGMENT_SHADER,`#version 300 es
    precision highp float;
    in vec2 tex;
    uniform sampler2D page;
    uniform float opacity;
    uniform vec3 mult,screen;
    out vec4 color;
    void main(){
      color=texture(page,tex)*opacity;
      color.rgb*=mult;
      color.rgb+=(color.a-color.rgb)*screen;
      if(color.a<0.00195) discard;
    }`);
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program,gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(program));
  gl.useProgram(program);
  const mult=gl.getUniformLocation(program,'mult'),add=gl.getUniformLocation(program,'screen');
  const view = gl.getUniformLocation(program,'view'), opacity = gl.getUniformLocation(program,'opacity');
  function attribute(key, data, usage) {
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, data,usage);
    const id = gl.getAttribLocation(program,key);
    gl.enableVertexAttribArray(id);
    gl.vertexAttribPointer(id,2,gl.FLOAT,false,0,0);
  }
  attribute('uv',new Float32Array(memory,w.coords(),vertices.length),gl.STATIC_DRAW);
  attribute('pos',vertices.byteLength,gl.DYNAMIC_DRAW);
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,gl.createBuffer());
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,new Uint32Array(memory,w.elements(),w.indexCount()),gl.STATIC_DRAW);
  const textures = await Promise.all(atlas.map(async asset=>{
    const image = new Image();
    const source=pack?URL.createObjectURL(asset):'data:image/png;base64,'+asset;
    image.src=source;
    try {await image.decode();} finally {if(pack)URL.revokeObjectURL(source);}
    if(!image.width||!image.height||Math.max(image.width,image.height)>gl.getParameter(gl.MAX_TEXTURE_SIZE))
      throw Error('贴图超过显卡可用尺寸。');
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D,tex);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL,true);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
    for (const p of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D,p,gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR);
    gl.generateMipmap(gl.TEXTURE_2D);
    if(gl.getError()!==gl.NO_ERROR) throw Error('图形内存不足，无法读取贴图。');
    return tex;
  }));
  gl.enable(gl.BLEND); gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
  function draw(pose,zoom=1,clean=false) {
    const dpr=Math.min(2,devicePixelRatio);
    const width=clean?1280:Math.max(1,Math.round(canvas.clientWidth*dpr));
    const height=clean?720:Math.max(1,Math.round(canvas.clientHeight*dpr));
    if(canvas.width!==width || canvas.height!==height) {
      canvas.width=width; canvas.height=height;
      gl.viewport(0,0,width,height);
    }
    const h=Math.min(height,width*1.22);
    const scale=h*(1240/1748)*zoom, cy=h*((clean?.397:.45)+.174*(zoom-1))+(height-h)*.5;
    if(pack) {
      // Same fixed headroom as Metal. Do not recenter on each frame.
      const headroom=tracksBodyLift?Math.min(.10,.05*zoom):.025;
      const top=clean?headroom:.10;
      const unit=Math.min((1-top-.025)*height/(y1-y0),.96*width/(x1-x0))*zoom;
      gl.uniform4f(view,2*unit/width,2*unit/height,-(x1+x0)*unit/width,1-2*(top+y1*unit/height));
    } else gl.uniform4f(view,2*scale/width,2*scale/height,0,1-2*cy/height);
    bindings.forEach((rule,i)=>values[i]=parameter(rule,pose,lo[i],rest[i],hi[i]));
    w.update();
    if(pack) ordered.sort((a,b)=>order[a.i]-order[b.i]);
    gl.bufferSubData(gl.ARRAY_BUFFER,0,vertices);
    gl.stencilMask(255);
    gl.clear(gl.COLOR_BUFFER_BIT|gl.STENCIL_BUFFER_BIT);
    let bound=-1,group='';
    function mesh(l,a,mask) {
      if(bound!==l.page) gl.bindTexture(gl.TEXTURE_2D,textures[bound=l.page]);
      gl.uniform1f(opacity,a);
      if(pack && !mask) {
        gl.uniform3fv(mult,multiply,4*l.i,3);gl.uniform3fv(add,screen,4*l.i,3);
      } else {
        gl.uniform3f(mult,1,1,1);gl.uniform3f(add,0,0,0);
      }
      gl.drawElements(gl.TRIANGLES,l.size,gl.UNSIGNED_INT,l.offset);
    }
    for(const l of ordered) {
      const a=alpha[l.i]*((!pack && l.clips.length)?alpha[l.clips[0]]:1);
      if(a<.00195 || !l.size)continue;
      if(l.clips.length) {
        gl.enable(gl.STENCIL_TEST);
        if(group!==l.group) {
          group=l.group;
          gl.stencilMask(255);gl.clear(gl.STENCIL_BUFFER_BIT);
          gl.colorMask(false,false,false,false);
          gl.stencilFunc(gl.ALWAYS,1,255);gl.stencilOp(gl.KEEP,gl.KEEP,gl.REPLACE);
          for(const i of l.clips)mesh(layers[i],1,true);
          gl.colorMask(true,true,true,true);
        }
        gl.stencilMask(0);gl.stencilFunc(gl.EQUAL,l.flags&8?0:1,255);
      } else gl.disable(gl.STENCIL_TEST);
      if(l.flags&1)gl.blendFuncSeparate(gl.ONE,gl.ONE,gl.ZERO,gl.ONE);
      else if(l.flags&2)gl.blendFuncSeparate(gl.DST_COLOR,gl.ONE_MINUS_SRC_ALPHA,gl.ZERO,gl.ONE);
      else gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
      mesh(l,a,false);
    }
  }
  if(companion) {
    const i=bindings.findIndex(([key])=>key==='open');
    draw.restOpening=i<0?0:Math.max(0,Math.min(1,(rest[i]-lo[i])/Math.max(.0001,hi[i]-lo[i])));
    draw.companionStart=performance.now()/1000;
  }
  draw.mapped=bindings.filter(([key])=>key!==null).length;
  draw.meshes=count;
  draw.dispose=()=>gl.getExtension('WEBGL_lose_context')?.loseContext();
  return draw;
}
