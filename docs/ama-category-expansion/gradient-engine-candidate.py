"""Generate an untracked private engine candidate beside the original source."""
from pathlib import Path
root=Path(__file__).resolve().parents[2]
src=root/'src/universal-race-engine/runRaceEngine.ts'
dest=src.with_name('runRaceEngine.gradient-candidate.ts')
smoke=Path(__file__).with_name('windhoek-engine-smoke.ts')
runner=smoke.with_name('windhoek-engine-smoke-candidate.ts')
s=src.read_text(encoding='utf-8')
anchor='  const [\n    flatShare,\n    rollingShare,\n    climbingShare,\n    descentShare,\n  ] = normalizeTerrainShares('
assert s.count(anchor)==1, 'Engine source changed'
patch="""  // Candidate only: preserve legacy coarse-profile behavior.
  if (segments.some(segment => segment.distanceKm < 0.5 - 1e-9)) {
    const p = stage.profilePoints
    const first = p[0].km
    const last = p[p.length - 1].km
    const elevation = (km: number): number => {
      let lo = 0, hi = p.length - 1
      while (hi - lo > 1) {
        const mid = Math.floor((lo + hi) / 2)
        if (p[mid].km <= km) lo = mid
        else hi = mid
      }
      return p[lo].elevationM + (p[hi].elevationM - p[lo].elevationM) *
        (km - p[lo].km) / (p[hi].km - p[lo].km)
    }
    if (last - first >= 0.5) {
      const starts = [first, last - 0.5, ...p.flatMap(point => [point.km, point.km - 0.5])]
      for (const k of starts) {
        if (k >= first && k <= last - 0.5) {
          maximumImportantGradient = Math.max(maximumImportantGradient,
            (elevation(k + 0.5) - elevation(k)) / 5)
        }
      }
    }
  }

"""
dest.write_text(s.replace(anchor,patch+anchor),encoding='utf-8')
r=smoke.read_text(encoding='utf-8').replace('/runRaceEngine.ts','/runRaceEngine.gradient-candidate.ts')
r=r.replace('terrain:result.terrain,','terrain:result.terrain,difficulty:result.difficulty,')
runner.write_text(r,encoding='utf-8')
print('Private candidate generated; original engine unchanged.')
print(dest)
print(runner)
