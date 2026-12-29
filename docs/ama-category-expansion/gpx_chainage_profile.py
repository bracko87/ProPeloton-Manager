"""Offline terrain inspection; candidate data only."""
import argparse, json, xml.etree.ElementTree as ET
from gpx_audit import audit, distance

def profile(path):
    summary=audit(path)
    rows=[]
    chain=0.0
    for seg in ET.parse(path).getroot().findall('.//{*}trkseg'):
        previous=None
        for n in seg.findall('{*}trkpt'):
            el=n.find('{*}ele')
            p=(float(n.attrib['lat']),float(n.attrib['lon']),float(el.text) if el is not None else None)
            if previous is not None: chain+=distance(previous,p)
            rows.append((chain,p))
            previous=p
    samples=[]
    for km in range(int(chain/1000)+1):
        d,p=min(rows,key=lambda r:abs(r[0]-km*1000))
        samples.append(dict(target_km=km,actual_km=round(d/1000,4),lat=p[0],lon=p[1],elevation_m=p[2]))
    d,p=rows[-1]
    samples.append(dict(target_km='finish',actual_km=d/1000,lat=p[0],lon=p[1],elevation_m=p[2]))
    return dict(distance_km=summary['distance_km'],segments=summary['segments'],samples=samples,production_status='NOT_APPROVED')
if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('gpx')
    a=p.parse_args()
    print(json.dumps(profile(a.gpx),indent=2,allow_nan=False))
