import { redirect } from 'next/navigation';
import { getServerDictionary } from '@/i18n/server';
import { AppShell } from '@/components/AppShell';
import { AcademyView, type AcademyPageId } from './AcademyView';
import { loadAcademy, loadAcademyDepartures, loadAcademyRaces, loadAcademyState } from '@/lib/academy/repository';
import { demoAcademy, demoDepartures, demoRaces } from '@/lib/academy/demo';
import type { NavItemId } from '@/lib/navigation';

const ACTIVE: Record<AcademyPageId, NavItemId> = { home: 'academyHome', juniors: 'academyJuniors', races: 'academyRaces', calendar: 'academyCalendar', talents: 'academyTalents' };

/**
 * One server component for the five pages of the academy team. The RIGHT to open them is decided here, on the server, by the database state
 * (flag ON, academy founded, league with an academy or juniors still left): hiding the menu is not security, a direct URL without the right goes
 * back to the main team. `?demo=1|2|3|4` shows clearly labelled sample cards and works ONLY in development builds.
 */
export async function AcademyPage({ page, searchParams }: { page: AcademyPageId; searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const { t, locale } = await getServerDictionary();
  const sp = await searchParams;
  const raw = Array.isArray(sp.demo) ? sp.demo[0] : sp.demo;
  const demo = process.env.NODE_ENV !== 'production' && (raw === '1' || raw === '2' || raw === '3' || raw === '4');
  const variant = raw === '4' ? 4 : raw === '3' ? 3 : raw === '2' ? 2 : 1;
  const now = new Date();
  const state = await loadAcademyState();
  if (!demo && !state.accessible) redirect('/dashboard');
  const needsRaces = page === 'home' || page === 'races' || page === 'calendar';
  const needsDepartures = page === 'home' || page === 'juniors';
  const data = demo ? demoAcademy(now, variant) : await loadAcademy();
  const races = demo ? demoRaces(now) : data.enabled && needsRaces ? await loadAcademyRaces() : { enabled: false as const };
  const departures = demo ? demoDepartures(now, variant === 4 ? 1 : variant) : data.enabled && needsDepartures ? await loadAcademyDepartures() : { enabled: false as const };
  return (
    <AppShell activeId={ACTIVE[page]} team="academy" locale={locale}>
      <AcademyView data={data} page={page} leagueCap={state.league_cap} races={races} departures={departures} t={t} locale={locale} now={now} demo={demo} />
    </AppShell>
  );
}
