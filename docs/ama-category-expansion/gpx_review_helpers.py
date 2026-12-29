"""Supplementary offline GPX checks. Review only."""
from gpx_audit import distance
from statistics import median
import math

def smooth_elevation(points, radius=2):
    if radius<0: raise ValueError("Negative radius")
    result=[]
    for i,p in enumerate(points):
        window=points[max(0,i-radius):i+radius+1]
        z=median(q[2] for q in window) if all(q[2] is not None for q in window) else None
        result.append((p[0],p[1],z))
    return result

def match_checkpoint(segments, checkpoint, tolerance_m=100):
    if not math.isfinite(tolerance_m) or tolerance_m<0: raise ValueError("Invalid tolerance")
    if not (-90<=checkpoint[0]<=90 and -180<=checkpoint[1]<=180): raise ValueError("Invalid checkpoint")
    best=None
    chainage=0.0
    for segment in segments:
        previous=None
        for p in segment:
            if previous is not None: chainage+=distance(previous,p)
            offset=distance(p,checkpoint)
            if best is None or offset<best["offset_m"]:
                best=dict(offset_m=offset,chainage_km=chainage/1000)
            previous=p
    if best is None: raise ValueError("Empty track")
    best["within_tolerance"]=best["offset_m"]<=tolerance_m
    best["method"]="nearest_sample_not_segment_projection"
    return best
