/** Clearly labelled SAMPLE states for the design check (cookie `dev_staff_scene`, development builds only; the production build never reads them). Fictional people, no database. */
import type { LeagueId } from '@/lib/leagues';
import { STAFF_PROFESSIONS, STAFF_PROFESSION_CONFIG, staffProfessionUnlocked, type StaffProfession } from './config';
import { weeklySalary } from './formulas';
import type { StaffMember, StaffOffer, StaffState } from './model';

const PEOPLE: Record<StaffProfession, { first: string; sur: string; iso: string; country: string; exp: number; weeks: number }[]> = {
  coach: [{ first: 'Marek', sur: 'Kováč', iso: 'SK', country: 'Slovakia', exp: 34, weeks: 12 }, { first: 'Pieter', sur: 'De Vries', iso: 'NL', country: 'Netherlands', exp: 8, weeks: 0 }, { first: 'Luca', sur: 'Ferrari', iso: 'IT', country: 'Italy', exp: 17, weeks: 0 }, { first: 'Jan', sur: 'Novák', iso: 'CZ', country: 'Czechia', exp: 52, weeks: 0 }],
  mechanic: [{ first: 'Tomáš', sur: 'Horák', iso: 'CZ', country: 'Czechia', exp: 41, weeks: 20 }, { first: 'Marc', sur: 'Dubois', iso: 'FR', country: 'France', exp: 12, weeks: 0 }, { first: 'Stefan', sur: 'Bauer', iso: 'DE', country: 'Germany', exp: 29, weeks: 0 }, { first: 'Kasper', sur: 'Nielsen', iso: 'DK', country: 'Denmark', exp: 6, weeks: 0 }],
  physiotherapist: [{ first: 'Elena', sur: 'Garcia', iso: 'ES', country: 'Spain', exp: 58, weeks: 31 }, { first: 'Anna', sur: 'Kowalska', iso: 'PL', country: 'Poland', exp: 22, weeks: 0 }, { first: 'Sofie', sur: 'Peeters', iso: 'BE', country: 'Belgium', exp: 3, weeks: 0 }, { first: 'Ida', sur: 'Lindberg', iso: 'SE', country: 'Sweden', exp: 47, weeks: 0 }],
  sports_director: [{ first: 'Roberto', sur: 'Conti', iso: 'IT', country: 'Italy', exp: 76, weeks: 44 }, { first: 'Miloš', sur: 'Jankovič', iso: 'SK', country: 'Slovakia', exp: 15, weeks: 0 }, { first: 'Henri', sur: 'Laurent', iso: 'FR', country: 'France', exp: 33, weeks: 0 }, { first: 'Oskar', sur: 'Wieser', iso: 'AT', country: 'Austria', exp: 5, weeks: 0 }],
  doctor: [{ first: 'Dr. Katarína', sur: 'Šimková', iso: 'SK', country: 'Slovakia', exp: 100, weeks: 63 }, { first: 'Andreas', sur: 'Müller', iso: 'DE', country: 'Germany', exp: 26, weeks: 0 }, { first: 'Ines', sur: 'Costa', iso: 'PT', country: 'Portugal', exp: 11, weeks: 0 }, { first: 'Piotr', sur: 'Zieliński', iso: 'PL', country: 'Poland', exp: 61, weeks: 0 }],
};
const day = 86_400_000;

function offer(p: StaffProfession, i: number, taken = false): StaffOffer | null {
  if (taken) return null;
  const x = PEOPLE[p][i];
  return { id: `demo-${p}-${i}`, slot: i, firstName: x.first, surname: x.sur, countryIso2: x.iso, countryName: x.country, experience: x.exp, weeklySalary: weeklySalary(p, x.exp, 0) };
}

/** `hired`: which professions have an employee; `usedSlots`: how many offers of a profession are already used (the slot stays empty until the Sunday renewal). */
function scene(league: LeagueId, hired: StaffProfession[], opts: { notice?: boolean; usedSlots?: Partial<Record<StaffProfession, number>> } = {}): StaffState {
  const now = Date.now();
  const professions = STAFF_PROFESSIONS.map((p) => {
    const x = PEOPLE[p][0];
    const member: StaffMember | null = hired.includes(p) && staffProfessionUnlocked(p, league)
      ? { id: `demo-member-${p}`, firstName: x.first, surname: x.sur, countryIso2: x.iso, countryName: x.country, experience: x.exp, weeklySalary: weeklySalary(p, x.exp, p === 'doctor' ? 5 : 0), workedWeeks: x.weeks, hiredAt: new Date(now - x.weeks * 7 * day).toISOString() }
      : null;
    return { profession: p, unlocked: staffProfessionUnlocked(p, league), unlockLeague: STAFF_PROFESSION_CONFIG[p].minLeague, member };
  });
  const market = STAFF_PROFESSIONS.filter((p) => staffProfessionUnlocked(p, league)).map((p) => ({
    profession: p,
    offers: [1, 2, 3].map((i) => (i > 3 - (opts.usedSlots?.[p] ?? 0) ? null : offer(p, i))).filter((o): o is StaffOffer => o !== null),
  }));
  const employed = professions.filter((x) => x.member);
  return {
    enabled: true, league, period: '2026-12-06', nextRefreshAt: new Date(now + 3 * day).toISOString(),
    summary: { employees: employed.length, availableProfessions: professions.filter((x) => x.unlocked).length, weeklyCost: employed.reduce((s, x) => s + (x.member?.weeklySalary ?? 0), 0) },
    professions, market,
    events: opts.notice ? [{ id: 'demo-ev-1', profession: 'physiotherapist', firstName: 'Elena', surname: 'Garcia', league, occurredAt: new Date(now - 2 * day).toISOString() }, { id: 'demo-ev-2', profession: 'sports_director', firstName: 'Roberto', surname: 'Conti', league, occurredAt: new Date(now - 2 * day).toISOString() }] : [],
  };
}

export const DEV_STAFF_SCENES: Record<string, StaffState> = {
  rookie: scene('rookie', ['coach']),
  rookie_empty: scene('rookie', []),
  amateur: scene('amateur', ['coach', 'mechanic'], { usedSlots: { mechanic: 1 } }),
  continental: scene('continental', ['coach', 'mechanic', 'physiotherapist']),
  pro: scene('pro', ['coach', 'mechanic', 'physiotherapist', 'sports_director', 'doctor']),
  elite: scene('elite', ['coach', 'sports_director', 'doctor']),
  relegated: scene('amateur', ['coach', 'mechanic'], { notice: true }),
};
