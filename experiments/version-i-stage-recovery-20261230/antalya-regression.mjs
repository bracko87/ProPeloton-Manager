/** Review-only: node --experimental-strip-types antalya-regression.mjs <private deployed worker index.ts> <private checkpoint.json>. No production writes. */
import fs from 'node:fs';
import path from 'node:path';
import {pathToFileURL} from 'node:url';
import assert from 'node:assert/strict';
import {createHash,randomUUID} from 'node:crypto';
const [worker,fixture]=process.argv.slice(2);
if(!worker||!fixture)throw Error('Provide verified private worker and checkpoint paths');
const src=fs.readFileSync(worker,'utf8'),raw=fs.readFileSync(fixture,'utf8');
const digest=(v,alg='sha256')=>createHash(alg).update(v).digest('hex');
assert.equal(digest(src),'67d8753ba8aab501269351d3251dda891470a211f30df5632257effd23989357');
assert.equal(digest(raw,'md5'),'ea6956cf6ce40bfc62ff4d771180bcec');
const a=src.indexOf('    const substage=checkpoint.step8Substage'),b=src.indexOf('  } else if(step===9)',a);
const fa=src.indexOf('function finite('),fb=src.indexOf('\n}',fa)+2;
assert.ok(a>0&&b>a&&fa>0&&fb>fa);
const tmp=path.resolve(path.dirname(worker),'antalya-test-'+randomUUID()+'.ts');
try {
 fs.writeFileSync(tmp,"import * as selectedCore from './line.ts';\n"+src.slice(fa,fb)+"\nexport function advanceStep8(checkpoint:any){let next:any;const stageId=checkpoint.sourceInput.stage.stageId;const calculationInput=checkpoint.calculationInput;const input=checkpoint.sourceInput,phase9Modifiers=checkpoint.phase9Modifiers;\n"+src.slice(a,b)+"\nreturn next;\n}\n");
 const {advanceStep8}=await import(pathToFileURL(tmp));
 const hash=v=>digest(JSON.stringify(v));
 let original=JSON.parse(raw),paged=JSON.parse(raw);
 assert.equal(paged.step8FrameCursor,208);
 const total=paged.replayTimeline.checkpoints.length;
 const frames=paged.replayTimeline.checkpoints;
 paged.replayTimeline.checkpoints=[];
 let batches=0,maxPage=0;
 while(paged.step8Substage!=='finalize'){
  const start=Number(paged.step8FrameCursor??0),end=Math.min(start+16,total),prev=paged.step8Substage==='teams'&&start>0?start-1:start;
  const page=JSON.parse(JSON.stringify(frames.slice(prev,end)));
  maxPage=Math.max(maxPage,Buffer.byteLength(JSON.stringify(page)));
  const sparse=new Array(total);for(let n=prev;n<end;n++)sparse[n]=page[n-prev];
  const candidate=advanceStep8({...paged,replayTimeline:{...paged.replayTimeline,checkpoints:sparse}});
  for(let n=start;n<end;n++)frames[n]=candidate.replayTimeline.checkpoints[n];
  paged={...candidate,replayTimeline:{...candidate.replayTimeline,checkpoints:[]}};
  original=advanceStep8(original);batches++;
  assert.equal(paged.step8Substage,original.step8Substage);assert.equal(paged.step8FrameCursor,original.step8FrameCursor);
  assert.equal(hash(frames),hash(original.replayTimeline.checkpoints));
 }
 paged.replayTimeline.checkpoints=frames;
 assert.equal(hash(advanceStep8(paged)),hash(advanceStep8(original)));
 console.log(JSON.stringify({status:'PASS',batches,frames:total,maxPageBytes:maxPage,finalizeStillRequiresSeparateBoundedDesign:true}));
}finally{fs.unlinkSync(tmp)}
