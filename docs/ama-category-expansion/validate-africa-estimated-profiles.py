"""Independent private review of generated profiles; reports issues without modifying inputs."""
import json,csv,sys,math,bisect,runpy
from pathlib import Path
root=Path(__file__).resolve().parent
category=runpy.run_path(str(root/'kom-category-review.py'))['category']
targets={(s['race_id'],s['stage']):s for s in json.loads((root/'africa-estimated-profile-inputs-v1.json').read_text())['stages']}
dist={(r['race_id'],int(r['stage'])):float(r['distance_km']) for r in csv.DictReader((root/'worldwide-stage-validation-inventory-v2.csv').open(encoding='utf-8')) if r['region']=='africa'}
def review(s):
    key=s['race_id'],s['stage']; d=dist[key]; p=s['profilePoints']; x=[a['km'] for a in p]; z=[a['elevationM'] for a in p]; issues=[]
    def check(ok,msg):
        if not ok:issues.append(msg)
    check(all(map(math.isfinite,x+z)) and x[0]==0 and abs(x[-1]-d)<1e-7 and all(b>a for a,b in zip(x,x[1:])), 'PROFILE_GEOMETRY')
    if issues:return dict(key=key,issues=issues)
    def elev(k):
        i=min(len(x)-2,max(0,bisect.bisect_right(x,k)-1))
        return z[i]+(z[i+1]-z[i])*(k-x[i])/(x[i+1]-x[i])
    ascent=sum(max(0,b-a) for a,b in zip(z,z[1:]))
    check(abs(ascent-targets[key]['estimated_ascent_m'])<.01,'ASCENT')
    check(abs(s['distanceKm']-d)<1e-7,'DISTANCE')
    bands=dict(flat=0.,hilly=0.,mountain=0.,cobbled=0.)
    for a,b,u,v in zip(x,x[1:],z,z[1:]):
        g=abs(v-u)/(10*(b-a))
        check(g<=15.001,'GRADIENT')
        bands['flat' if g<1 else 'hilly' if g<6 else 'mountain']+=b-a
    check(all(abs(bands[k]/d*100-s['terrainPercentages'][k])<.001 for k in bands),'TERRAIN_PERCENTAGES')
    finish=(elev(d)-elev(d-.5))/5
    actual='uphill' if finish>=1 else 'downhill' if finish<=-1 else 'flat'
    check(actual==s['finish_characteristic'],'FINISH_LABEL')
    k=s['sprint_km']; check(.5<k<d-.5,'SPRINT_POSITION')
    if .5<k<d-.5:
        g=(elev(k+.5)-elev(k-.5))/10
        check(abs(g)<=2,'SPRINT_GRADIENT')
    last=0
    for c in s['kom_candidates']:
        k=c['km']; check(last<k<d,'KOM_ORDER');last=k
        if not 0<k<d:continue
        i=min(range(len(x)),key=lambda i:abs(x[i]-k))
        j=i
        while j>0 and z[j]-z[j-1]>1e-5:j-=1
        check(i>j and abs(z[i]-elev(k))<.01 and i<len(z)-1 and z[i]>=z[i+1]-.01,'KOM_SUMMIT')
        if i>j:
            check(category(x[i]-x[j],z[i]-z[j])==c['category'],'KOM_CATEGORY')
            check(abs(z[i]-z[j]-c['gain_m'])<.01,'KOM_GAIN')
    return dict(key=key,issues=sorted(set(issues)),finish_gradient_pct=round(finish,3),finish_actual=actual)
stages=json.loads(Path(sys.argv[1]).read_text(encoding='utf-8'))
assert len(stages)==len(targets)==38 and {(s['race_id'],s['stage']) for s in stages}==set(targets)
results=[review(s) for s in stages]
summary=dict(stages=len(results),passed=sum(not r['issues'] for r in results),failed=sum(bool(r['issues']) for r in results),issues=[r for r in results if r['issues']],production_status='NOT_APPROVED')
Path(sys.argv[2]).write_text(json.dumps(results,indent=2),encoding='utf-8')
print(json.dumps(summary))
sys.exit(1 if summary['failed'] else 0)
