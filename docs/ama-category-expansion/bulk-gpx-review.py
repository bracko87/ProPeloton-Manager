"""Batch offline screening; missing GPX never passes."""
import argparse, csv, json, pathlib
from gpx_full_review import review
from gpx_engine_profile_v2 import compare

def run(inventory, directory, output, region):
    directory=pathlib.Path(directory)
    output=pathlib.Path(output)
    output.mkdir(parents=True, exist_ok=True)
    with open(inventory, encoding='utf-8-sig', newline='') as f:
        rows=[r for r in csv.DictReader(f) if r['region'].lower()==region.lower()]
    if not rows:
        raise ValueError('No matching stages')
    results=[]
    for row in rows:
        key=row['race_id']+'-S'+row['stage']
        path=directory/(key+'.gpx')
        item=dict(stage=key,name=row['race_name'],production_status='NOT_APPROVED')
        try:
            if not path.is_file():
                item['status']='MISSING_GPX'
            else:
                target=float(row['distance_km'])
                audit=review(path)
                profiles=compare(path,target)
                eligible=[p for p in profiles['results'] if p['retention_pct'] is not None and p['retention_pct']>=98]
                item.update(measured_km=profiles['measured_km'],reference_ascent_m=profiles['reference_ascent_m'],audit=audit)
                if eligible:
                    selected=max(eligible,key=lambda p:p['spacing_m'])
                    item.update(status='PROFILE_CANDIDATE',spacing_m=selected['spacing_m'],retention_pct=selected['retention_pct'])
                    (output/(key+'.json')).write_text(json.dumps(profiles,allow_nan=False),encoding='utf-8')
                else:
                    item['status']='RETENTION_REVIEW'
        except Exception as exc:
            item.update(status='REVIEW_ERROR',error=str(exc))
        results.append(item)
    counts={s:sum(r['status']==s for r in results) for s in sorted({r['status'] for r in results})}
    report=dict(region=region,stages=len(rows),counts=counts,results=results,production_status='NOT_APPROVED')
    (output/'bulk-report.json').write_text(json.dumps(report,indent=2,allow_nan=False),encoding='utf-8')
    print(json.dumps(dict(region=region,stages=len(rows),counts=counts),indent=2))

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('inventory')
    p.add_argument('gpx_directory')
    p.add_argument('output_directory')
    p.add_argument('--region',default='africa')
    a=p.parse_args()
    run(a.inventory,a.gpx_directory,a.output_directory,a.region)
