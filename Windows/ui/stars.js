'use strict';
for(let i=0;i<55;i++) {
  const star=document.createElement('span');
  star.className='star';
  star.textContent=i%4?'•':'✦';
  star.style.cssText='left:'+((i*491+115)%1009)/10.09+'%;top:'+((i*703+314)%1033)/10.33+
    '%;font-size:'+(i%4?6+i%6:12+i%15)+'px';
  document.querySelector('.sky').append(star);
}
