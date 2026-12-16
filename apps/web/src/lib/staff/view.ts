/** Pure helpers of the staff page (no I/O). */
import type { StaffMarketEntry, StaffOffer, StaffProfessionState } from './model';
import type { StaffProfession } from './config';

/** Whole days and hours until `iso` (never negative). */
export function timeUntil(iso: string, now: Date): { days: number; hours: number; minutes: number } {
  const ms = Math.max(0, new Date(iso).getTime() - now.getTime());
  return { days: Math.floor(ms / 86_400_000), hours: Math.floor((ms % 86_400_000) / 3_600_000), minutes: Math.floor((ms % 3_600_000) / 60_000) };
}
export const offersFor = (market: StaffMarketEntry[], p: StaffProfession): StaffOffer[] => market.find((m) => m.profession === p)?.offers ?? [];
export const stateOf = (professions: StaffProfessionState[], p: StaffProfession): StaffProfessionState | undefined => professions.find((x) => x.profession === p);
/** Difference of weekly costs when a new offer replaces the current employee (positive = costs more). */
export const costDifference = (current: number, offer: number): number => offer - current;
