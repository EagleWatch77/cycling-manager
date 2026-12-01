/** Clearly labelled SAMPLE data for the design check (?demo=1 / ?demo=2, development builds only). Fictional names, no database. */
import type { AcademyDepartures, AcademyJunior, AcademyOverview, AcademyRaces } from './model';

const day = 86_400_000;
const perf = { climbing: 52, hills: 49, flat: 47, sprint: 38, timeTrial: 45, endurance: 51, acceleration: 44 };
const tt = { descending: 41, bikeHandling: 39, cornering: 40, packRiding: 36, wetHandling: 35, roughSurface: 34, positioning: 33, attackTiming: 30, reaction: 32, energyManagement: 29, breakawaySkill: 28, experience: 9 };

function junior(now: Date, o: { id: string; first: string; sur: string; iso: string; country: string; age: number; ovr: number; days: number; stage: 0 | 1 | 2 | 3; hist: number[] }): AcademyJunior {
  const joined = now.getTime() - o.days * day;
  const at = (d: number) => new Date(joined + d * day).toISOString();
  return {
    id: o.id, kind: 'u19', first_name: o.first, surname: o.sur, country_iso2: o.iso, country_name: o.country, age: o.age, ovr: o.ovr,
    accepted_at: at(0), days_in_academy: o.days, reveal_stage: o.stage,
    attributes: { ...(o.stage >= 1 ? perf : {}), ...(o.stage >= 2 ? tt : {}) },
    ovr_history: o.hist.map((ovr, i) => ({ at: at(i * 7), ovr, reason: i === 0 ? 'joined' : 'training' })),
    reveal_at: { performance: at(70), techniqueTactics: at(140), development: at(210) },
    development: o.stage >= 3 ? { potential_stars: 3, trainability_band: 'medium' } : null,
  };
}

export function demoAcademy(now: Date, variant: 1 | 2 | 3 | 4 = 1): AcademyOverview {
  const juniors = [
    junior(now, { id: 'demo-1', first: 'Matej', sur: 'Hronec', iso: 'SK', country: 'Slovakia', age: 17, ovr: 47, days: 12, stage: 0, hist: [45, 46, 47] }),
    junior(now, { id: 'demo-2', first: 'Luca', sur: 'Moretti', iso: 'IT', country: 'Italy', age: 18, ovr: 58, days: 150, stage: 2, hist: [52, 53, 54, 55, 55, 56, 57, 57, 58, 58, 58, 58] }),
    ...(variant >= 2 ? [junior(now, { id: 'demo-3', first: 'Jonas', sur: 'Keller', iso: 'DE', country: 'Germany', age: 19, ovr: 66, days: 230, stage: 3, hist: [56, 58, 60, 62, 63, 64, 65, 66, 66, 66] })] : []),
  ];
  const nextSunday = new Date(now.getTime() + 3 * day);
  if (variant === 4) {   // Amateur: U23 academy of level 5 (league cap 6)
    const u23 = juniors.slice(0, 2).map((j, i) => ({ ...j, kind: 'u23' as const, age: 20 + i, ovr: j.ovr + 6 }));
    return {
      enabled: true, kind: 'u23', available: true, built_level: 5, effective_level: 5, training_bonus_pct: 9, capacity: 3, occupied: u23.length, next_offer_at: nextSunday.toISOString(),
      offer: { id: 'demo-offer', kind: 'u23', first_name: 'Marek', surname: 'Hudák', country_iso2: 'SK', country_name: 'Slovakia', age: 21, ovr: 55, status: 'open', created_at: now.toISOString(), valid_until: nextSunday.toISOString() },
      juniors: u23,
    };
  }
  if (variant === 3) {   // relegated to Rookie: the academy is closed, the existing juniors stay
    return { enabled: true, kind: null, available: false, built_level: 9, effective_level: 3, training_bonus_pct: 4, capacity: 3, occupied: juniors.length, next_offer_at: nextSunday.toISOString(), offer: null, juniors };
  }
  return {
    enabled: true, kind: 'u19', available: true, built_level: 9, effective_level: 9, training_bonus_pct: 14, capacity: 3, occupied: juniors.length, next_offer_at: nextSunday.toISOString(),
    offer: { id: 'demo-offer', kind: 'u19', first_name: 'Tomáš', surname: 'Varga', country_iso2: 'CZ', country_name: 'Czechia', age: 18, ovr: 52, status: 'open', created_at: now.toISOString(), valid_until: nextSunday.toISOString() },
    juniors,
  };
}

