// Inputs must come from the authoritative game clock and official stage completion,
// not browser time, report creation time or real-world publication timestamps.
export const REPORT_RETENTION_GAME_DAYS=10;
const DAY=86400000;
function gameMillis(value){
 if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?Z$/.test(value))throw Error('invalid_game_timestamp');
 const ms=Date.parse(value);
 if(!Number.isFinite(ms))throw Error('invalid_game_timestamp');
 return ms;
}
export function reportExpiresAt(completedGameAt){
 return new Date(gameMillis(completedGameAt)+REPORT_RETENTION_GAME_DAYS*DAY).toISOString();
}
export function reportIsAvailable({completedGameAt,nowGameAt}){
 try{
 const completed=gameMillis(completedGameAt),now=gameMillis(nowGameAt);
 return now>=completed&&now<completed+REPORT_RETENTION_GAME_DAYS*DAY;
 }catch{return false;}
}
