/**
 * Zázemie 1–15 — pure cap math (league cap vs. Team Center-derived cap, "always the lowest of the relevant limits").
 * The actual security boundary is the DB (public.upgrade_facility(), migration 20261130_01) — this only verifies the same
 * arithmetic the UI shows matches what that function enforces (the SQL side is tested by supabase/tests/facility_scale_15.test.sh).
 * Run with: npx tsx src/lib/facilities/capMath.test.ts
 */
import { computeFacilityCaps, effectiveFacilityLevel } from './capMath';
import { effectLevelOf, type FacilityLevel } from './config';
import { maxFacilityLevel } from '@/lib/leagues';

let pass = 0, fail = 0;
function check(name: string, cond: boolean, detail = '') {
  if (cond) { pass++; console.log(`  PASS  ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}  ${detail}`); }
}
const L = (n: number) => n as FacilityLevel;

// 0. League caps exactly as approved: Rookie 3, Amateur 6, Continental 9, Pro 12, Elite 15.
check('rookie cap = 3', maxFacilityLevel('rookie') === 3);
check('amateur cap = 6', maxFacilityLevel('amateur') === 6);
check('continental cap = 9', maxFacilityLevel('continental') === 9);
check('pro cap = 12', maxFacilityLevel('pro') === 12);
check('elite cap = 15', maxFacilityLevel('elite') === 15);

// 1. Team Center rule is +3 (owner O-A3): the other buildings may be at most Team Center + 3, never above the league cap.
{
  const caps = computeFacilityCaps(L(6), L(1));
  check('league cap 6 + TC 1: training cap = min(6, 1+3) = 4', caps.training === 4, `${caps.training}`);
  check('league cap 6 + TC 1: teamCenter cap = league cap (6)', caps.teamCenter === 6);
}
{
  const caps = computeFacilityCaps(L(12), L(1));
  check('Pro + TC 1: training cap is Team-Center-bound at 4, not 12', caps.training === 4, `${caps.training}`);
  check('Pro + TC 1: teamCenter itself can still reach 12', caps.teamCenter === 12);
}
{
  const caps = computeFacilityCaps(L(12), L(9));
  check('Pro + TC 9: training cap = min(12, 12) = 12', caps.training === 12, `${caps.training}`);
}
{
  const caps = computeFacilityCaps(L(15), L(1)); // admin override already resolved to leagueCap = 15 by the caller
  check('admin override never bypasses the Team Center rule for other buildings', caps.training === 4, `${caps.training}`);
}
{
  const caps = computeFacilityCaps(L(15), L(15));
  check('TC 15 -> other buildings capped at 15, not 18', caps.training === 15, `${caps.training}`);
}

// 2. The academy is limited by the league cap ONLY (no Team Center rule).
{
  const caps = computeFacilityCaps(L(9), L(1));
  check('academy cap = league cap even with Team Center 1', caps.academy === 9 && caps.training === 4);
}

// 3. Rookie cap 3: a new manager (level 1) can still reach 3 once upgrades open; Team Center + 3 never binds below it.
{
  const caps = computeFacilityCaps(L(maxFacilityLevel('rookie')), L(1));
  check('Rookie: training cap = 3', caps.training === 3, `${caps.training}`);
  check('Rookie: teamCenter cap = 3', caps.teamCenter === 3);
}

// 4. stored vs effective: building 9 in Continental, then relegated to Amateur (cap 6) or Rookie (cap 3): nothing is erased, only the effect is clamped.
{
  const stored = L(9);
  const amateurCap = computeFacilityCaps(L(maxFacilityLevel('amateur')), L(15)).training;
  const rookieCap = computeFacilityCaps(L(maxFacilityLevel('rookie')), L(15)).training;
  check('in Amateur, stored 9 is clamped to the cap (6)', effectiveFacilityLevel(stored, amateurCap) === 6);
  check('relegated to Rookie, the SAME stored 9 is effectively 3', effectiveFacilityLevel(stored, rookieCap) === 3);
  check('back in Continental the effect returns to 9 with nothing to re-buy', effectiveFacilityLevel(stored, computeFacilityCaps(L(9), L(15)).training) === 9);
}
check('normal case: effective === stored when within the cap', effectiveFacilityLevel(L(2), L(12)) === 2);

// 5. Existing effects are NOT multiplied (owner O-A1): the migrated levels 3/6/9/12/15 map to the old steps 1..5, levels in between stay on the lower step.
check('effect steps of the migrated levels', [3, 6, 9, 12, 15].map(effectLevelOf).join() === '1,2,3,4,5');
check('levels in between stay on the lower step', [1, 2, 4, 5, 7, 8, 10, 11, 13, 14].map(effectLevelOf).join() === '1,1,1,1,2,2,3,3,4,4');

console.log(`\n  ${pass}/${pass + fail} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
