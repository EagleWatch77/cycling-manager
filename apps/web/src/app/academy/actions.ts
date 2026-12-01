'use server';

import { revalidatePath } from 'next/cache';
import { foundAcademy, dismissAcademyPrompt, setLastTeam, acceptOffer, rejectOffer, releaseJunior, setSuccessor, clearSuccessor, type AcademyActionResult } from '@/lib/academy/repository';

/** Thin wrappers: all validation (login, league, capacity, expiry, ownership) happens in the database functions. */
export async function acceptOfferAction(offerId: string): Promise<AcademyActionResult> {
  const r = await acceptOffer(offerId); revalidatePath('/', 'layout'); return r;
}
export async function rejectOfferAction(offerId: string): Promise<AcademyActionResult> {
  const r = await rejectOffer(offerId); revalidatePath('/', 'layout'); return r;
}
export async function releaseJuniorAction(riderId: string): Promise<AcademyActionResult> {
  const r = await releaseJunior(riderId); revalidatePath('/', 'layout'); return r;
}
export async function setSuccessorAction(riderId: string): Promise<AcademyActionResult> {
  const r = await setSuccessor(riderId); revalidatePath('/', 'layout'); return r;
}
export async function clearSuccessorAction(): Promise<AcademyActionResult> {
  const r = await clearSuccessor(); revalidatePath('/', 'layout'); return r;
}

/** Voluntary founding (the unlock window and the Facilities card). The database checks the league, the flag and idempotency. */
export async function foundAcademyAction(): Promise<AcademyActionResult> {
  const r = await foundAcademy(); revalidatePath('/', 'layout'); return r;
}
export async function dismissAcademyPromptAction(): Promise<AcademyActionResult> {
  const r = await dismissAcademyPrompt(); revalidatePath('/', 'layout'); return r;
}
/** Remembers the selected team (the server refuses 'academy' while it is not accessible). */
export async function setTeamAction(team: 'main' | 'academy'): Promise<AcademyActionResult> {
  return setLastTeam(team);
}
