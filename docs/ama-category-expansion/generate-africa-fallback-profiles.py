"""Four synthetic fallbacks; does not replace or claim recovery of GPX exports."""
import json,sys,runpy
from pathlib import Path
p=Path(__file__).resolve().parent
g=runpy.run_path(str(p/'generate-africa-estimated-profiles-v2.py'))
fallbacks=[('NEW-001',1,1100,100,'hilly'),('NEW-002',1,1500,100,'hilly'),('NEW-111',1,250,80,'flat'),('NEW-121',2,1200,30,'hilly')]
rows=[]
for race,stage,ascent,base,terrain in fallbacks:
    s=dict(race_id=race,stage=stage,estimated_ascent_m=ascent,synthetic_base_elevation_m=base,terrain_intent=terrain)
    r=g['generate'](s)
    assert r==g['generate'](s)
    r['source']='SYNTHETIC_FALLBACK_GPX_UNAVAILABLE'
    r['assumptions']=s
    rows.append(r)
assert len(rows)==4
Path(sys.argv[1]).write_text(json.dumps(rows,indent=2),encoding='utf-8')
print(json.dumps(dict(stages=len(rows),points=sum(len(r['profilePoints']) for r in rows),kom_candidates=sum(len(r['kom_candidates']) for r in rows),deterministic=True,production_status='NOT_APPROVED')))
