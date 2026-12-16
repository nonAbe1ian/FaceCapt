// Replay the track exported by Tests/VerticalFollow.swift in the Windows solver.
const fs=require('node:fs'),assert=require('node:assert/strict'),vm=require('node:vm');
const config=JSON.parse(fs.readFileSync(process.argv[2]||'Build/Windows/config.json','utf8'));
const fixture=JSON.parse(fs.readFileSync(process.argv[3]||'Build/MegumiIris/VerticalFixture.json','utf8'));
const solver=vm.runInNewContext(fs.readFileSync(__dirname+'/ui/solver.js','utf8')+'\nnew Solver()',{config});
const param=vm.runInNewContext(fs.readFileSync(__dirname+'/ui/renderer.js','utf8')+'\nparameter',{config});
assert.deepEqual(config.keys.slice(-2),['bodyLift','hairBounce']);
assert(config.frames.every(f=>f.length===config.keys.length&&f.every(Number.isFinite)));
assert(config.companionIdle.every(f=>f.length===config.keys.length&&f.every(Number.isFinite)));
for(const key of config.keys.slice(-2)){
  const demo=config.frames.map(x=>x[config.keys.indexOf(key)]);
  const idle=config.companionIdle.map(x=>x[config.keys.indexOf(key)]);
  assert(Math.max(...demo)>.025&&Math.min(...demo)<-.025,key);
  assert(Math.max(...idle)>.025&&Math.min(...idle)<-.025,key);
}
let maxError=0,n=0;
for(const point of fixture.frames){
  if(point.recenter){solver.calibrate();continue}
  const p=point.lost?[]:fixture.points.map(([x,y,z])=>({x:(640+x)/1280,y:(360+y+point.dy)/720,z:z/1280}));
  const pose=solver.advance({p,now:point.t*1000,width:1280,height:720,scores:fixture.scores},n%2===0,1);
  for(const [key,gold] of [['bodyLift',point.lift],['hairBounce',point.bounce]]){
    const out=param([key,'signed'],pose,-1,0,1);
    assert(Number.isFinite(out),key);
    maxError=Math.max(maxError,Math.abs(out-gold));
  }
  n++;
}
console.log(n,'steps, Swift vs Windows lift & bounce max delta',maxError);
assert(maxError<1e-6);
