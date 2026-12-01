/**
 * Parity helper for supabase/tests/academy_training.test.sh: reads juniors (start state + the state the SQL function academy_train_week produced after
 * N game weeks) and replays them with the TypeScript development core (weeklyTraining of Development V2 with the academy parameters).
 * Usage: npx tsx --tsconfig tsconfig.json src/lib/academy/trainingParity.cli.ts <fixture.json>     Prints: "checked=<n> mismatches=<m>" (+ the first differences).
 * The academy parameters: weekly budget x (1 + academy bonus) x trainer coefficient, basic mode capacity, readiness 100, no Training Center factor.
 */
import { readFileSync } from 'node:fs';
import { DEV_CONFIG, SHAPE_OF_PLAN, type DevRider } from '@/lib/training/development/config';
import { weeklyTraining } from '@/lib/training/development/core';
import { academyTrainingBonus, DEFAULT_TRAINER_COEFFICIENT, TRAINING } from './config';
import type { SkillAttribute } from '@/lib/rider/config';

interface Fx { level: number; trainer: number; weeks: number; seasonLength: number; juniors: { id: string; joined_age: number; shape: string; attrs0: Record<string, number>; aptitude: Record<string, number>; hidden: DevRider['hidden']; attrs_end: Record<string, number> }[] }
const fx = JSON.parse(readFileSync(process.argv[2], 'utf8')) as Fx;
const cfg = { ...DEV_CONFIG, roundCondition: false, weeklyBudget: DEV_CONFIG.weeklyBudget * (1 + academyTrainingBonus(fx.level)) * (fx.trainer ?? DEFAULT_TRAINER_COEFFICIENT) };
const TRAINED = ['climbing', 'hills', 'flat', 'sprint', 'timeTrial', 'endurance', 'acceleration', 'descending', 'bikeHandling', 'cornering', 'packRiding', 'wetHandling', 'roughSurface'];
let checked = 0, mismatches = 0; const shown: string[] = [];
for (const j of fx.juniors) {
  let r: DevRider = { age: j.joined_age, shape: SHAPE_OF_PLAN.indexOf(j.shape as (typeof SHAPE_OF_PLAN)[number]), attrs: { ...j.attrs0 } as Record<SkillAttribute, number>, progress: {}, decline: {}, energy: 100, fatigue: 0, hidden: j.hidden, aptitude: j.aptitude };
  for (let w = 0; w < fx.weeks; w++) {
    r = { ...r, age: j.joined_age + Math.floor(w / fx.seasonLength) };           // the age used by week w (derived from the season of the week)
    r = weeklyTraining(r, { planId: r.shape, mode: 'basic' }, cfg, { readiness: TRAINING.readiness }).rider;
  }
  checked++;
  const diff = TRAINED.filter((k) => r.attrs[k as SkillAttribute] !== j.attrs_end[k]);
  if (diff.length) { mismatches++; if (shown.length < 5) shown.push(`${j.id} ${diff.map((k) => `${k}: ts ${r.attrs[k as SkillAttribute]} sql ${j.attrs_end[k]}`).join(', ')}`); }
}
console.log(`checked=${checked} mismatches=${mismatches}`);
for (const s of shown) console.log(s);
