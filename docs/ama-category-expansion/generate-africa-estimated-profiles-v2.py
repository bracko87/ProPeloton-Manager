"""Generate private synthetic stage profiles; never represents measured geography."""
import csv,json,math,sys,runpy,random
from pathlib import Path
root=Path(__file__).resolve().parent
inputs=json.loads((root/'africa-estimated-profile-inputs-v1.json').read_text(encoding='utf-8'))
inventory={(r['race_id'],int(r['stage'])):r for r in csv.DictReader((root/'worldwide-stage-validation-inventory-v2.csv').open(encoding='utf-8')) if r['region'].lower()=='africa'}
category=runpy.run_path(str(root/'kom-category-review.py'))['category']
def generate(s):
    key=s['race_id'],s['stage']
    d=float(inventory[key]['distance_km']); gain=s['estimated_ascent_m']; base=s['synthetic_base_elevation_m']
    terrain=s['terrain_intent']
    count={'flat':8,'rolling':7,'hilly':5,'mountain':3}[terrain]
    rng=random.Random(key[0]+':'+str(key[1]))
    weights=[rng.uniform(.65,1.35) for _ in range(count)]
    heights=[gain*w/sum(weights) for w in weights]
    knots=[(0,base)]
    climbs=[]
    finish='flat'
    if terrain in ('hilly','mountain'):
        finish=rng.choice(['flat','uphill','downhill'])
    for j,height in enumerate(heights):
        cell=d/count
        start=(j+rng.uniform(.06,.14))*cell
        width=cell*rng.uniform(.48,.72)
        summit=start+width*rng.uniform(.42,.58)
        end=start+width
        if j==count-1 and finish=='uphill':
            summit=d
            end=d
        elif j==count-1 and finish=='downhill':
            end=d
        length=summit-start
        # Variable slopes within each climb, preserving net ascent.
        knots.extend([(start,base),(start+length*.4,base+height*.32),(summit,base+height)])
        if end>summit:knots.append((end,base))
        cat=category(length,height)
        if cat and summit<d:climbs.append(dict(km=round(summit,6),category=cat,gain_m=height))
    if knots[-1][0]<d:knots.append((d,base))
    n=math.ceil(d*10)
    # Include exact breakpoints so total ascent and summits are preserved.
    xs=sorted(set(d*i/n for i in range(n+1))|set(k for k,z in knots))
    xs=[x for i,x in enumerate(xs) if i==0 or x-xs[i-1]>1e-7]
    points=[]; j=0
    for x in xs:
        while j<len(knots)-2 and x>knots[j+1][0]:j+=1
        a,z=knots[j]; b,w=knots[j+1]
        points.append(dict(km=x,elevationM=round(z+(w-z)*(x-a)/(b-a),6)))
    ascent=0; bands=dict(flat=0.,hilly=0.,mountain=0.,cobbled=0.); maxgrad=0
    for a,b in zip(points,points[1:]):
        dx=b['km']-a['km']; dz=b['elevationM']-a['elevationM']; g=dz/(10*dx)
        ascent+=max(0,dz); maxgrad=max(maxgrad,abs(g))
        bands['flat' if abs(g)<1 else 'hilly' if abs(g)<6 else 'mountain']+=dx
    assert abs(ascent-gain)<0.01 and points[0]['km']==0 and abs(points[-1]['km']-d)<1e-8
    assert maxgrad<=15, (key,maxgrad)
    sprint=round((count//2+0.9)*d/count,6)
    assert 0<sprint<d and all(0<c['km']<d for c in climbs)
    return dict(race_id=key[0],stage=key[1],distanceKm=d,elevationGainM=round(ascent,3),terrain_intent=terrain,terrainType='flat' if terrain=='flat' else 'mountain' if terrain=='mountain' else 'hilly',terrainPercentages={k:round(v/d*100,6) for k,v in bands.items()},profilePoints=points,kom_candidates=climbs,sprint_km=sprint,finish_characteristic=finish,max_abs_gradient_pct=round(maxgrad,3),source='SYNTHETIC_ESTIMATE',production_status='NOT_APPROVED')
def main():
    stages=[generate(s) for s in inputs['stages']]
    assert len(stages)==38 and len({(s['race_id'],s['stage']) for s in stages})==38
    assert stages==[generate(s) for s in inputs['stages']]
    Path(sys.argv[1]).write_text(json.dumps(stages,indent=2),encoding='utf-8')
    print(json.dumps(dict(stages=len(stages),points=sum(len(s['profilePoints']) for s in stages),kom_candidates=sum(len(s['kom_candidates']) for s in stages),finishes={f:sum(s['finish_characteristic']==f for s in stages) for f in ('flat','uphill','downhill')},deterministic=True,production_status='NOT_APPROVED')))
if __name__=='__main__':main()
