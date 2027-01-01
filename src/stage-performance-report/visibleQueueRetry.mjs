// Only for a request the player already submitted. No background scheduler,
// no eager requests and no automatic coin confirmation. The SQL lease/gates
// continue to decide whether generation is allowed.
export const WAITING_REPORT_STATES = ['pending','deferred','busy','retry'];
export function reportRetryDelay(state, attempt, random = Math.random) {
  // Evidence failure has a real five-minute server backoff.
  const base = state === 'retry' ? 300_000 : Math.min(120_000, 30_000 * 2 ** Math.min(2, Math.max(0, attempt)));
  return base + Math.floor(Math.max(0, Math.min(1, random())) * 5_000);
}
export function scheduleVisibleReportRetry({visibility, delay, retry, setTimer = setTimeout, clearTimer = clearTimeout}) {
  let timer = null;
  let stopped = false;
  function cancelTimer() {
    if (timer !== null) { clearTimer(timer); timer = null; }
  }
  function stop() {
    stopped = true;
    cancelTimer();
    visibility.removeEventListener('visibilitychange', update);
  }
  function update() {
    cancelTimer();
    if (stopped || visibility.visibilityState !== 'visible') return;
    timer = setTimer(() => {
      timer = null;
      if (stopped || visibility.visibilityState !== 'visible') return;
      stop();
      retry();
    }, delay);
  }
  visibility.addEventListener('visibilitychange', update);
  update();
  return stop;
}
