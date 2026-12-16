/**
 * Staff formulas (TypeScript mirror) against the numbers of the owner brief, the boundary cases and the migration itself (no drift between the two).
 * Run: npx tsx --tsconfig tsconfig.json src/lib/staff/formulas.test.ts   (from apps/web)
 */
import { readFileSync } from 'node:fs';
import { STAFF_DISTRIBUTION, STAFF_EXPERIENCE, STAFF_OFFERS, STAFF_PROFESSION_CONFIG, STAFF_PROFESSIONS, STAFF_SALARY, staffProfessionsOf, staffProfessionUnlocked } from './config';
import { experienceAfter, firstBoundary, fullWeeks, memberStats, salaryPeriods, weeklySalary } from './formulas';
import { LEAGUES } from '@/lib/leagues';

let pass = 0, fail = 0;
const check = (n: string, c: boolean, d = '') => { if (c) { pass++; console.log('  PASS ', n); } else { fail++; console.log('  FAIL ', n, d); } };
const eq = (n: string, got: unknown, want: unknown) => check(n, JSON.stringify(got) === JSON.stringify(want), `got ${JSON.stringify(got)} want ${JSON.stringify(want)}`);
const d = (s: string) => new Date(s);
const M0 = d('2027-03-01T00:00:00Z');                          // a Monday = a game-week boundary
const wk = (n: number) => new Date(M0.getTime() + n * 7 * 86_400_000);

// brief table (base 100)
for (const [e, s] of [[10, 132], [20, 174], [40, 303], [60, 528], [80, 919], [100, 1600]] as const) eq(`salary at ${e} % = ${s}`, weeklySalary('coach', e, 0), s);
for (const [n, s] of [[1, 1840], [2, 2116], [3, 2433], [4, 2798], [5, 3218]] as const) eq(`salary at 100 % after ${n} blocks = ${s}`, weeklySalary('coach', 100, n), s);
eq('no overflow: a million blocks is capped at the safe integer', weeklySalary('coach', 100, 1_000_000), Number.MAX_SAFE_INTEGER);
check('the salary never decreases with the periods', Array.from({ length: 400 }, (_, n) => weeklySalary('doctor', 100, n) <= weeklySalary('doctor', 100, n + 1)).every(Boolean));
// experience examples of the brief (hire with 10 %)
eq('10 % at hire', experienceAfter(10, 0), 10); eq('30 % after one season', experienceAfter(10, 10), 30); eq('50 % after two', experienceAfter(10, 20), 50);
eq('70 % after three', experienceAfter(10, 30), 70); eq('90 % after four', experienceAfter(10, 40), 90); eq('100 % five weeks later', experienceAfter(10, 45), 100);
eq('never above 100', experienceAfter(10, 5000), 100);
// boundary cases
eq('hired Monday 00:00: the first week counts', fullWeeks(M0, null, wk(1)), 1);
eq('hired Monday 00:00: 6 d 23 h 59 m is not a full week', fullWeeks(M0, null, d('2027-03-07T23:59:59Z')), 0);
eq('hired Wednesday: the next Monday is NOT a full week', fullWeeks(d('2027-03-03T12:00:00Z'), null, wk(1)), 0);
eq('hired Wednesday: the Monday after is the first full week', fullWeeks(d('2027-03-03T12:00:00Z'), null, wk(2)), 1);
eq('hired one microsecond late counts from the next Monday', firstBoundary(d('2027-03-01T00:00:00.001Z')).toISOString(), '2027-03-08T00:00:00.000Z');
eq('a career that ended is frozen', fullWeeks(M0, wk(7), wk(300)), 7);
eq('a career ended mid-week counts only completed weeks', fullWeeks(M0, d('2027-03-25T12:00:00Z'), wk(300)), 3);
// 100 % and the salary blocks
eq('the week 100 % is reached is not part of the first block (week 54)', salaryPeriods(10, 54), 0);
eq('first block completed at week 55', salaryPeriods(10, 55), 1);
eq('hired with 100 %: the block starts at his start', salaryPeriods(100, 10), 1);
eq('hired with 99 %: 100 % after one week', experienceAfter(99, 1), 100);
eq('week 55 salary 1840', memberStats('coach', 10, M0, null, wk(55)).salary, 1840);
eq('week 75 salary 2433', memberStats('coach', 10, M0, null, wk(75)).salary, 2433);
eq('frozen after the end: same salary 300 weeks later', memberStats('coach', 10, M0, wk(7), wk(300)).salary, memberStats('coach', 10, M0, wk(7), wk(8)).salary);
// leagues
const want: Record<string, string[]> = { rookie: ['coach'], amateur: ['coach', 'mechanic'], continental: ['coach', 'mechanic', 'physiotherapist', 'sports_director'], pro: [...STAFF_PROFESSIONS], elite: [...STAFF_PROFESSIONS] };
for (const l of LEAGUES) eq(`league ${l}`, staffProfessionsOf(l), want[l]);
check('Elite has every profession', STAFF_PROFESSIONS.every((p) => staffProfessionUnlocked(p, 'elite')));
// distribution
const total = STAFF_DISTRIBUTION.reduce((s, b) => s + b.weight, 0);
check('the distribution weights add up to 100', Math.abs(total - 100) < 1e-9);
check('90-100 % is 1 % of the full distribution', STAFF_DISTRIBUTION.find((b) => b.min === 90)?.weight === 1);
check('bands are contiguous 1..100', STAFF_DISTRIBUTION.every((b, i) => b.min === (i === 0 ? 1 : STAFF_DISTRIBUTION[i - 1].max + 1)) && STAFF_DISTRIBUTION[STAFF_DISTRIBUTION.length - 1].max === 100);
check('no bonus or config secret in the client-side config', !('bonuses' in (STAFF_EXPERIENCE as object)) && !Object.values(STAFF_PROFESSION_CONFIG).some((c) => 'bonus' in c));

