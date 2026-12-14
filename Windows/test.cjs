// Run against a clean unpack of the shipping files. Playwright's media
// simulator supplies the existing public fixture, never a hardware camera.
const {chromium}=require('playwright');
const assert=require('node:assert/strict');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const fs=require('node:fs');
const work=path.resolve('Build/Windows');
const runtime=path.resolve(process.argv[2]||work+'/preview');
const args=['--use-fake-device-for-media-stream','--use-file-for-fake-video-capture='+work+'/camera.y4m',
  '--enable-unsafe-swiftshader','--use-angle=swiftshader','--disable-background-networking'];
const start=pathToFileURL(runtime+'/index.html').href;
(async()=>{
  const browser=await chromium.launch({executablePath:process.env.EDGE_BIN||'/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',headless:true,args});
  try {
    const ctx=await browser.newContext({viewport:{width:1110,height:778},deviceScaleFactor:1});
    const network=[],errors=[];
    ctx.on('request',req=>{if(/^https?:/.test(req.url()))network.push(req.url())});
    ctx.on('page',p=>{
      p.on('pageerror',e=>{console.log('ERROR',e.message);errors.push(e.message);});
      p.on('console',m=>{if(m.type()==='error'&&!m.text().includes('INFO:'))console.log(m.text().slice(0,250))});
    });
    const page=await ctx.newPage();
    page.setDefaultTimeout(35000);
    page.on('console',m=>{ if(m.text().startsWith('TEST'))console.log(m.text()); });
    const shot=name=>page.screenshot({path:work+'/'+name+'.png'});
    const wait=ms=>page.waitForTimeout(ms);
    const click=sel=>page.locator(sel).click();
    const state=()=>page.evaluate(()=>[document.querySelector('#status').textContent,document.querySelector('#notice').textContent,document.querySelector('#progress').innerText,document.querySelector('#actual').textContent]);
    await page.goto(start);
    await page.evaluate(()=>setInterval(()=>console.log('TEST',mode,fps,rate,$('status').textContent,$('notice').textContent,solver?.samples.length,faceFrame?.p?.length),3500));
    await wait(1200); console.log('start',await state());await shot('idle');
    await page.waitForSelector('#capture:enabled');
    await click('#demo');
    await click('#play');
    await page.evaluate(()=>seek(57));await wait(350);
    await shot('action');
    await click('[data-panel=mood]');await click('#tiles button:nth-child(7)');await wait(330);
    await shot('mood');
    await click('[data-panel=physics]');await click('#motion');await click('#resetMotion');
    await click('[data-panel=gesture]');await click('#signs button:nth-child(4)');
    await wait(850);await shot('heart');
    await click('#resetHands');await click('[data-panel=meeting]');
    const pending=ctx.waitForEvent('page',{timeout:5000});
    await click('#output');
    const out=await pending;
    await page.waitForFunction(()=>outputState==='ready');
    await wait(500);
    assert.equal(await out.locator('video,button').count(),0);
    assert.equal(await out.evaluate(()=>document.querySelector('canvas').width),1280);
    await out.screenshot({path:work+'/conference.png'});
    await click('#output');await click('#endDemo');
    console.log('demo, mood, hands, physics and clean output pass');
    await page.setViewportSize({width:825,height:580});await wait(300);await shot('compact');
    await page.setViewportSize({width:1110,height:778});

    await page.evaluate(()=>{
      window.realCapture=navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
      navigator.mediaDevices.getUserMedia=()=>Promise.reject(new DOMException('No','NotAllowedError'));
    });
    await click('#capture');await page.waitForSelector('#notice:not([hidden])');
    assert.match((await state())[1],/授权/);
    await page.evaluate(()=>{navigator.mediaDevices.getUserMedia=window.realCapture;});
    await ctx.grantPermissions(['camera']);
    await click('#capture');await wait(2000);
    console.log('camera', await state());
    await page.waitForFunction(()=>document.getElementById('status').innerText==='追踪中');
    await shot('tracking'); await click('#calibrate');
    await page.waitForFunction(()=>solver?.zero);
    const result=await page.evaluate(()=>{
      window.track=stream.getVideoTracks()[0];
      return [faceFrame.p.length,faceFrame.scores?.length,livePose.open,livePose.yaw];
    });
    console.log('full tracking',result);assert.deepEqual(result.slice(0,2),[478,52]);
    await click('#fps button:first-child');await page.waitForFunction(()=>solver?.zero);
    assert.ok(await page.evaluate(()=>track.readyState==='ended'&&!faceFrame.scores?.length));
    await click('#fps button:last-child');await page.waitForFunction(()=>solver?.zero);
    await page.evaluate(()=>window.track=stream.getVideoTracks()[0].readyState==='live'?stream.getVideoTracks()[0]:null);
    await click('#stop');
    assert.ok(await page.evaluate(()=>track.readyState==='ended'&&!worker&&!stream));
    console.log('all FPS modes, recalibration and release pass');
    assert.deepEqual(errors,[]);assert.deepEqual(network,[]);
    console.log('no remote requests');
  } finally {await browser.close()}
})().catch(e=>{console.error(e);process.exit(1)});
