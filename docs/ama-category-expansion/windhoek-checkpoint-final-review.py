import json,sys,math
data=json.load(open(sys.argv[1],encoding='utf-8'))
p=next(r['profilePoints'] for r in data['results'] if abs(r['spacing_m']-100)<1e-6)
assert len(p)==1001
def slope(a,b):return (b['elevationM']-a['elevationM'])/(10*(b['km']-a['km']))
for k in (16.1,76.4):
    candidates=[q for q in p if abs(q['km']-k)<=2]
    peak=max(candidates,key=lambda q:q['elevationM'])
    i=p.index(peak)
    print(json.dumps(dict(kind='KOM',proposed_km=k,local_peak=peak,window_edge=peak in (candidates[0],candidates[-1]),approach_gradient=slope(p[i-5],peak),departure_gradient=slope(peak,p[i+5]))))
options=[]
for i in range(285,401):
    a,b=p[i-5],p[i+5]
    grades=[abs(slope(p[j],p[j+1])) for j in range(i-5,i+5)]
    options.append(dict(km=p[i]['km'],average_gradient=slope(a,b),max_absolute_gradient=max(grades)))
print(json.dumps(dict(kind='SPRINT',previous=next(q for q in options if q['km']==35),alternatives=sorted(options,key=lambda q:q['max_absolute_gradient'])[:5],scope='elevation only; road geometry not verified')))
