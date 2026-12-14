const fs=require('node:fs'), vm=require('node:vm');
const config=require('../Build/Windows/config.json');
const Solver=vm.runInNewContext(fs.readFileSync(__dirname+'/ui/solver.js','utf8')+'\nSolver',{config});
const cases=JSON.parse(fs.readFileSync(0,'utf8'));
for(const group of cases) {
  let peak=0;
  const solver=new Solver();
  for(const {now,mirror,sparse,scores,goal} of group.samples) {
    let p;
    if(sparse) {
      p=Array(478).fill({x:0,y:0,z:0});
      for(const [i,x,y,z] of sparse) p[i]={x:x/640,y:y/480,z:z/640};
    }
    const actual=solver.advance({now,p,width:640,height:480,scores},mirror,1);
    for(const [i,expected] of goal.entries()) {
      const key=config.keys[i], err=Math.abs(actual[key]-expected);
      if(!(err<.00001)) throw Error([group.rate,group.full,now,key,actual[key],expected]);
      peak=Math.max(peak,err);
    }
  }
  console.log(group.rate,group.full?'full':'mesh',group.samples.length,'frames, max parameter error',peak);
}
