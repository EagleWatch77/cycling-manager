import { cookies } from 'next/headers';
import { getServerDictionary } from '@/i18n/server';
import { AppShell } from '@/components/AppShell';
import { Icon } from '@/components/ui/Icon';
import { PageHeader } from '@/components/ui/PageHeader';
import { SummaryCard } from '@/components/ui/SummaryCard';
import { EmptyState } from '@/components/ui/EmptyState';
import { StaffView } from '@/components/staff/StaffView';
import { loadStaffState } from '@/lib/staff/repository';

/**
 * Personál. The staff flag is OFF by default (database `staff_settings.enabled`, INDEPENDENT of the academy flag): then this page is exactly the
 * earlier empty shell below, unchanged. With the flag ON the manager sees the real staff page; every rule lives in the database.
 */
export default async function StaffPage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const { t, locale } = await getServerDictionary();
  const sp = await searchParams;
  const one = (v: string | string[] | undefined) => (Array.isArray(v) ? v[0] : v);
  const state = await loadStaffState();

  if (state.enabled) {
    const demo = process.env.NODE_ENV !== 'production' && (one(sp.demo) === '1' || !!(await cookies()).get('dev_staff_scene')?.value);   // sample data are never saved
    return (
      <AppShell activeId="staff" locale={locale}>
        <StaffView state={state} t={t} locale={locale} now={new Date()} demo={demo} initialTab={one(sp.tab) === 'market' ? 'market' : 'mine'} initialProfession={one(sp.profession)} />
      </AppShell>
    );
  }

  // flag OFF: the earlier page, unchanged (UI shell only: no staff exists, summary cards show "—", the hiring button is a disabled placeholder)
  return (
    <AppShell activeId="staff" locale={locale}>
      <div className="space-y-3">
        <PageHeader icon={<Icon name="staff" className="h-4.5 w-4.5" />} title={t('nav.staff')} subtitle={t('staff.subtitle')} />

        <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
          <SummaryCard icon={<Icon name="staff" className="h-4.5 w-4.5" />} label={t('staff.countMembers')} value="—" />
          <SummaryCard icon={<Icon name="coin" className="h-4.5 w-4.5" />} label={t('staff.monthlyCost')} value="—" />
        </div>

        <div className="rounded-card border border-line bg-card p-3.5 shadow-card">
          <EmptyState icon="staff" text={t('staff.empty')}
            action={
              <span className="mt-1 cursor-not-allowed rounded-lg bg-line px-4 py-2 text-sm font-semibold text-navy-muted" aria-disabled="true">
                {t('staff.hireCta')}
              </span>
            } />
        </div>
      </div>
    </AppShell>
  );
}
