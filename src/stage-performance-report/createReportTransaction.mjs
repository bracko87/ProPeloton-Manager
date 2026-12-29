import {createReportCache} from './createReportCache.mjs';
// Accepts a trusted node-postgres compatible pool; never a browser client.
export function createReportTransaction(pool){
 return async function withTransaction(work){
 const client=await pool.connect();
 let discard=false;
 try{
 await client.query('BEGIN ISOLATION LEVEL READ COMMITTED');
 await client.query("SET LOCAL statement_timeout = '10s'");
 await client.query("SET LOCAL lock_timeout = '1s'");
 await client.query("SET LOCAL idle_in_transaction_session_timeout = '15s'");
 const query=(sql,params=[])=>client.query(sql,params);
 const result=await work({query,cache:createReportCache(query)});
 await client.query('COMMIT');
 return result;
 }catch(error){
 try{await client.query('ROLLBACK');}catch{discard=true;}
 throw error;
 }finally{client.release(discard);}
 };
}
