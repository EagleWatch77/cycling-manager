import { getServerDictionary } from '@/i18n/server';
import { AppShell } from '@/components/AppShell';
import { AcademyView } from '@/components/academy/AcademyView';
import { loadAcademy, loadAcademyDepartures, loadAcademyRaces } from '@/lib/academy/repository';
import { demoAcademy, demoDepartures, demoRaces } from '@/lib/academy/demo';

/**
 * Mládežnícka akadémia. Everything comes from the database through security-definer functions: the page never sees hidden values (true attributes of
 * unrevealed groups, Potential, aptitudes). The feature flag is OFF by default, then the page shows "not open yet". `?demo=1|2` shows clearly labelled
 * sample cards for the design check and works ONLY in development builds.
 */
export default async function AcademyPage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const { t, locale } = await getServerDictionary();
  const sp = await searchParams;
  const raw = Array.isArray(sp.demo) ? sp.demo[0] : sp.demo;
  const demo = process.env.NODE_ENV !== 'production' && (raw === '1' || raw === '2' || raw === '3');
  const now = new Date();
  const data = demo ? demoAcademy(now, raw === '3' ? 3 : raw === '2' ? 2 : 1) : await loadAcademy();
  const races = demo ? demoRaces(now) : data.enabled ? await loadAcademyRaces() : { enabled: false as const };
  const variant = raw === '3' ? 3 : raw === '2' ? 2 : 1;
  const departures = demo ? demoDepartures(now, variant) : data.enabled ? await loadAcademyDepartures() : { enabled: false as const };
  return (
    <AppShell activeId="academy" locale={locale}>
      <AcademyView data={data} races={races} departures={departures} t={t} locale={locale} now={now} demo={demo} />
    </AppShell>
  );
}
