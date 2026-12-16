import { getServerDictionary } from '@/i18n/server';
import { isAdmin } from '@/lib/admin/auth';
import { getMyFacilities, getFacilityCaps, getMyLeague, getEffectiveFacilities, getUpgradesEnabled } from '@/lib/facilities/repository';
import { loadAcademyState } from '@/lib/academy/repository';
import { FoundAcademyButton } from '@/components/academy/TeamUi';
import { SectionCard } from '@/components/ui/SectionCard';
import { AppShell } from '@/components/AppShell';
import { Icon } from '@/components/ui/Icon';
import { PageHeader } from '@/components/ui/PageHeader';
import { FacilityPanel } from '@/components/facilities/FacilityPanel';
import { buildFacilityPanels } from '@/lib/facilities/panels';

/**
 * Zázemie (v0.2.12) — profesionálne rozhranie bez obrázkov a bannera: nadpis, hlavný panel Tímového centra a panely Tréning, Regenerácia,
 * Technické zázemie a (podľa pravidiel dostupnosti) Akadémia. Skauting zo zázemia zmizol (DECISIONS S22). Skladanie panelov je v
 * lib/facilities/panels.ts (čisté, testované); stránka iba načíta stav. Všetky limity a oprávnenia (liga, Tímové centrum +3, ekonomika,
 * admin) vynucuje databáza v upgrade_facility(); bonusy sú NÁVRHOVÉ hodnoty a neimplementované nesú štítok „Plánované".
 */
export default async function FacilitiesPage() {
  const { t, locale } = await getServerDictionary();
  const [facilities, league, admin, upgradesEnabled, academy] = await Promise.all([getMyFacilities(), getMyLeague(), isAdmin(), getUpgradesEnabled(), loadAcademyState()]);
  const caps = await getFacilityCaps(league, facilities);
  const effective = getEffectiveFacilities(facilities, caps);
  const { panels, foundAcademyKind } = buildFacilityPanels({ t, locale, league, admin, upgradesEnabled, built: facilities, effective, academy });

  return (
    <AppShell activeId="facilities" locale={locale} banner={false}>
      <div className="space-y-3">
        <PageHeader icon={<Icon name="building" className="h-4.5 w-4.5" />} title={t('nav.facilities')} />

        <div className="grid grid-cols-1 gap-3 lg:grid-cols-3">
          {panels.map((p) => <FacilityPanel key={p.id} {...p} />)}
          {foundAcademyKind && (
            <SectionCard icon="sprout" tone="tint" title={t('facilities.academy')} className="lg:col-span-3">
              <div className="min-w-0 space-y-3 p-3.5">
                <p className="text-xs text-navy-soft">{t('facilities.academyFoundText', { kind: foundAcademyKind.toUpperCase() })}</p>
                <FoundAcademyButton label={t('team.found', { kind: foundAcademyKind.toUpperCase() })} working={t('academy.working')} error={t('team.foundError')} />
              </div>
            </SectionCard>
          )}
        </div>
      </div>
    </AppShell>
  );
}
