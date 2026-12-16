/**
 * Staff formulas — pure TypeScript mirror of the SQL functions (staff_first_boundary, staff_full_weeks, staff_experience, staff_salary_periods, staff_salary).
 * Used by the tests and the simulation; the live game always uses the database. Time grid = the existing game calendar: Monday 00:00 UTC.
 *  - a hire exactly ON a boundary counts that week; a hire inside a week starts counting at the next Monday (first FULL week is the following one)
 *  - experience = min(100, start + 2 * completed weeks); a career that ended is frozen at its end
 *  - salary periods = completed 10-week blocks AFTER the week in which 100 % was reached (somebody hired with 100 % starts counting at his start)
 */
import { SEASON_ONE_START } from '@/lib/calendar/season';
import { STAFF_EXPERIENCE, STAFF_PROFESSION_CONFIG, STAFF_SALARY, type StaffProfession } from './config';

const DAY = 86_400_000;
const START = Date.parse(`${SEASON_ONE_START}T00:00:00Z`);

/** Game week index of an instant (same as game_week_index in SQL: whole UTC days since the season-one start, divided by 7, never below 0). */
export function gameWeekIndex(at: Date): number {
  const days = Math.floor((at.getTime() - START) / DAY);
  return Math.max(0, Math.floor(days / 7));
}
export const weekStart = (index: number): Date => new Date(START + index * 7 * DAY);

export function firstBoundary(hired: Date): Date {
  if (hired.getTime() <= START) return weekStart(0);
  const idx = gameWeekIndex(hired);
  return hired.getTime() === weekStart(idx).getTime() ? hired : weekStart(idx + 1);
}

/** Completed game weeks worked up to min(at, ended). */
export function fullWeeks(hired: Date, ended: Date | null, at: Date): number {
  const t = ended && ended.getTime() < at.getTime() ? ended : at;
  return Math.max(0, gameWeekIndex(t) - gameWeekIndex(firstBoundary(hired)));
}

export const experienceAfter = (start: number, weeks: number): number => Math.min(STAFF_EXPERIENCE.max, start + STAFF_EXPERIENCE.weeklyGain * Math.max(0, weeks));

export function salaryPeriods(start: number, weeks: number): number {
  const toMax = Math.ceil((STAFF_EXPERIENCE.max - start) / STAFF_EXPERIENCE.weeklyGain);
  return Math.floor(Math.max(0, weeks - toMax) / STAFF_SALARY.periodWeeks);
}

export function weeklySalary(profession: StaffProfession, experience: number, periods: number): number {
  const base = STAFF_PROFESSION_CONFIG[profession].baseSalary;
  const p = Math.min(Math.max(periods, 0), STAFF_SALARY.maxPeriods);
  const v = base * 2 ** (experience / STAFF_SALARY.exponentDivisor) * STAFF_SALARY.periodGrowth ** p;
  return Math.min(Math.round(v), STAFF_SALARY.cap);
}

export function memberStats(profession: StaffProfession, start: number, hired: Date, ended: Date | null, at: Date) {
  const weeks = fullWeeks(hired, ended, at);
  const experience = experienceAfter(start, weeks);
  const periods = salaryPeriods(start, weeks);
  return { weeks, experience, periods, salary: weeklySalary(profession, experience, periods) };
}
