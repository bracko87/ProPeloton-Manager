"""Offline combined review; no production approval."""
import argparse, json, math
import xml.etree.ElementTree as ET
from gpx_audit import audit
from gpx_review_helpers import smooth_elevation, match_checkpoint

def review(path, checkpoints=(), tolerance_m=100):
    result=audit(path)
    segments=[]
    for seg in ET.parse(path).getroot().findall('.//{*}trkseg'):
        points=[]
        for node in seg.findall('{*}trkpt'):
            el=node.find('{*}ele')
            points.append((float(node.attrib['lat']),float(node.attrib['lon']),float(el.text) if el is not None else None))
        segments.append(points)
    up=down=0.0
    missing_pairs=0
    for segment in segments:
        smoothed=smooth_elevation(segment)
        for a,b in zip(smoothed,smoothed[1:]):
            if a[2] is None or b[2] is None:
                missing_pairs+=1
                continue
            dz=b[2]-a[2]
            up+=max(0,dz)
            down+=max(0,-dz)
    result.update(smoothed_ascent_m=up,smoothed_descent_m=down,
                  smoothed_missing_pairs=missing_pairs,
                  smoothing_method='five_sample_median',
                  checkpoints=[dict(name=c['name'],**match_checkpoint(segments,(c['lat'],c['lon']),tolerance_m)) for c in checkpoints])
    return result

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('gpx')
    p.add_argument('--expected-km',type=float,required=True)
    p.add_argument('--checkpoints')
    p.add_argument('--tolerance-m',type=float,default=100)
    a=p.parse_args()
    if not math.isfinite(a.expected_km) or a.expected_km<=0: p.error('Invalid expected distance')
    if not math.isfinite(a.tolerance_m) or a.tolerance_m<0: p.error('Invalid tolerance')
    checkpoints=[]
    if a.checkpoints:
        with open(a.checkpoints,encoding='utf-8') as f: checkpoints=json.load(f)
    r=review(a.gpx,checkpoints,a.tolerance_m)
    r['expected_km']=a.expected_km
    r['distance_error_pct']=100*(r['distance_km']/a.expected_km-1)
    print(json.dumps(r,indent=2,allow_nan=False))
