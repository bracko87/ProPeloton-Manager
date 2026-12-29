"""Offline GPX audit; never modifies game data. Python 3 standard library."""
import argparse, json, math, xml.etree.ElementTree as ET

def distance(a,b):
    p,q=map(math.radians,(a[0],b[0]))
    dp=q-p
    dl=math.radians(b[1]-a[1])
    h=math.sin(dp/2)**2+math.cos(p)*math.cos(q)*math.sin(dl/2)**2
    return 6371008.8*2*math.asin(math.sqrt(min(1,max(0,h))))

def audit(path):
    root=ET.parse(path).getroot()
    segments=root.findall('.//{*}trkseg')
    if not segments: raise ValueError('No track segments; route points are not a measured track')
    total=up=down=0.0
    count=missing=0
    grades=[]
    gaps=[]
    previous=None
    for seg in segments:
        points=[]
        for node in seg.findall('{*}trkpt'):
            lat,lon=float(node.attrib['lat']),float(node.attrib['lon'])
            if not (-90<=lat<=90 and -180<=lon<=180): raise ValueError('Invalid coordinate')
            el=node.find('{*}ele')
            z=float(el.text) if el is not None else None
            if z is not None and not math.isfinite(z): raise ValueError('Invalid elevation')
            missing+=z is None
            points.append((lat,lon,z))
        count+=len(points)
        if points and previous is not None: gaps.append(distance(previous,points[0]))
        if points: previous=points[-1]
        for a,b in zip(points,points[1:]):
            d=distance(a,b); total+=d
            if a[2] is not None and b[2] is not None:
                dz=b[2]-a[2]; up+=max(0,dz); down+=max(0,-dz)
                if d>=20: grades.append(100*dz/d)
    if count<2 or total<=0: raise ValueError('Insufficient track geometry')
    return dict(points=count,segments=len(segments),distance_km=total/1000,raw_ascent_m=up,raw_descent_m=down,missing_elevation_points=missing,max_sample_gradient_pct=max(grades,default=None),min_sample_gradient_pct=min(grades,default=None),segment_gaps_m=gaps,production_status='NOT_APPROVED')

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('gpx')
    p.add_argument('--expected-km',type=float,required=True)
    a=p.parse_args()
    if not math.isfinite(a.expected_km) or a.expected_km<=0: p.error('Expected distance must be positive')
    r=audit(a.gpx)
    r['expected_km']=a.expected_km
    r['distance_error_pct']=100*(r['distance_km']/a.expected_km-1)
    print(json.dumps(r,indent=2,allow_nan=False))
