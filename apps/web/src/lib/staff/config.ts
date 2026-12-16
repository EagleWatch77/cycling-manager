/**
 * Staff (Personál) V1 — the TESTING configuration, mirrored from the database (`staff_config`, migration 20261202_07). The DATABASE is the authority: every real
 * number the player sees comes from `staff_my_state()`. This mirror exists for the simulation, the tests and documentation, and a test compares it with the migration
 * so the two can never drift apart silently. Every value is BALANCE_PLACEHOLDER (owner brief 2026-12-01): none is final.
 * Bonuses are NOT here on purpose: they are neutral (1.00), server-only, and never reach the client.
 */
import type { LeagueId } from '@/lib/leagues';

export const STAFF_PROFESSIONS = ['coach', 'mechanic', 'physiotherapist', 'sports_director', 'doctor'] as const;
export type StaffProfession = (typeof STAFF_PROFESSIONS)[number];

/** The first league that has the profession (Elite has all). BALANCE_PLACEHOLDER base salary: 100 for everybody until the owner sets real values. */
export const STAFF_PROFESSION_CONFIG: Record<StaffProfession, { minLeague: LeagueId; baseSalary: number }> = {
  coach: { minLeague: 'rookie', baseSalary: 100 },
  mechanic: { minLeague: 'amateur', baseSalary: 100 },
  physiotherapist: { minLeague: 'continental', baseSalary: 100 },
  sports_director: { minLeague: 'continental', baseSalary: 100 },
  doctor: { minLeague: 'pro', baseSalary: 100 },
};

export const STAFF_EXPERIENCE = { weeklyGain: 2, max: 100 } as const;
/** salary = round(base * 2^(experience / exponentDivisor) * periodGrowth^periods); a period = periodWeeks completed weeks after the week 100 % was reached */
export const STAFF_SALARY = { exponentDivisor: 25, periodGrowth: 1.15, periodWeeks: 10, maxPeriods: 2000, cap: Number.MAX_SAFE_INTEGER } as const;
export const STAFF_OFFERS = { perProfession: 3, clubSeasonWeeks: 10, maxByClubSeason: [20, 40, 60, 80, 100] } as const;
/** Experience of a new offer: weighted bands, uniform inside a band; a band cut by the club-season maximum keeps its density. 90-100 % = 1 % of the full distribution. */
export const STAFF_DISTRIBUTION = [
  { min: 1, max: 20, weight: 45 }, { min: 21, max: 40, weight: 27 }, { min: 41, max: 60, weight: 16 },
  { min: 61, max: 80, weight: 8.5 }, { min: 81, max: 89, weight: 2.5 }, { min: 90, max: 100, weight: 1 },
] as const;

const RANK: Record<LeagueId, number> = { rookie: 1, amateur: 2, continental: 3, pro: 4, elite: 5 };
export function staffProfessionUnlocked(profession: StaffProfession, league: LeagueId): boolean {
  return RANK[league] >= RANK[STAFF_PROFESSION_CONFIG[profession].minLeague];
}
export function staffProfessionsOf(league: LeagueId): StaffProfession[] {
  return STAFF_PROFESSIONS.filter((p) => staffProfessionUnlocked(p, league));
}
