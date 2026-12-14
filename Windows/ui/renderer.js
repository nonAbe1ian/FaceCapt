'use strict';
function bytes(base64) {
  return Uint8Array.fromBase64 ? Uint8Array.fromBase64(base64) :
    Uint8Array.from(atob(base64), ch => ch.charCodeAt(0));
}

// Names and order come from the moc, never from the UI table's ordering.
async function makeRenderer(canvas) {
  const {instance: {exports: w}} = await WebAssembly.instantiate(bytes(assets.wasm));
  w._initialize();
  const memory = w.memory.buffer, raw = new Uint8Array(memory);
  const model = bytes(assets.moc);
  raw.set(model, w.input());
  const count = w.load(model.length);
  if (count !== 90) throw Error('角色模型损坏，请重新解压。');
  const bindings = config.keys.map((_,i) => {
    const addr = w.name(i);
    const id = new TextDecoder().decode(raw.subarray(addr,raw.indexOf(0,addr)));
    return config.names[id];
  });
  if (bindings.includes(undefined) || new Set(bindings).size !== 53) throw Error('角色参数不匹配。');
  const values = new Float32Array(memory,w.values(),bindings.length);
  const vertices = new Float32Array(memory,w.points(),w.vertexCount()*2);
  const alpha = new Float32Array(memory,w.update(),count);
  const layers = Array.from({length:count}, (_,i) => {
    const [,offset,size,page,order,mask] = new Int32Array(memory,w.mesh()+24*i,6);
    return {i,offset:2*offset,size,page,order,mask};
  }).sort((a,b) => a.order-b.order);
  const masks = new Set(layers.map(l=>l.mask));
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
    out vec4 color;
    void main(){
      color=texture(page,tex)*opacity;
      if(color.a<0.00195) discard;
    }`);
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program,gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(program));
  gl.useProgram(program);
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
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,new Uint16Array(memory,w.elements(),w.indexCount()),gl.STATIC_DRAW);
  const textures = await Promise.all([0,1].map(async n=>{
    const image = new Image();
    image.src = 'data:image/png;base64,'+assets.atlas[n];
    await image.decode();
    if (image.width!==2048 || image.height!==2048) throw Error('角色贴图尺寸不符。');
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D,tex);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL,true);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
    for (const p of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D,p,gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR);
    gl.generateMipmap(gl.TEXTURE_2D);
    return tex;
  }));
  gl.enable(gl.BLEND); gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
  return function draw(pose,zoom=1,clean=false) {
    const dpr=Math.min(2,devicePixelRatio);
    const width=clean?1280:Math.max(1,Math.round(canvas.clientWidth*dpr));
    const height=clean?720:Math.max(1,Math.round(canvas.clientHeight*dpr));
    if(canvas.width!==width || canvas.height!==height) {
      canvas.width=width; canvas.height=height;
      gl.viewport(0,0,width,height);
    }
    const h=Math.min(height,width*1.22);
    const scale=h*(1240/1748)*zoom, cy=h*((clean?.397:.45)+.174*(zoom-1))+(height-h)*.5;
    gl.uniform4f(view,2*scale/width,2*scale/height,0,1-2*cy/height);
    bindings.forEach((key,i)=>values[i]=pose[key]??config.rest[key]);
    w.update();
    gl.bufferSubData(gl.ARRAY_BUFFER,0,vertices);
    gl.stencilMask(255);
    gl.clear(gl.COLOR_BUFFER_BIT|gl.STENCIL_BUFFER_BIT);
    let bound=-1;
    for(const l of layers) {
      const a=alpha[l.i]*(l.mask<0?1:alpha[l.mask]);
      if(a<.00195) continue;
      if(bound!==l.page) gl.bindTexture(gl.TEXTURE_2D,textures[bound=l.page]);
      if (masks.has(l.i)) {
        gl.enable(gl.STENCIL_TEST); gl.stencilMask(255);
        gl.stencilFunc(gl.ALWAYS,l.i+1,255);
        gl.stencilOp(gl.KEEP,gl.KEEP,gl.REPLACE);
      } else if(l.mask>=0) {
        gl.enable(gl.STENCIL_TEST); gl.stencilMask(0);
        gl.stencilFunc(gl.EQUAL,l.mask+1,255);
      } else gl.disable(gl.STENCIL_TEST);
      gl.uniform1f(opacity,a);
      gl.drawElements(gl.TRIANGLES,l.size,gl.UNSIGNED_SHORT,l.offset);
    }
  };
}
