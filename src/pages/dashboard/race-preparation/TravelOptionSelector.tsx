import { useState } from "react";

export type RaceTravelOption = {
  enabled: boolean;
  preparation_id: string | null;
  travel_days: 1 | 2 | 3;
  departure_game_at: string | null;
  actual_departure_game_at: string | null;
  composition_lock_game_at: string | null;
  editable: boolean;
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
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  if (!value?.enabled) return null;
  const locked = disabled || busy || !value.editable;
  const format = (date: string | null) => date ? date.replace("T", " ").slice(0, 16) : "—";
  async function save(days: 1 | 2 | 3) {
    if (locked || days === value?.travel_days) return;
    setBusy(true);
    setFailed(false);
    try { await onSave(days); }
    catch { setFailed(true); }
    finally { setBusy(false); }
  }
  return (
    <section className="rounded-lg border border-slate-200 p-4 space-y-3">
      <h3 className="font-semibold">{t("travel.title", "Travel preparation")}</h3>
      <fieldset disabled={locked} className="space-y-2">
        <legend className="sr-only">{t("travel.title", "Travel preparation")}</legend>
        {([1, 2, 3] as const).map(days => (
          <label key={days} className="flex items-center gap-2">
            <input type="radio" name={`travel-${value.preparation_id}`} checked={value.travel_days === days} onChange={() => void save(days)} />
            <span>{days === 1 ? t("travel.normal", "Normal travel") : days === 2 ? t("travel.two", "Travel 2 days before the race") : t("travel.three", "Travel 3 days before the race")}</span>
          </label>
        ))}
      </fieldset>
      {value.estimated_travel_fatigue != null && <div className="text-sm space-y-1">
        <p>{t("travel.estimatedFatigue", "Estimated travel fatigue")}: +{value.estimated_travel_fatigue}</p>
        <p>{t("travel.extraRecovery", "Potential additional recovery")}: {value.travel_days === 1 ? 0 : value.travel_days === 2 ? value.potential_extra_recovery_two ?? 0 : value.potential_extra_recovery_three ?? 0}</p>
        <p className="text-slate-500">{t("travel.estimateNote", "Actual recovery depends on rider fatigue and activity. Early arrival adds accommodation costs.")}</p>
      </div>}
      <dl className="grid grid-cols-2 gap-2 text-sm">
        <dt>{t("travel.departure", "Planned departure")}</dt><dd>{format(value.departure_game_at)}</dd>
        <dt>{t("travel.lock", "Composition deadline")}</dt><dd>{format(value.composition_lock_game_at)}</dd>
        {value.actual_departure_game_at && <><dt>{t("travel.actual", "Recorded departure")}</dt><dd>{format(value.actual_departure_game_at)}</dd></>}
      </dl>
      {value.travel_days !== 1 && <p className="text-sm">{t("travel.reservation", "Early travel moves the composition deadline forward. Existing resource reservation rules still apply.")}</p>}
      {!value.editable && <p className="text-sm">{t("travel.locked", "Travel selection is unavailable.")}</p>}
      {busy && <p role="status">{t("travel.saving", "Saving travel option…")}</p>}
      {failed && <p role="alert">{t("travel.error", "Travel option could not be saved. Please refresh and try again.")}</p>}
    </section>
  );
}
