/** Academy view model: the JSON of public.academy_my_overview() and the error codes of the academy RPCs. Pure, no I/O. */
import type { AcademyKind } from './config';

export interface AcademyOffer {
  id: string; kind: AcademyKind; first_name: string; surname: string; country_iso2: string; country_name: string; age: number; ovr: number;
  status: 'open' | 'accepted' | 'rejected' | 'expired'; created_at: string; valid_until: string;
}
export interface AcademyJunior {
  id: string; kind: AcademyKind; first_name: string; surname: string; country_iso2: string; country_name: string; age: number; ovr: number;
  accepted_at: string; days_in_academy: number;
  /** 0 = nothing revealed, 1 = performance (70 d), 2 = + technique and tactics (140 d), 3 = + development estimate (210 d) */
  reveal_stage: 0 | 1 | 2 | 3;
  /** ONLY the revealed attributes (the server never sends the others) */
  attributes: Record<string, number>;
  ovr_history: { at: string; ovr: number; reason: string }[];
  reveal_at: { performance: string; techniqueTactics: string; development: string };
  development: { potential_stars: number; trainability_band: 'low' | 'medium' | 'high' } | null;
}
export type AcademyOverview =
  | { enabled: false }
  | {
      enabled: true; kind: AcademyKind | null; available: boolean; built_level: number; effective_level: number; training_bonus_pct: number;
      capacity: number; occupied: number; next_offer_at: string; offer: AcademyOffer | null; juniors: AcademyJunior[];
    };

/** Attribute groups as revealed to the player (Performance first, then Technique + Tactics + Experience). */
export const PERFORMANCE_ATTRS = ['climbing', 'hills', 'flat', 'sprint', 'timeTrial', 'endurance', 'acceleration'] as const;
export const TECHNIQUE_ATTRS = ['descending', 'bikeHandling', 'cornering', 'packRiding', 'wetHandling', 'roughSurface'] as const;
export const TACTICS_ATTRS = ['positioning', 'attackTiming', 'reaction', 'energyManagement', 'breakawaySkill'] as const;

export type AcademyErrorCode =
  | 'academy_disabled' | 'academy_not_available_in_league' | 'academy_full' | 'offer_not_found' | 'offer_not_open' | 'offer_expired'
  | 'junior_not_found' | 'not_authenticated' | 'academy_not_founded' | 'academy_not_available' | 'unknown';
const CODES: AcademyErrorCode[] = ['academy_disabled', 'academy_not_available_in_league', 'academy_not_founded', 'academy_not_available', 'academy_full', 'offer_not_found', 'offer_not_open', 'offer_expired', 'junior_not_found', 'not_authenticated'];
/** Maps a Postgres error message to a stable code (the UI shows an i18n text per code, never the raw database message). */
export function academyErrorCode(message: string | null | undefined): AcademyErrorCode {
  const m = message ?? '';
  return CODES.find((c) => m.includes(c)) ?? 'unknown';
}

/** Junior races (stage 5): the JSON of public.academy_my_races(). Only public data: no attributes, no scores - the database sends PLACES only. */
export interface AcademyRaceStage { n: number; difficulty: 'flat' | 'hilly' | 'mountain' | 'classics'; position: number | null }
export interface AcademyRaceResult {
  junior_id: string; first_name: string; last_name: string; kind: AcademyKind; season_id: string; tour_id: string; game_week: number;
  status: 'finished' | 'dnf' | 'dns'; experience_gained: number; ovr_at_race: number | null;
  /** true when every entry of the Tour (same season and category) is processed: only then the places are shown and they never change again */
  final: boolean; pending: number;
  /** overall place and number of starters of the Tour, season and category (null until `final`) */
  position: number | null; participants: number | null;
  stages: AcademyRaceStage[];
}
export interface AcademyUpcomingTour { tour_id: string; week_number: number; starts_at: string; juniors: number }
export type AcademyRaces = { enabled: false } | { enabled: true; upcoming: AcademyUpcomingTour[]; results: AcademyRaceResult[] };

/** Stage 6: the JSON of public.academy_my_departures(): when each junior must leave, the planned successor and the juniors waiting for the (future) transfer market. */
export interface AcademyJuniorDeparture {
  junior_id: string; is_successor: boolean; leaves_at: string; leaves_age: number; leaves_at_as_successor: string;
  /** older than the age limit of his category: allowed only as the planned successor, no longer races */
  over_category_limit: boolean;
}
export interface AcademyDepartedJunior {
  junior_id: string; first_name: string; last_name: string; country_iso2: string; country_name: string; kind: AcademyKind;
  age: number; ovr: number; left_at: string; reason: 'age' | 'released' | null; market_state: 'awaiting_market';
}
export type AcademyDepartures =
  | { enabled: false }
  | { enabled: true; successor_id: string | null; juniors: AcademyJuniorDeparture[]; departed: AcademyDepartedJunior[] };

/** The individual state of the manager (public.academy_my_state()): what the shell needs to show the switcher, the unlock window and the founding card. */
export type AcademyTeam = 'main' | 'academy';
export interface AcademyState {
  enabled: boolean; kind: AcademyKind | null; founded: boolean;
  /** the league has an academy and the manager has not founded it yet */
  can_found: boolean;
  /** can found AND has not pressed "Možno neskôr" yet: the one-time window */
  prompt_pending: boolean;
  /** the switcher is visible and the /academy pages open */
  accessible: boolean; active_juniors: number; league_cap: number; last_team: AcademyTeam;
}
export const NO_ACADEMY_STATE: AcademyState = { enabled: false, kind: null, founded: false, can_found: false, prompt_pending: false, accessible: false, active_juniors: 0, league_cap: 3, last_team: 'main' };
