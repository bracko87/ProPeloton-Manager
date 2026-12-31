export function jobRetryPolicy({attempts,outcome,nowMs}){
 if(!Number.isInteger(attempts)||attempts<0||attempts>=3||!Number.isFinite(nowMs))throw new Error('invalid_job_state');
 if(outcome==='generated'||outcome==='cached')return {status:'completed',attempts,nextAttemptAt:new Date(nowMs).toISOString()};
 if(outcome==='busy'||outcome==='deferred')return {status:'pending',attempts,nextAttemptAt:new Date(nowMs+300000).toISOString()};
 if(outcome==='error')return {status:attempts+1===3?'failed':'pending',attempts:attempts+1,nextAttemptAt:new Date(nowMs+300000).toISOString()};
 throw new Error('invalid_job_outcome');
}