// the mirror equals the migration (drift test)
const sql = readFileSync('../../supabase/migrations/20261202_07_staff_foundation.sql', 'utf8');
const json = (key: string) => JSON.parse(new RegExp(`\\('${key}',\\s*'([\\s\\S]*?)'::jsonb\\)`).exec(sql)![1]);
const prof = json('professions');
for (const p of STAFF_PROFESSIONS) check(`SQL config of ${p} equals the mirror`, prof[p].minLeague === STAFF_PROFESSION_CONFIG[p].minLeague && prof[p].baseSalary === STAFF_PROFESSION_CONFIG[p].baseSalary);
const sal = json('salary');
check('SQL salary config equals the mirror', sal.exponentDivisor === STAFF_SALARY.exponentDivisor && sal.periodGrowth === STAFF_SALARY.periodGrowth && sal.periodWeeks === STAFF_SALARY.periodWeeks && sal.maxPeriods === STAFF_SALARY.maxPeriods && sal.cap === STAFF_SALARY.cap);
const ex = json('experience'); check('SQL experience config equals the mirror', ex.weeklyGain === STAFF_EXPERIENCE.weeklyGain && ex.max === STAFF_EXPERIENCE.max);
const of = json('offers'); check('SQL offers config equals the mirror', of.perProfession === STAFF_OFFERS.perProfession && of.clubSeasonWeeks === STAFF_OFFERS.clubSeasonWeeks && JSON.stringify(of.maxByClubSeason) === JSON.stringify(STAFF_OFFERS.maxByClubSeason));
const bands = json('distribution').bands; check('SQL distribution equals the mirror', JSON.stringify(bands) === JSON.stringify(STAFF_DISTRIBUTION));

console.log(`\nPASS: ${pass}  FAIL: ${fail}`); if (fail) process.exit(1);
