// Per-lease minimum start-to-start spacing; no database lock or sleeping session.
export function createCheckpointUploadPacer(minIntervalMs = 150,
  now = () => performance.now(),
  sleep = ms => new Promise(resolve => setTimeout(resolve, ms))) {
  if (!Number.isFinite(minIntervalMs) || minIntervalMs < 0) throw new Error('Invalid upload pacing interval')
  let previousStart = -Infinity
  return async function paceCheckpointUpload() {
    const wait = previousStart + minIntervalMs - now()
    if (wait > 0) await sleep(wait)
    previousStart = now()
  }
}
