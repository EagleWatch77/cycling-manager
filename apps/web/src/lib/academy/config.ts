/**
 * Mládežnícka akadémia — the ONE central configuration (pure TypeScript, no I/O).
 * Mirrored by the database table public.academy_config (supabase/migrations/20261130_02_academy_foundation.sql); a parity test
 * (supabase/tests/academy_foundation.test.sh) compares both, so a balance change is made in ONE reviewed place per side.
 *
 * Source of every number: the owner's brief of 2026-11-30 ("Implementácia mládežníckej akadémie") and simulation 2 (docs/AKADEMIA_SIMULACIA_V2.md).
 * TESTING values (not final production balance): age windows and probabilities, potential bands, trainer coefficients, experience per Tour,
 * the academy bonus table. Nothing here is a price: no finance value exists in this file on purpose.
 */
import type { LeagueId } from '@/lib/leagues';
import { POTENTIAL_BANDS as RIDER_POTENTIAL_BANDS } from '@/lib/rider/config';
import { LAUNCH_MARKET_CONFIG } from '@/lib/training/development/launchMarket';
import { APTITUDE_CONFIG } from '@/lib/training/development/aptitude';

export type AcademyKind = 'u19' | 'u23';

/** Active juniors per manager — the same on every level and in every league. */
export const ACADEMY_CAPACITY = 3;

/** One academy per manager, its type follows the CURRENT league (Rookie: none). Existing juniors keep their own category. */
export const ACADEMY_KIND_BY_LEAGUE: Record<LeagueId, AcademyKind | null> = {
  rookie: null, amateur: 'u23', continental: 'u19', pro: 'u19', elite: 'u19',
};

/** Candidate offer: valid 7 days, one per Sunday 00:00 Europe/Bratislava (the sponsor update boundary). Never accumulates. */
export const CANDIDATE_VALID_DAYS = 7;

export interface AgeWindow { age: number; ovrMin: number; ovrMax: number; probability: number }

/** TESTING initial OVR by entry age (brief section 6). Probabilities of each category sum to 1. */
export const AGE_WINDOWS: Record<AcademyKind, readonly AgeWindow[]> = {
  u19: [
    { age: 17, ovrMin: 40, ovrMax: 50, probability: 0.5 },
    { age: 18, ovrMin: 47, ovrMax: 57, probability: 0.3 },
    { age: 19, ovrMin: 54, ovrMax: 64, probability: 0.2 },
  ],
  u23: [
    { age: 19, ovrMin: 45, ovrMax: 55, probability: 0.30 },
    { age: 20, ovrMin: 47, ovrMax: 57, probability: 0.25 },
    { age: 21, ovrMin: 49, ovrMax: 59, probability: 0.20 },
    { age: 22, ovrMin: 51, ovrMax: 61, probability: 0.15 },
    { age: 23, ovrMin: 53, ovrMax: 63, probability: 0.10 },
  ],
};

/** The oldest age the category may contain; a junior leaves when the season ends in which he has this age (U19 -> turns 20, U23 -> turns 24). */
export const MAX_AGE: Record<AcademyKind, number> = { u19: 19, u23: 23 };
/** A designated successor may stay one year longer (brief section 15); he no longer races. */
export const SUCCESSOR_EXTRA_YEARS = 1;

/** Potential bands: the EXISTING approved bands of the rider system (same for U19 and U23, independent of the academy level). 5 stars = 88..94 + 95..100 (1.2 % + 0.3 %). */
export const POTENTIAL_BANDS = RIDER_POTENTIAL_BANDS;

/** Training of a junior: automatic, every game week (race weeks too), basic capacity 75 %, readiness fixed 100 (no energy/fatigue). */
export const TRAINING = {
  perSeason: 10,
  capacity: 0.75,
  readiness: 100,
  /** The Training Center does NOT apply to juniors (it is for the main rider only; the effects must never multiply). */
  trainingCenterBonus: 0,
} as const;

/** Training bonus of the academy by EFFECTIVE level 1..15 (brief section 9). It scales the weekly training progress, not attributes or OVR. */
export const ACADEMY_TRAINING_BONUS: readonly number[] = [
  0, 0.02, 0.04, 0.06, 0.08, 0.10, 0.12, 0.13, 0.14, 0.15, 0.16, 0.17, 0.18, 0.19, 0.20,
];
export function academyTrainingBonus(effectiveLevel: number): number {
  const i = Math.min(15, Math.max(1, Math.floor(effectiveLevel))) - 1;
  return ACADEMY_TRAINING_BONUS[i];
}

/** TESTING trainer coefficients (brief section 10). Production default until a staff system exists: average = 1.00 (owner O-A8). */
export const TRAINER_COEFFICIENT = { weak: 0.85, average: 1.0, excellent: 1.2 } as const;
export const DEFAULT_TRAINER_COEFFICIENT = TRAINER_COEFFICIENT.average;

/** Reveal by REAL time in the academy: 70 / 140 / 210 days (owner 2026-11-30), not by crossed game-week boundaries. */
export const REVEAL_DAYS = { performance: 70, techniqueTactics: 140, development: 210 } as const;
export type RevealGroup = keyof typeof REVEAL_DAYS;

/** Experience from junior Tours (TESTING). Added to the attribute "experience", never above the attribute limit, once per Tour. */
export const EXPERIENCE_PER_TOUR = { finished: 2, dnf: 1, dns: 0 } as const;

/**
 * Junior Tour results (TESTING). Stage score = BaseSegmentSkill of the race engine for the stage profile + uniform(-1, 1) * noiseAmplitude, the noise fixed per
 * (entry, stage); overall = sum of the stage scores. The weights and the stage profiles are copies parity-tested against the engine and data/tours.ts.
 */
export const JUNIOR_RACE = { noiseAmplitude: 4, finalizeBatchManagers: 20 } as const;

/** Candidate generator: the SAME configuration as the launch market (launchMarket.ts) and the aptitude profile; the SQL generator reads the copy in academy_config. */
export const GENERATOR_CONFIG = LAUNCH_MARKET_CONFIG;
export const APTITUDE = APTITUDE_CONFIG;
