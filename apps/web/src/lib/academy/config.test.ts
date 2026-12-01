/**
 * Parity: lib/academy/config.ts  <->  the rows of public.academy_config in supabase/migrations/20261130_02_academy_foundation.sql.
 * Run: npx tsx --tsconfig tsconfig.json src/lib/academy/config.test.ts   (from apps/web)
 */
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { SEGMENT_SKILL_WEIGHTS } from '../../../../../packages/race-engine/src/config/segmentSkills';
import { TOURS } from '@/data/tours';
import { EXPERIENCE_PER_TOUR, JUNIOR_RACE, ACADEMY_CAPACITY, AGE_WINDOWS, MAX_AGE, SUCCESSOR_EXTRA_YEARS, ACADEMY_TRAINING_BONUS, APTITUDE, CANDIDATE_VALID_DAYS, DEFAULT_TRAINER_COEFFICIENT, GENERATOR_CONFIG, POTENTIAL_BANDS, REVEAL_DAYS, TRAINING, academyTrainingBonus } from './config';

let pass = 0, fail = 0;
const ok = (n: string) => { pass++; console.log(`  PASS  ${n}`); };
const bad = (n: string, d: string) => { fail++; console.log(`  FAIL  ${n}  (${d})`); };
const eq = (n: string, a: unknown, b: unknown) => (JSON.stringify(a) === JSON.stringify(b) ? ok(n) : bad(n, `${JSON.stringify(a)} != ${JSON.stringify(b)}`));

const sql = readFileSync(resolve(process.cwd(), '../../supabase/migrations/20261130_02_academy_foundation.sql'), 'utf8');
function row(key: string): unknown {
  const m = sql.match(new RegExp(`\\('${key}',\\s*'([\\s\\S]*?)',\\s*'[^']*'\\)`));
  if (!m) throw new Error(`config row ${key} not found in the migration`);
  return JSON.parse(m[1]);
}
const sortObj = (o: unknown): unknown => Array.isArray(o) ? o.map(sortObj) : o && typeof o === 'object' ? Object.fromEntries(Object.entries(o as object).sort(([a], [b]) => a.localeCompare(b)).map(([k, v]) => [k, sortObj(v)])) : o;
const same = (n: string, a: unknown, b: unknown) => eq(n, sortObj(a), sortObj(b));

eq('capacity', row('capacity'), ACADEMY_CAPACITY);
same('max age', row('max_age'), MAX_AGE);
eq('successor extra years', row('successor_extra_years'), SUCCESSOR_EXTRA_YEARS);
eq('offer validity days', row('offer_valid_days'), CANDIDATE_VALID_DAYS);
const win = (k: 'u19' | 'u23') => AGE_WINDOWS[k].map((w) => ({ age: w.age, min: w.ovrMin, max: w.ovrMax, share: Math.round(w.probability * 100) }));
same('age windows U19 + U23', row('age_windows'), { u19: win('u19'), u23: win('u23') });
same('potential bands (6 bands incl. the 5-star split)', row('potential_bands'), POTENTIAL_BANDS.map((b) => ({ min: b.min, max: b.max, share: b.share })));
eq('training bonus table (percent)', row('training_bonus_pct'), ACADEMY_TRAINING_BONUS.map((x) => Math.round(x * 100)));
same('training constants', row('training'), { perSeason: TRAINING.perSeason, capacity: TRAINING.capacity, readiness: TRAINING.readiness, trainerCoefficient: DEFAULT_TRAINER_COEFFICIENT });
same('reveal days', row('reveal_days'), REVEAL_DAYS);
const g = GENERATOR_CONFIG as Record<string, unknown>;
const sqlG = row('generator') as Record<string, unknown>;
for (const k of Object.keys(sqlG)) eq(`generator.${k}`, sqlG[k], g[k]);
const sqlA = row('aptitude') as Record<string, unknown>;
for (const k of Object.keys(sqlA)) eq(`aptitude.${k}`, sqlA[k], (APTITUDE as Record<string, unknown>)[k]);
const sql4 = readFileSync(resolve(process.cwd(), '../../supabase/migrations/20261130_04_academy_junior_races.sql'), 'utf8');
const m4 = sql4.match(/\('experience_per_tour',\s*'([\s\S]*?)',\s*'[^']*'\)/);
same('experience per Tour (migration 04) = EXPERIENCE_PER_TOUR', m4 ? JSON.parse(m4[1]) : null, EXPERIENCE_PER_TOUR);
function row4(key: string): unknown {
  const m = sql4.match(new RegExp(`\\('${key}',\\s*'([\\s\\S]*?)',\\s*'[^']*'\\)`));
  if (!m) throw new Error(`config row ${key} not found in migration 04`);
  return JSON.parse(m[1]);
}
same('race weights (migration 04) = SEGMENT_SKILL_WEIGHTS of the race engine (flat, hilly, mountain, classics)', row4('race_weights'),
  Object.fromEntries((['flat', 'hilly', 'mountain', 'classics'] as const).map((k) => [k, (SEGMENT_SKILL_WEIGHTS as Record<string, { weights: object }>)[k.toUpperCase()].weights])));
for (const k of ['flat', 'hilly', 'mountain', 'classics']) eq(`weights of ${k} sum to 100`, Object.values((row4('race_weights') as Record<string, Record<string, number>>)[k]).reduce((a, b) => a + b, 0), 100);
same('stage profiles (migration 04) = masterStages of data/tours.ts', row4('tour_stage_profiles'), Object.fromEntries(TOURS.map((t) => [t.id, t.masterStages.map((s) => s.difficulty)])));
eq('noise amplitude', (row4('race_noise') as { amplitude: number }).amplitude, JUNIOR_RACE.noiseAmplitude);
eq('finalize batch', (row4('finalize_batch') as { managers: number }).managers, JUNIOR_RACE.finalizeBatchManagers);
eq('bonus at effective level 7 = 12 %', academyTrainingBonus(7), 0.12);
eq('bonus at level 1 = 0 %, level 15 = 20 %', [academyTrainingBonus(1), academyTrainingBonus(15)], [0, 0.2]);
eq('potential shares sum to 100', Math.round(POTENTIAL_BANDS.reduce((s, b) => s + b.share, 0) * 10) / 10, 100);
for (const k of ['u19', 'u23'] as const) eq(`${k} probabilities sum to 1`, Math.round(AGE_WINDOWS[k].reduce((s, w) => s + w.probability, 0) * 1000) / 1000, 1);

console.log(`\nPASS: ${pass}  FAIL: ${fail}`);
process.exit(fail ? 1 : 0);
