import { useState } from "react";

export type RaceTravelOption = {
  enabled: boolean;
  preparation_id: string | null;
  travel_days: 1 | 2 | 3;
  departure_game_at: string | null;
  actual_departure_game_at: string | null;
  composition_lock_game_at: string | null;
  editable: boolean;
  available_travel_days?: number[];
  estimated_travel_fatigue?: number | null;
  potential_extra_recovery_two?: number | null;
  potential_extra_recovery_three?: number | null;
};

type Props = {
  value: RaceTravelOption | null;
  onSave: (days: 1 | 2 | 3) => Promise<void>;
  disabled?: boolean;
  translate: (key: string, fallback: string) => string;
};

export default function TravelOptionSelector({ value, onSave, disabled, translate: t }: Props) {
  const [pending, setPending] = useState<1 | 2 | 3 | null>(null);
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState<string | null>(null);
  if (!value?.enabled) return null;
  const locked = disabled || busy || !value.editable;
  const format = (date: string | null) => date ? date.replace("T", " ").slice(0, 16) : "—";
  const proposedDate = (days: 1 | 2 | 3, lock: boolean) => {
    if (!value.departure_game_at || days === 1) return null;
    const raw = value.departure_game_at.replace(" ", "T");
    const current = new Date(raw.endsWith("Z") || /[+-]\d\d:\d\d$/.test(raw) ? raw : raw + "Z");
    if (!Number.isFinite(current.getTime())) return null;
    return new Date(current.getTime() + (value.travel_days - days - (lock ? 1 : 0)) * 86400000).toISOString();
  };
  async function save(days: 1 | 2 | 3) {
    if (locked || days === value?.travel_days || (value?.available_travel_days && !value.available_travel_days.includes(days))) return;
    setBusy(true);
    setFailed(null);
    try { await onSave(days); setPending(null); }
    catch (error) { setFailed(error instanceof Error ? error.message : typeof error === 'object' && error !== null && 'message' in error ? String(error.message) : t("travel.error", "Travel option could not be saved.")); }
    finally { setBusy(false); }
  }
  return (
    <section className="rounded-lg border border-slate-200 bg-white p-3 shadow-sm space-y-2">
      <h3 className="text-base font-semibold text-slate-900">{t("travel.title", "Travel preparation")}</h3>
      {!value.preparation_id && <p className="text-xs text-slate-600">{t("travel.saveDraftFirst", "Save your Race Plan first to unlock travel options.")}</p>}
      <fieldset disabled={locked} className="grid grid-cols-1 gap-2 md:grid-cols-3">
        <legend className="sr-only">{t("travel.title", "Travel preparation")}</legend>
        {([1, 2, 3] as const).map(days => (
          <label key={days} className={`flex flex-col gap-1 rounded-lg border p-2 ${value.travel_days === days ? "border-yellow-500 bg-yellow-50" : "border-slate-200 bg-slate-50"} ${(locked || (value.available_travel_days && !value.available_travel_days.includes(days))) ? "cursor-default opacity-60" : "cursor-pointer hover:border-yellow-400"}`}>
            <div className="flex items-center gap-2 font-semibold text-slate-900"><input disabled={!!value.available_travel_days && !value.available_travel_days.includes(days)} type="radio" name={`travel-${value.preparation_id}`} checked={value.travel_days === days} onChange={() => { setFailed(null); setPending(days); }} />
            <span>{days === 1 ? t("travel.normal", "Normal travel") : days === 2 ? t("travel.two", "Travel 2 days before the race") : t("travel.three", "Travel 3 days before the race")}</span></div>
            <div className="text-sm text-slate-600">{t("travel.extraRecovery", "Potential additional recovery")}</div>
            <div className="text-sm font-bold text-emerald-700">{days === 1 ? 0 : days === 2 ? value.potential_extra_recovery_two ?? 0 : value.potential_extra_recovery_three ?? 0} pts</div>
            {value.available_travel_days && !value.available_travel_days.includes(days) && <span className="text-xs text-slate-500">{t("travel.optionClosed", "Booking deadline passed")}</span>}
          </label>
        ))}
      </fieldset>
      {value.estimated_travel_fatigue != null && <div className="rounded-md bg-slate-50 px-2 py-1 text-xs">
        <p>{t("travel.estimatedFatigue", "Estimated travel fatigue")}: +{value.estimated_travel_fatigue} pts</p>
        <p className="text-slate-500">{t("travel.estimateNote", "Actual recovery depends on rider fatigue and activity. Early arrival adds accommodation costs.")}</p>
      </div>}
      <dl className="grid grid-cols-2 gap-1 border-t border-slate-200 pt-2 text-xs">
        <dt>{t("travel.departure", "Planned departure")}</dt><dd className="font-semibold text-slate-900">{format(value.departure_game_at)}</dd>
        <dt>{t("travel.lock", "Composition deadline")}</dt><dd>{format(value.composition_lock_game_at)}</dd>
        {value.actual_departure_game_at && <><dt>{t("travel.actual", "Recorded departure")}</dt><dd>{format(value.actual_departure_game_at)}</dd></>}
      </dl>
      {value.travel_days !== 1 && <p className="text-sm">{t("travel.reservation", "Early travel moves the composition deadline forward. Existing resource reservation rules still apply.")}</p>}
      {!value.editable && value.preparation_id && <p className="text-xs text-slate-600">{!value.preparation_id ? t("travel.saveDraftFirst", "Save your Race Plan draft to select travel.") : t("travel.locked", "Travel selection is unavailable.")}</p>}
      {pending !== null && <div role="group" aria-label={t("travel.confirmTitle", "Confirm travel change")} className="rounded-lg border border-yellow-400 bg-yellow-50 p-3 space-y-2">
        <h4 className="font-semibold">{t("travel.confirmTitle", "Confirm travel change")}</h4>
        <p className="text-sm">{pending === 1 ? t("travel.normal", "Normal travel") : pending === 2 ? t("travel.two", "Travel 2 days before the race") : t("travel.three", "Travel 3 days before the race")}</p>
        <p className="text-xs">{t("travel.extraRecovery", "Potential additional recovery")}: {pending === 1 ? 0 : pending === 2 ? value.potential_extra_recovery_two ?? 0 : value.potential_extra_recovery_three ?? 0} pts</p>
        {pending !== 1 && <dl className="grid grid-cols-2 gap-1 text-xs"><dt>{t("travel.departure", "Planned departure")}</dt><dd>{format(proposedDate(pending, false))}</dd><dt>{t("travel.lock", "Composition deadline")}</dt><dd>{format(proposedDate(pending, true))}</dd></dl>}
        <p className="text-xs">{t("travel.confirmNotice", "Early departure moves your composition deadline and adds accommodation costs. Resource availability will be checked before saving.")}</p>
        <div className="flex gap-2"><button type="button" disabled={locked} onClick={() => void save(pending)} className="rounded bg-yellow-500 px-3 py-1 font-semibold disabled:opacity-50">{t("travel.confirm", "Confirm")}</button><button type="button" disabled={busy} onClick={() => {setPending(null);setFailed(null);}} className="rounded border px-3 py-1">{t("travel.cancel", "Cancel")}</button></div>
      </div>}
      {busy && <p role="status">{t("travel.saving", "Saving travel option…")}</p>}
      {failed && <p role="alert">{failed}</p>}
    </section>
  );
}
