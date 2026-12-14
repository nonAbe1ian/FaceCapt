// A classic worker allows WebView2 and the standalone local file to use
// the same bundled models. Frames never leave this process group.
let face, hands, files, handAt=-Infinity;
const blobURL=(data,type)=>URL.createObjectURL(new Blob([data],{type}));
async function setHands(on) {
  if(!on) {
    hands?.close();
    hands=null;
  } else if(!hands) {
    try {
      hands=await Vision.HandLandmarker.createFromOptions(files,{
        baseOptions:{modelAssetBuffer:bytes(ml.hand),delegate:'CPU'},
        runningMode:'VIDEO',numHands:2,minHandDetectionConfidence:.52,
        minHandPresenceConfidence:.5,minTrackingConfidence:.5
      });
    } catch(error) {
      postMessage({type:'handError', reason:String(error)});
    }
  }
}
async function handle(data) {
  if(data.type==='init') {
    files={wasmLoaderPath:blobURL(bytes(ml.loader),'text/javascript'),
           wasmBinaryPath:blobURL(bytes(ml.binary),'application/wasm')};
    face=await Vision.FaceLandmarker.createFromOptions(files,{
      baseOptions:{modelAssetBuffer:bytes(ml.face),delegate:'CPU'},
      runningMode:'VIDEO',numFaces:1,outputFaceBlendshapes:data.fps!==15,
      minFaceDetectionConfidence:.5,minFacePresenceConfidence:.5,minTrackingConfidence:.5
    });
    await setHands(data.hands);
    postMessage({type:'ready'});
  } else if(data.type==='hands') {
    await setHands(data.on);
  } else {
    const {frame,now}=data;
    try {
      const r=face.detectForVideo(frame,now);
      const p=r.faceLandmarks[0];
      const scores=r.faceBlendshapes?.[0]?.categories.map(c=>c.score);
      let palms;
      if(hands && now-handAt>=82) {
        handAt=now;
        palms=hands.detectForVideo(frame,now).landmarks;
      }
      postMessage({type:'result',now,p,scores,palms,width:frame.width,height:frame.height});
    } finally { frame.close(); }
  }
}
let queue=Promise.resolve();
onmessage=({data})=>{
  queue=queue.then(()=>handle(data)).catch(e=>postMessage({type:'error',reason:String(e)}));
};
