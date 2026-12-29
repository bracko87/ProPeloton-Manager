import sys,json
from pathlib import Path
p=Path(__file__).resolve().parent
fallback=Path(sys.argv[1])
rows=json.loads(fallback.read_text(encoding='utf-8'))
assert len(rows)==4 and len({(r['race_id'],r['stage']) for r in rows})==4
s=(p/'validate-africa-estimated-profiles.py').read_text(encoding='utf-8')
s=s.replace("stages=json.loads(Path(sys.argv[1]).read_text(encoding='utf-8'))","stages=json.loads(Path(sys.argv[1]).read_text(encoding='utf-8'))\ntargets={(r['race_id'],r['stage']):r['assumptions'] for r in stages}")
s=s.replace('len(targets)==38','len(targets)==4')
(p/'validate-africa-fallback-local.py').write_text(s,encoding='utf-8')
s=(p/'africa-bulk-engine-local.ts').read_text(encoding='utf-8').replace('assert.equal(stages.length,38)','assert.equal(stages.length,4)')
(p/'africa-fallback-engine-local.ts').write_text(s,encoding='utf-8')
print('Fallback validation and simulation runners generated')
