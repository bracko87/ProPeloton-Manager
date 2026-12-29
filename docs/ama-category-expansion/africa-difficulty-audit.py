"""Read-only difficulty audit of the 42 synthetic stage simulation results."""
import json,sys,statistics,collections
from pathlib import Path
def load(p):return json.loads(Path(p).read_text(encoding='utf-8'))
profiles=load(sys.argv[1])+load(sys.argv[2])
results=load(sys.argv[3])+load(sys.argv[4])
key=lambda p:p['race_id']+'-S'+str(p['stage'])
lookup={r['key']:r for r in results}
assert len(profiles)==len(lookup)==42 and {key(p) for p in profiles}==set(lookup)
groups=collections.defaultdict(list)
rows=[]
for p in profiles:
    r=lookup[key(p)]
    assert r['passed'] and r['deterministic']
    t=r['terrain']; diff=r['difficulty']
    row=dict(key=key(p),intent=p['terrain_intent'],distance=p['distanceKm'],ascent=p['elevationGainM'],ascent_per_km=round(p['elevationGainM']/p['distanceKm'],2),finish=p['finish_characteristic'],finished=r['finished'],kom=len(p['kom_candidates']),terrain=t,difficulty=diff)
    rows.append(row);groups[p['terrain_intent']].append(row)
summary={}
for intent,group in sorted(groups.items()):
    summary[intent]=dict(stages=len(group),median_ascent_per_km=statistics.median(r['ascent_per_km'] for r in group),finished_range=[min(r['finished'] for r in group),max(r['finished'] for r in group)],difficulty_distribution=dict(collections.Counter(json.dumps(r['difficulty'],sort_keys=True) for r in group)))
Path(sys.argv[5]).write_text(json.dumps(rows,indent=2),encoding='utf-8')
print(json.dumps(dict(stages=len(rows),groups=summary,production_status='NOT_APPROVED'),indent=2))
for r in rows:
    print(json.dumps({k:r[k] for k in ('key','intent','ascent_per_km','finish','finished','difficulty')},separators=(',',':')))
