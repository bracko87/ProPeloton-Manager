# Private Coffee Highlands comparison (Windows PowerShell)

Use a separate checkout, never the production deployment folder. No Supabase credentials are needed by the test. Do not upload the input or logs to GitHub.

Export the single JSON value from the following read-only query using the Supabase SQL editor. Save the JSON object (not the SQL result array) as a UTF-8 file outside the repository, e.g. C:\PrivateRaceTests\coffee-stage4.json.

```sql
select u.input_snapshot_json as snapshot
from race_stage_simulation_runs u
join race_stages s on s.id=u.stage_id
join races a on a.id=u.race_id
where a.name ilike '%Coffee Highlands%'
and s.stage_number=4 and u.status='completed';
```

From a separate checkout of review/mountain-race-rebalance, run npm ci. Then run:

```powershell
$env:PPM_PRIVATE_RACE_SNAPSHOT = 'C:\PrivateRaceTests\coffee-stage4.json'
$engine = 'src/universal-race-engine/runRaceEngine.ts'
$backup = [IO.File]::ReadAllBytes((Resolve-Path $engine))
try {
  git restore --source=88d7b706e04283aa9858fb7a25d46a835a449895 --worktree -- $engine
  if ($LASTEXITCODE -ne 0) { throw 'Baseline restore failed' }
  npx --yes vitest@3.2.4 run src/universal-race-engine/runRaceEngine.test.ts -t 'runs a private historical snapshot without persistence' --reporter=verbose | Tee-Object C:\PrivateRaceTests\original.log
  if ($LASTEXITCODE -ne 0) { throw 'Original test failed' }
  [IO.File]::WriteAllBytes((Resolve-Path $engine), $backup)
  npx --yes vitest@3.2.4 run src/universal-race-engine/runRaceEngine.test.ts -t 'runs a private historical snapshot without persistence' --reporter=verbose | Tee-Object C:\PrivateRaceTests\candidate.log
  if ($LASTEXITCODE -ne 0) { throw 'Candidate test failed' }
} finally {
  [IO.File]::WriteAllBytes((Resolve-Path $engine), $backup)
  Remove-Item Env:PPM_PRIVATE_RACE_SNAPSHOT -ErrorAction SilentlyContinue
}
```

Compare PRIVATE_RACE_SUMMARY lines. First verify the baseline reproduces official results; the frozen main commit may not be the exact historical production worker. If it differs, do not claim historical reproduction. No results are persisted. Do not commit the snapshot or logs.
