import { supabase } from "../../../lib/supabase";
import type { RaceTravelOption } from "./TravelOptionSelector";

export async function loadRaceTravelOption(raceId: string, clubId: string): Promise<RaceTravelOption | null> {
  const { data, error } = await supabase.rpc("get_race_travel_option_v1", { p_race_id: raceId, p_club_id: clubId });
  if (error) {
    // Older deployments and unauthorized viewers must retain the existing Race Plan.
    if (["PGRST202", "42883", "42501"].includes(error.code)) return null;
    throw error;
  }
  return data as RaceTravelOption | null;
}

export async function saveRaceTravelOption(raceId: string, clubId: string, days: 1 | 2 | 3): Promise<RaceTravelOption> {
  const { data, error } = await supabase.functions.invoke("race-travel-option", {
    body: { race_id: raceId, club_id: clubId, travel_days: days },
  });
  if (error || !data || data.error) throw error ?? new Error("Travel selection rejected");
  return data as RaceTravelOption;
}
