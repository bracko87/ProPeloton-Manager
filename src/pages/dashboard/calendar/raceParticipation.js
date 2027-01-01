// Confirm a race from actual recorded results, never from an application or DNS.
export const PARTICIPATION_STATUSES = ['finished', 'dnf', 'dsq', 'otl'];
const categoryColors = {
  '1.uwt': 'bg-red-100 text-red-800',
  '2.uwt': 'bg-rose-100 text-rose-800',
  '1.pro': 'bg-blue-100 text-blue-800',
  '2.pro': 'bg-indigo-100 text-indigo-800',
  '1.hc': 'bg-violet-100 text-violet-800',
  '2.hc': 'bg-fuchsia-100 text-fuchsia-800',
  '1.1': 'bg-emerald-100 text-emerald-800',
  '2.1': 'bg-teal-100 text-teal-800',
  '1.2': 'bg-amber-100 text-amber-800',
  '2.2': 'bg-orange-100 text-orange-800',
  'wrc': 'bg-yellow-100 text-yellow-900',
  'national association': 'bg-cyan-100 text-cyan-800',
  'nc': 'bg-sky-100 text-sky-800',
};
export function raceCategoryBadgeClass(category) {
  return categoryColors[String(category ?? '').trim().toLowerCase()] ?? 'bg-slate-100 text-slate-700';
}
// Active month only; stage IDs have an existing database index. Do not query
// future or cancelled stages, nor use current rider membership for historical attribution.
export function participationStageMap(races, stagesByRaceId, gameDate) {
  const stages = new Map();
  if (!gameDate) return stages;
  const today = gameDate.slice(0, 10);
  for (const race of races) {
    for (const stage of stagesByRaceId[race.id] ?? []) {
      if (stage.id && stage.stage_date && stage.stage_date.slice(0, 10) <= today && !stage.weather_cancelled) {
        stages.set(stage.id, race.id);
      }
    }
  }
  return stages;
}
// Fetch in small sequential batches, with only result identifiers and status.
// The caller owns the team filter and abort controller.
export async function confirmedParticipation(stageMap, fetchRows, signal) {
  const ids = [...stageMap.keys()];
  const races = new Set();
  for (let i = 0; i < ids.length; i += 24) {
    if (signal?.aborted) throw new Error('participation_aborted');
    const rows = await fetchRows(ids.slice(i, i + 24));
    for (const row of rows) {
      if (stageMap.get(row.stage_id) === row.race_id && PARTICIPATION_STATUSES.includes(row.status)) {
        races.add(row.race_id);
      }
    }
  }
  return races;
}
