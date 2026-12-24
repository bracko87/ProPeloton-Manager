import {createHash} from "node:crypto";
import {readdirSync,readFileSync,statSync} from "node:fs";
import {join,resolve,relative} from "node:path";
const root=resolve(process.argv[2]||"corrected-version-i-production-candidate");
const workers=["universal-race-stage-safe-resume","universal-race-stage-pass1-resume","universal-race-stage-pass2-resume","universal-race-stage-runner"];
const files=[];
function walk(dir){for(const name of readdirSync(dir).sort()){const p=join(dir,name);const s=statSync(p);if(s.isDirectory())walk(p);else if(s.isFile()){const b=readFileSync(p);files.push({path:relative(root,p).replaceAll("\\","/"),bytes:b.length,sha256:createHash("sha256").update(b).digest("hex")});}}}
for(const w of workers)walk(join(root,w));
console.log(JSON.stringify({root,workers,files},null,2));
