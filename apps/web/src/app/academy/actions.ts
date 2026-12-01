'use server';

import { revalidatePath } from 'next/cache';
import { acceptOffer, rejectOffer, releaseJunior, setSuccessor, clearSuccessor, type AcademyActionResult } from '@/lib/academy/repository';

/** Thin wrappers: all validation (login, league, capacity, expiry, ownership) happens in the database functions. */
export async function acceptOfferAction(offerId: string): Promise<AcademyActionResult> {
  const r = await acceptOffer(offerId); revalidatePath('/academy'); return r;
}
export async function rejectOfferAction(offerId: string): Promise<AcademyActionResult> {
  const r = await rejectOffer(offerId); revalidatePath('/academy'); return r;
}
export async function releaseJuniorAction(riderId: string): Promise<AcademyActionResult> {
  const r = await releaseJunior(riderId); revalidatePath('/academy'); return r;
}
export async function setSuccessorAction(riderId: string): Promise<AcademyActionResult> {
  const r = await setSuccessor(riderId); revalidatePath('/academy'); return r;
}
export async function clearSuccessorAction(): Promise<AcademyActionResult> {
  const r = await clearSuccessor(); revalidatePath('/academy'); return r;
}
