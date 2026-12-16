// Local UI regression test. Pass an unpacked Runtime folder and optionally a
// separate compatible model folder. No network or camera device required.
const {chromium}=require('playwright');
const path=require('node:path'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
(async()=>{
  const browser=await chromium.launch({executablePath:process.env.EDGE_BIN||'/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',headless:true,
    args:['--enable-unsafe-swiftshader','--use-angle=swiftshader','--disable-background-networking']});
  try {
    const ctx=await browser.newContext({viewport:{width:1110,height:778}});
    const errors=[];
    ctx.on('request',req=>{if(/^https?:/.test(req.url()))errors.push(req.url());});
    ctx.on('page',p=>{
      p.on('pageerror',e=>{errors.push(e.message);console.log(e.message)});
      p.on('console',m=>{if(m.type()==='error') console.log(m.text().slice(0,180))});
    });
    const p=await ctx.newPage();
    p.setDefaultTimeout(40000);
    await p.goto(pathToFileURL(path.resolve(process.argv[2]||'Build/Windows/preview','index.html')).href);
    const check=async()=>p.evaluate(()=>[document.title,draw?.meshes,draw?.mapped,document.getElementById('modelNote').textContent]);
    const menu=()=>p.locator('[data-panel=models]').click();
    const wait=async()=>{
      try {await p.waitForFunction(()=>!document.getElementById('browseModel').disabled);}
      catch(e){console.error(await check(),await p.locator('#progress').textContent());throw e;}
    };
    await wait();
    assert.deepEqual((await check()).slice(1,3),[90,53]);
    await menu();
    await p.screenshot({path:'Build/Windows/import-ui.png'});
    for(const dir of ['Model/Denia',...process.argv.slice(3)]) {
      await p.locator('#modelFolder').setInputFiles(path.resolve(dir));
      await p.waitForFunction(()=>!document.getElementById('modelFolder').files.length);
      console.log('import',await check());
      assert.ok(await p.evaluate(()=>modelId && draw.mapped>0));
      const id=await p.evaluate(()=>modelId);
      await p.reload();console.log("model restart");
      await wait();
      assert.equal(await p.evaluate(()=>modelId),id);
      const n=await p.evaluate(()=>draw.meshes);
      const measured=await p.evaluate(()=>{
        const gl=document.getElementById('portrait').getContext('webgl2');
        function pixels(pose){
          draw(pose,1);
          const data=new Uint8Array(gl.drawingBufferWidth*gl.drawingBufferHeight*4);
          gl.readPixels(0,0,gl.drawingBufferWidth,gl.drawingBufferHeight,gl.RGBA,gl.UNSIGNED_BYTE,data);
          return data;
        }
        const a=pixels(config.rest),b=pixels({...config.rest,eyeL:0,eyeR:0,yaw:25,open:.9});
        if(draw.meshes===105 && draw.restOpening!==undefined) {
          if(draw.mapped!==50) throw Error('Incomplete 1.1 model bindings');
          const up=pixels({...config.rest,bodyLift:1}),down=pixels({...config.rest,bodyLift:-1});
          const sway=pixels({...config.rest,hairBounce:1});
          const travel=up.filter((x,i)=>x!==down[i]).length;
          const lag=sway.filter((x,i)=>x!==a[i]).length;
          if(travel<2000 || lag<500)throw Error('No lift or secondary motion');
        }
        if(draw.restOpening!==undefined) {
          const hover=pixels({...config.rest,companionTime:2});
          if(!hover.some((x,i)=>x!==a[i])) throw Error('Companion did not move');
        }
        return [a.filter(x=>x>50).length,a.filter((x,i)=>x!==b[i]).length,gl.getError()];
      });
      console.log('visible and changed channel counts, GL error',measured);
      assert.ok(measured[0]>100 && measured[1]>50 && !measured[2]);
      const outPromise=ctx.waitForEvent('page');
      await p.locator('[data-panel=meeting]').click();await p.locator('#output').click();
      const out=await outPromise;
      await p.waitForFunction(()=>outputState==='ready');
      assert.equal(await out.evaluate(()=>render.meshes),n);
      if(await p.evaluate(()=>draw.restOpening!==undefined)) {
        await out.waitForFunction(()=>last[0].companionTime>0);
        assert.equal(await out.evaluate(()=>last[0].open),await p.evaluate(()=>draw.restOpening));
        await p.evaluate(()=>{document.getElementById('demo').click();pause(true);seek(75);});
        await out.waitForFunction(()=>last[0].companionTime===75/config.fps);
        await p.evaluate(()=>invalidate());
        await p.waitForFunction(()=>!dirty);
        assert.equal(await out.evaluate(()=>last[0].companionTime===75/config.fps),true);
        if(n===105) {
          const values=await out.evaluate(()=>[last[0].bodyLift,last[0].hairBounce]);
          const expected=await p.evaluate(()=>config.frames[75].slice(-2));
          assert.deepEqual(values,expected);
          console.log('Body and hair follow reached the meeting window',values);
          const margin=await out.evaluate(()=>{
            const gl=document.querySelector('canvas').getContext('webgl2');
            const strip=new Uint8Array(1280*96*4);
            let gap=96;
            for(const z of [1,1.37])for(let k=0;k<16;k++){
              render({...config.rest,bodyLift:1,companionTime:2,roll:k&1?30:-30,yaw:k&2?30:-30,
                pitch:k&4?27:-27,antenna:k&8?1:-1,antennaEnd:k&8?-1:1,plume:1},z,true);
              gl.readPixels(0,720-96,1280,96,gl.RGBA,gl.UNSIGNED_BYTE,strip);
              for(let i=strip.length-1;i>0;i-=4)if(strip[i]>46){
                gap=Math.min(gap,95-Math.floor(i/(1280*4)));break;
              }
            }
            paint();return gap;
          });
          assert(margin>=4 && margin<96,'Cropped upper edge or empty frame');
          console.log('720p minimum top clearance',margin,'px');
        }
        await p.evaluate(()=>stop());
        console.log('Verified companion animation, neutral mouth and paused meeting output');
      }
      await menu();
      await p.locator('#modelPick').selectOption('');
      await out.waitForFunction(()=>requested===''&&render.meshes===90);
      assert.equal(await p.evaluate(()=>modelId),'');
      await p.locator('#modelPick').selectOption(id);
      await out.waitForFunction(id=>requested===id && !document.querySelector('canvas').hidden,id);
      assert.equal(await out.evaluate(()=>render.meshes),n);
      await p.evaluate(()=>closeOutput());
      p.once('dialog',d=>d.accept());
      await p.locator('#removeModel').click();
      await p.waitForFunction(()=>!modelId && document.getElementById('modelPick').length===1);
      console.log('reload, output sync, switch, remove passed');
    }
    assert.ok(await p.evaluate(async()=>{
      const file=new File([JSON.stringify({FileReferences:{Moc:'../outside.moc3',Textures:['x.png']}})],'bad.model3.json');
      try {await models.read(models.manifests([file]),0);return false;}
      catch(e){return e.message.includes('上级目录') && !modelId;}
    }));
    assert.deepEqual(errors,[]);console.log('Rejected invalid reference, no remote requests');
  } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
