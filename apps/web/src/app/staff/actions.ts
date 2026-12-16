'use server';

import { revalidatePath } from 'next/cache';
import { ackStaffEvents, dismissStaff, hireStaff } from '@/lib/staff/repository';
import type { StaffActionResult } from '@/lib/staff/model';

/** Thin wrappers: all validation (login, league, ownership, expiry, one use, one per profession) happens in the database functions. */
export async function hireStaffAction(offerId: string, replace: boolean): Promise<StaffActionResult> {
  const r = await hireStaff(offerId, replace); revalidatePath('/staff'); return r;
}
export async function dismissStaffAction(memberId: string): Promise<StaffActionResult> {
  const r = await dismissStaff(memberId); revalidatePath('/staff'); return r;
}
export async function ackStaffEventsAction(): Promise<StaffActionResult> {
  const r = await ackStaffEvents(); revalidatePath('/staff'); return r;
}
