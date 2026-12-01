import 'server-only';
import { cookies } from 'next/headers';
import { createClient } from '@/lib/supabase/server';
import { DEV_ACADEMY_SCENES } from './demo';
import { academyErrorCode, NO_ACADEMY_STATE, type AcademyState, type AcademyTeam, type AcademyErrorCode, type AcademyOverview, type AcademyRaces, type AcademyDepartures } from './model';

/**
 * Server-side access to the youth academy. EVERY rule lives in the database (security definer RPCs reading auth.uid()); this file only calls them.
 * The client never receives hidden values: the overview JSON contains only what the real-day reveal allows.
 */
export type AcademyActionResult = { ok: true } | { ok: false; code: AcademyErrorCode };

/** Feature flag for the navigation (any error = OFF). */
export async function getAcademyEnabled(): Promise<boolean> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc('academy_enabled');
  return !error && data === true;
}

/** Individual state of the manager in ONE call (flag + founded + league + juniors + last team). Any error = everything hidden: the main team always works. */
export async function loadAcademyState(): Promise<AcademyState> {
  if (process.env.NODE_ENV !== 'production') {       // design check without a database; the production build never reads this
    const scene = (await cookies()).get('dev_academy_scene')?.value;
    if (scene && DEV_ACADEMY_SCENES[scene]) return DEV_ACADEMY_SCENES[scene];
  }
  const supabase = await createClient();
  const { data, error } = await supabase.rpc('academy_my_state');
  if (error || !data) { if (error) console.error(`[academy] state failed: code=${error.code} message=${error.message}`); return NO_ACADEMY_STATE; }
  return { ...NO_ACADEMY_STATE, ...(data as Partial<AcademyState>) };
}

/** Overview for the page. While the academy is open for the manager the weekly offer is created first (idempotent, one per week). */
export async function loadAcademy(): Promise<AcademyOverview> {
  const supabase = await createClient();
  // trains what is due BEFORE anything is shown (idempotent; the database refuses while the academy is off)
  await supabase.rpc('academy_process_my_training');
  const first = await supabase.rpc('academy_my_overview');
  if (first.error || !first.data) {
    if (first.error) console.error(`[academy] overview failed: code=${first.error.code} message=${first.error.message}`);
    return { enabled: false };
  }
  const o = first.data as AcademyOverview;
  if (!o.enabled || !o.available) return o;
  if (!(await loadAcademyState()).founded) return o;                       // candidates only after founding
  const claim = await supabase.rpc('academy_claim_weekly_offer');
  if (claim.error) { console.error(`[academy] claim failed: ${claim.error.message}`); return o; }
  const second = await supabase.rpc('academy_my_overview');
  return (second.data as AcademyOverview | null) ?? o;
}

/** Tours of the juniors: upcoming starts and results. Any error = no races section (the rest of the page still works). */
export async function loadAcademyRaces(): Promise<AcademyRaces> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc('academy_my_races');
  if (error || !data) { if (error) console.error(`[academy] races failed: code=${error.code} message=${error.message}`); return { enabled: false }; }
  return data as AcademyRaces;
}

/** When the juniors must leave, the planned successor and the departed juniors. Any error = the page still works without this information. */
export async function loadAcademyDepartures(): Promise<AcademyDepartures> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc('academy_my_departures');
  if (error || !data) { if (error) console.error(`[academy] departures failed: code=${error.code} message=${error.message}`); return { enabled: false }; }
  return data as AcademyDepartures;
}

async function call(fn: string, args: Record<string, string>): Promise<AcademyActionResult> {
  const supabase = await createClient();
  const { error } = await supabase.rpc(fn, args);
  if (error) { console.error(`[academy] ${fn} failed: ${error.message}`); return { ok: false, code: academyErrorCode(error.message) }; }
  return { ok: true };
}
export const acceptOffer = (offerId: string) => call('academy_accept_offer', { p_offer_id: offerId });
export const rejectOffer = (offerId: string) => call('academy_reject_offer', { p_offer_id: offerId });
export const setSuccessor = (riderId: string) => call('academy_set_successor', { p_rider_id: riderId });
export const clearSuccessor = () => call('academy_clear_successor', {});
export const releaseJunior = (riderId: string) => call('academy_release_junior', { p_rider_id: riderId });
export const foundAcademy = () => call('academy_found', {});
export const dismissAcademyPrompt = () => call('academy_dismiss_prompt', {});
export const setLastTeam = (team: AcademyTeam) => call('academy_set_team', { p_team: team });
