import test from 'node:test';
import assert from 'node:assert/strict';
import {reportRetryDelay,scheduleVisibleReportRetry,WAITING_REPORT_STATES} from './visibleQueueRetry.mjs';

function harness(initial='visible'){
 const visibility=new EventTarget();
 visibility.visibilityState=initial;
 let next=0;
 const timers=new Map();
 const setTimer=(callback,delay)=>{const id=++next;timers.set(id,{callback,delay});return id;};
 const clearTimer=id=>timers.delete(id);
 const change=value=>{visibility.visibilityState=value;visibility.dispatchEvent(new Event('visibilitychange'));};
 const fire=()=>{const [id,t]=timers.entries().next().value;timers.delete(id);t.callback();};
 return {visibility,timers,setTimer,clearTimer,change,fire};
}
test('bounded, jittered, slow retries and five-minute evidence backoff',()=>{
 assert.deepEqual([0,1,2,3,100].map(n=>reportRetryDelay('deferred',n,()=>0)),[30000,60000,120000,120000,120000]);
 assert.equal(reportRetryDelay('retry',0,()=>1),305000);
 assert.equal(reportRetryDelay('pending',0,()=>0.5),32500);
 assert.ok(!WAITING_REPORT_STATES.includes('worker_error'));
 assert.ok(!WAITING_REPORT_STATES.includes('ready'));
 assert.ok(!WAITING_REPORT_STATES.includes('confirmation_required'));
});
test('one visible timer, no attempts while hidden and timer restarted on return',()=>{
 const h=harness();let attempts=0;
 const stop=scheduleVisibleReportRetry({...h,delay:30000,retry:()=>attempts++});
 assert.equal(h.timers.size,1);
 h.change('hidden');assert.equal(h.timers.size,0);
 h.change('visible');assert.equal(h.timers.size,1);
 h.change('visible');assert.equal(h.timers.size,1);
 h.fire();assert.equal(attempts,1);assert.equal(h.timers.size,0);
 h.change('hidden');h.change('visible');assert.equal(h.timers.size,0);
 stop();
});
test('navigation/unmount cancels the queued check and hidden start does no work',()=>{
 const h=harness('hidden');let attempts=0;
 const stop=scheduleVisibleReportRetry({...h,delay:30000,retry:()=>attempts++});
 assert.equal(h.timers.size,0);
 h.change('visible');assert.equal(h.timers.size,1);
 stop();assert.equal(h.timers.size,0);
 h.change('hidden');h.change('visible');assert.equal(h.timers.size,0);
 assert.equal(attempts,0);
});
