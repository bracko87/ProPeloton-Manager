"""Offline profile resolution comparison; never approves production data."""
import argparse, json, math, bisect
import xml.etree.ElementTree as ET
from gpx_audit import distance
from gpx_review_helpers import smooth_elevation

def compare(path, target_km):
    segments=ET.parse(path).getroot().findall('.//{*}trkseg')
    if len(segments)!=1: raise ValueError('Expected one track segment')
    raw=[]
    for n in segments[0].findall('{*}trkpt'):
        e=n.find('{*}ele')
        if e is None: raise ValueError('Missing elevation')
        p=(float(n.attrib['lat']),float(n.attrib['lon']),float(e.text))
        if not all(map(math.isfinite,p)) or not (-90<=p[0]<=90 and -180<=p[1]<=180): raise ValueError('Invalid point')
        raw.append(p)
    if len(raw)<2: raise ValueError('Insufficient points')
    smoothed=smooth_elevation(raw)
    chain=[0.0]
    for a,b in zip(raw,raw[1:]): chain.append(chain[-1]+distance(a,b))
    measured=chain[-1]/1000
    if not math.isfinite(target_km) or target_km<=0 or measured<=0 or abs(target_km/measured-1)>0.01: raise ValueError('Invalid target distance')
    reference=sum(max(0,b[2]-a[2]) for a,b in zip(smoothed,smoothed[1:]))
    results=[]
    for spacing in (1000,250,100,50,25):
        count=math.ceil(target_km*1000/spacing)
        pts=[]
        for i in range(count+1):
            km=target_km*i/count
            x=chain[-1]*i/count
            j=bisect.bisect_right(chain,x)
            if j==len(chain): z=smoothed[-1][2]
            elif j==0: z=smoothed[0][2]
            else:
                f=(x-chain[j-1])/(chain[j]-chain[j-1])
                z=smoothed[j-1][2]+f*(smoothed[j][2]-smoothed[j-1][2])
            pts.append(dict(km=km,elevationM=z))
        ascent=sum(max(0,b['elevationM']-a['elevationM']) for a,b in zip(pts,pts[1:]))
        bands=dict(flat=0.,hilly=0.,mountain=0.)
        for a,b in zip(pts,pts[1:]):
            d=b['km']-a['km']
            g=abs(b['elevationM']-a['elevationM'])/(10*d)
            bands['flat' if g<2 else 'hilly' if g<6 else 'mountain']+=d
        results.append(dict(spacing_m=target_km*1000/count,point_count=len(pts),ascent_m=ascent,retention_pct=100*ascent/reference if reference else None,gradient_bands_pct={k:100*v/target_km for k,v in bands.items()},profilePoints=pts))
    return dict(reference_ascent_m=reference,measured_km=measured,distanceKm=target_km,results=results,production_status='NOT_APPROVED')
if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('gpx')
    p.add_argument('--distance-km',type=float,required=True)
    p.add_argument('--output',required=True)
    a=p.parse_args()
    r=compare(a.gpx,a.distance_km)
    with open(a.output,'w',encoding='utf-8') as f: json.dump(r,f,allow_nan=False)
    print(json.dumps({**r,'results':[{k:v for k,v in x.items() if k!='profilePoints'} for x in r['results']]},indent=2,allow_nan=False))
