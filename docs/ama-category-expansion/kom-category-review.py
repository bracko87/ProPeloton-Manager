"""Private KOM candidate review. Thresholds are proposed game policy, not UCI rules."""
import json, sys, math, bisect
def category(length,gain):
    if length<0.5 or gain<20 or gain/(10*length)<3: return None
    score=length*(gain/(10*length))**2
    for limit,cat in [(600,'HC'),(300,'1'),(150,'2'),(60,'3'),(0,'4')]:
        if score>=limit: return cat
def review(points):
    x=[float(p['km']) for p in points]
    z=[float(p['elevationM']) for p in points]
    if len(x)<2 or not all(map(math.isfinite,x+z)) or any(b<=a for a,b in zip(x,x[1:])): raise ValueError('Invalid profile')
    def elev(k):
        i=bisect.bisect_right(x,k)-1
        if i==len(x)-1:return z[i]
        return z[i]+(z[i+1]-z[i])*(k-x[i])/(x[i+1]-x[i])
    # Fixed 100 m grid; 500 m rolling gradient identifies climbing sections.
    n=math.ceil((x[-1]-x[0])*10)
    grid=[x[0]+(x[-1]-x[0])*i/n for i in range(n+1)]
    runs=[]; start=None
    for i,k in enumerate(grid[:-1]):
        end=min(x[-1],k+0.5)
        uphill=end-k>=0.499999999 and (elev(end)-elev(k))/(10*(end-k))>=3
        if uphill and start is None:start=k
        if start is not None and (not uphill or i==len(grid)-2):
            finish=min(x[-1],k+0.4)
            gain=elev(finish)-elev(start)
            cat=category(finish-start,gain)
            if cat:runs.append(dict(start_km=round(start,3),checkpoint_km=round(finish,3),length_km=round(finish-start,3),gain_m=round(gain,2),gradient_pct=round(gain/(10*(finish-start)),3),category=cat))
            start=None
    return runs
def tests():
    for length,gain,expected in [(0.4,40,None),(1,19,None),(1,30,'4'),(2,120,'3'),(4,280,'2'),(8,560,'1'),(12,960,'HC'),(2,40,None)]:
        assert category(length,gain)==expected,(length,gain,expected)
    assert review([dict(km=0,elevationM=100),dict(km=10,elevationM=100)])==[]
    assert review([dict(km=0,elevationM=100),dict(km=10,elevationM=0)])==[]
    try:review([dict(km=0,elevationM=0),dict(km=0,elevationM=10)])
    except ValueError:pass
    else:raise AssertionError('duplicate accepted')
    print('PASS 11 synthetic policy checks')
if __name__=='__main__':
    tests()
    data=json.load(open(sys.argv[1],encoding='utf-8'))
    profile=next(p for p in data['results'] if abs(p['spacing_m']-100)<1e-6)
    result=review(profile['profilePoints'])
    print(json.dumps(dict(candidates=result,production_status='NOT_APPROVED'),indent=2))
