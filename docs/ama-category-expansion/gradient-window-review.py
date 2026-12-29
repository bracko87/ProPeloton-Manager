"""Offline candidate gradient calculation and regression checks."""
import bisect, json, sys, math

def compare(points):
    x=[p['km'] for p in points]
    z=[p['elevationM'] for p in points]
    if len(x)<2 or not all(map(math.isfinite,x+z)) or any(b<=a for a,b in zip(x,x[1:])):
        raise ValueError('Invalid profile')
    def elevation(k):
        j=bisect.bisect_right(x,k)
        if j==len(x): return z[-1]
        return z[j-1]+(z[j]-z[j-1])*(k-x[j-1])/(x[j]-x[j-1])
    legacy=max([0]+[(b-a)/(10*(v-u)) for u,v,a,b in zip(x,x[1:],z,z[1:]) if v-u>=0.5])
    if x[-1]-x[0]<0.5: return dict(legacy=legacy,window=0)
    starts=sorted({x[0],x[-1]-0.5,*[k for k in x if x[0]<=k<=x[-1]-0.5],*[k-0.5 for k in x if x[0]<=k-0.5<=x[-1]-0.5]})
    best=max(starts,key=lambda k:elevation(k+0.5)-elevation(k))
    return dict(legacy=legacy,window=max(0,(elevation(best+0.5)-elevation(best))/5),window_start_km=best)

def points(xs,zs): return [dict(km=x,elevationM=z) for x,z in zip(xs,zs)]
def tests():
    for step in (1,0.5,0.25,0.1,0.05,0.025):
        xs=[i*step for i in range(round(2/step)+1)]
        assert math.isclose(compare(points(xs,[40*x for x in xs]))['window'],4)
    assert compare(points([0,1],[10,10]))['window']==0
    assert compare(points([0,1],[20,10]))['window']==0
    assert compare(points([0,0.2],[0,20]))['window']==0
    assert math.isclose(compare(points([0,0.2,0.7,1],[0,0,30,30]))['window'],6)
    assert compare(points([0,0.1,0.2,0.5,1],[0,10,0,0,0]))['window']==0
    print('PASS: 11 synthetic gradient checks')
if __name__=='__main__':
    tests()
    if len(sys.argv)>1:
        with open(sys.argv[1],encoding='utf-8') as f: data=json.load(f)
        print(json.dumps([dict(spacing_m=p['spacing_m'],**compare(p['profilePoints'])) for p in data['results']],indent=2))