/** Sample Tour results for the design check (fictional, matches the demo juniors): one final Tour, one Tour still waiting for other starters. */
export function demoRaces(now: Date): AcademyRaces {
  const day = 86_400_000;
  const stages = (pos: number[]) => (['flat', 'hilly', 'mountain', 'mountain', 'mountain'] as const).map((difficulty, i) => ({ n: i + 1, difficulty, position: pos[i] }));
  return {
    enabled: true,
    upcoming: [{ tour_id: 'coastal-tour', week_number: 6, starts_at: new Date(now.getTime() + 6 * day).toISOString(), juniors: 2 }],
    results: [
      { junior_id: 'demo-2', first_name: 'Luca', last_name: 'Moretti', kind: 'u19', season_id: 'season-2', tour_id: 'danube-tour', game_week: 13, status: 'finished', experience_gained: 2, ovr_at_race: 58, final: false, pending: 3, position: null, participants: null, stages: stages([0, 0, 0, 0, 0].map(() => null as unknown as number)).map((s) => ({ ...s, position: null })) },
      { junior_id: 'demo-2', first_name: 'Luca', last_name: 'Moretti', kind: 'u19', season_id: 'season-2', tour_id: 'highlands-tour', game_week: 11, status: 'finished', experience_gained: 2, ovr_at_race: 56, final: true, pending: 0, position: 2, participants: 5, stages: stages([3, 2, 1, 2, 2]) },
    ],
  };
}

/** Sample departure data: the planned successor, a departed junior waiting for the market. */
export function demoDepartures(now: Date, variant: 1 | 2 | 3 = 1): AcademyDepartures {
  const d = demoAcademy(now, variant);
  if (!d.enabled) return { enabled: false };
  const year = 365 * 86_400_000;
  return {
    enabled: true, successor_id: variant >= 2 ? 'demo-3' : null,
    juniors: d.juniors.map((j) => ({
      junior_id: j.id, is_successor: variant >= 2 && j.id === 'demo-3', leaves_age: j.age >= 19 ? 21 : 20,
      leaves_at: new Date(now.getTime() + (j.age >= 19 ? 40 : 110) * 86_400_000).toISOString(), leaves_at_as_successor: new Date(now.getTime() + (j.age >= 19 ? 40 : 110) * 86_400_000 + year).toISOString(),
      over_category_limit: j.age >= 19 && variant >= 2 && j.id === 'demo-3',
    })),
    departed: [{ junior_id: 'demo-x', first_name: 'Adam', last_name: 'Kováč', country_iso2: 'SK', country_name: 'Slovakia', kind: 'u19', age: 20, ovr: 61, left_at: new Date(now.getTime() - 20 * 86_400_000).toISOString(), reason: 'age', market_state: 'awaiting_market' }],
  };
}

/** Development-only scenes of the manager's academy state (cookie `dev_academy_scene`, never read in production): for the design check without a database. */
const base = { enabled: true, founded: false, can_found: false, prompt_pending: false, accessible: false, active_juniors: 0, league_cap: 3, last_team: 'main' as const };
export const DEV_ACADEMY_SCENES: Record<string, import('./model').AcademyState> = {
  rookie: { ...base, kind: null },
  prompt: { ...base, kind: 'u23', can_found: true, prompt_pending: true, league_cap: 6 },
  later: { ...base, kind: 'u23', can_found: true, league_cap: 6 },
  amateur: { ...base, kind: 'u23', founded: true, accessible: true, league_cap: 6 },
  continental: { ...base, kind: 'u19', founded: true, accessible: true, league_cap: 9 },
  relegated: { ...base, kind: null, founded: true, accessible: true, active_juniors: 2, league_cap: 3 },
};
