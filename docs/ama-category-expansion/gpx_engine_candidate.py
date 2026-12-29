"""Offline candidate conversion, not an approved engine input."""
import argparse, json, math
from gpx_chainage_profile import profile

def convert(data, target_km):
    measured = data['distance_km']
    if not math.isfinite(target_km) or target_km <= 0 or measured <= 0:
        raise ValueError('Invalid distance')
    if data['segments'] != 1:
        raise ValueError('Multiple segments require manual review')
    if abs(target_km / measured - 1) > 0.01:
        raise ValueError('Distance mismatch exceeds 1 percent')
    points = []
    for sample in data['samples']:
        km = sample['actual_km'] * target_km / measured
        z = sample['elevation_m']
        if z is None or not math.isfinite(z):
            raise ValueError('Missing or invalid elevation')
        if points and km <= points[-1]['km']:
            if km == points[-1]['km']:
                continue
            raise ValueError('Non-monotonic profile')
        points.append(dict(km=km,elevationM=z))
    if len(points)<2 or abs(points[0]['km'])>1e-8 or abs(points[-1]['km']-target_km)>1e-8:
        raise ValueError('Invalid endpoints')
    points[-1]['km']=target_km
    bands=dict(flat=0.0,hilly=0.0,mountain=0.0)
    for a,b in zip(points,points[1:]):
        d=b['km']-a['km']
        grade=abs(b['elevationM']-a['elevationM'])/(10*d)
        bands['flat' if grade<2 else 'hilly' if grade<6 else 'mountain']+=d
    return dict(distanceKm=target_km,profilePoints=points,
                provisionalGradientBandsPct={k:100*v/target_km for k,v in bands.items()},
                bandMethod='absolute sampled gradient: below 2%, 2 to below 6%, 6% and above; not engine terrain classification',
                terrainPercentages=None,production_status='NOT_APPROVED')
if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('gpx')
    p.add_argument('--distance-km',type=float,required=True)
    a=p.parse_args()
    print(json.dumps(convert(profile(a.gpx),a.distance_km),indent=2,allow_nan=False))
