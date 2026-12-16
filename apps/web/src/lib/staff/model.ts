/** Staff view model: the JSON of public.staff_my_state() and the error codes of the staff RPCs. Pure, no I/O. Nothing here is a bonus or a configuration value. */
import type { LeagueId } from '@/lib/leagues';
import type { StaffProfession } from './config';

export interface StaffMember {
  id: string; firstName: string; surname: string; countryIso2: string; countryName: string;
  experience: number; weeklySalary: number; workedWeeks: number; hiredAt: string;
}
export interface StaffProfessionState { profession: StaffProfession; unlocked: boolean; unlockLeague: LeagueId; member: StaffMember | null }
export interface StaffOffer { id: string; slot: number; firstName: string; surname: string; countryIso2: string; countryName: string; experience: number; weeklySalary: number }
export interface StaffMarketEntry { profession: StaffProfession; offers: StaffOffer[] }
export interface StaffNotice { id: string; profession: StaffProfession; firstName: string; surname: string; league: LeagueId; occurredAt: string }
export type StaffState =
  | { enabled: false }
  | {
      enabled: true; league: LeagueId; period: string; nextRefreshAt: string;
      summary: { employees: number; availableProfessions: number; weeklyCost: number };
      professions: StaffProfessionState[]; market: StaffMarketEntry[]; events: StaffNotice[];
    };
export const NO_STAFF_STATE: StaffState = { enabled: false };

export type StaffErrorCode =
  | 'staff_disabled' | 'offer_not_found' | 'offer_used' | 'offer_expired' | 'profession_locked' | 'slot_occupied' | 'member_not_found' | 'not_authenticated' | 'unknown';
const CODES: StaffErrorCode[] = ['staff_disabled', 'offer_not_found', 'offer_used', 'offer_expired', 'profession_locked', 'slot_occupied', 'member_not_found', 'not_authenticated'];
/** Maps a Postgres error message to a stable code (the UI shows an i18n text per code, never the raw database message). */
export function staffErrorCode(message: string | null | undefined): StaffErrorCode {
  const m = message ?? '';
  return CODES.find((c) => m.includes(c)) ?? 'unknown';
}
export type StaffActionResult = { ok: true } | { ok: false; code: StaffErrorCode };
