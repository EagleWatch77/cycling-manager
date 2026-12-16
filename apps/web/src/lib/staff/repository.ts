import 'server-only';
import { cookies } from 'next/headers';
import { createClient } from '@/lib/supabase/server';
import { DEV_STAFF_SCENES } from './demo';
import { NO_STAFF_STATE, staffErrorCode, type StaffActionResult, type StaffState } from './model';

/**
 * Server-side access to the staff. EVERY rule lives in the database (security definer RPCs reading auth.uid()); this file only calls them.
 * The client never sends experience, salary, time or a manager id: only an offer id or a member id.
 */

/** State of the manager in ONE call (offers of the current period are created idempotently inside it). Any error or flag OFF = `{ enabled: false }` = the old page. */
export async function loadStaffState(): Promise<StaffState> {
  if (process.env.NODE_ENV !== 'production') {       // design check without a database; the production build never reads this
    const scene = (await cookies()).get('dev_staff_scene')?.value;
    if (scene && DEV_STAFF_SCENES[scene]) return DEV_STAFF_SCENES[scene];
  }
  const supabase = await createClient();
  const { data, error } = await supabase.rpc('staff_my_state');
  if (error || !data) { if (error) console.error(`[staff] state failed: code=${error.code} message=${error.message}`); return NO_STAFF_STATE; }
  return data as StaffState;
}

async function call(fn: string, args: Record<string, unknown>): Promise<StaffActionResult> {
  const supabase = await createClient();
  const { error } = await supabase.rpc(fn, args);
  if (error) { console.error(`[staff] ${fn} failed: ${error.message}`); return { ok: false, code: staffErrorCode(error.message) }; }
  return { ok: true };
}
export const hireStaff = (offerId: string, replace: boolean) => call('staff_hire', { p_offer: offerId, p_replace: replace });
export const dismissStaff = (memberId: string) => call('staff_dismiss', { p_member: memberId });
export const ackStaffEvents = () => call('staff_ack_events', {});
