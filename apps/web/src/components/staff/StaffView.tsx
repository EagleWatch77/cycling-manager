import type { ReactNode } from 'react';
import { Icon } from '@/components/ui/Icon';
import { PageHeader } from '@/components/ui/PageHeader';
import { SummaryCard } from '@/components/ui/SummaryCard';
import { ProgressBar } from '@/components/ui/ProgressBar';
import { StatusBadge } from '@/components/ui/StatusBadge';
import { CountryFlag } from '@/components/ui/CountryFlag';
import { money } from '@/lib/format';
import type { Locale } from '@/i18n/config';
import { STAFF_PROFESSIONS, type StaffProfession } from '@/lib/staff/config';
import type { StaffMember, StaffOffer, StaffState } from '@/lib/staff/model';
import { costDifference, offersFor, stateOf, timeUntil } from '@/lib/staff/view';
import { DismissControl, GoMarket, HireControl, NoticeAck, ProfessionPicker, StaffTabs, StaffUi, type DialogLabels } from './StaffClient';

type T = (key: string, vars?: Record<string, string | number>) => string;
const ICON: Record<StaffProfession, string> = { coach: 'trend', mechanic: 'cog', physiotherapist: 'sprout', sports_director: 'flag', doctor: 'heart' };
const full = (a: { firstName: string; surname: string }) => `${a.firstName} ${a.surname}`;
const signed = (n: number, locale: Locale) => `${n > 0 ? '+' : n < 0 ? '−' : ''}${money(Math.abs(n), locale)}`;

function Experience({ value, t }: { value: number; t: T }) {
  return (
    <div>
      <div className="flex items-baseline justify-between text-xs"><span className="text-navy-muted">{t('staff.experience')}</span><span className="font-bold tabular-nums text-navy">{value} %</span></div>
      <ProgressBar value={value} className="mt-1" />
    </div>
  );
}
function Salary({ amount, t, locale }: { amount: number; t: T; locale: Locale }) {
  return (
    <div className="flex flex-wrap items-baseline justify-between gap-x-2 text-xs">
      <span className="text-navy-muted">{t('staff.weeklySalary')} <StatusBadge label={t('staff.prelimTag')} tone="warn" /></span>
      <span className="font-bold tabular-nums text-navy">{t('staff.perWeek', { amount: money(amount, locale) })}</span>
    </div>
  );
}
const Person = ({ p }: { p: { firstName: string; surname: string; countryIso2: string; countryName: string } }) => (
  <div>
    <p className="truncate text-sm font-bold text-navy">{full(p)}</p>
    <p className="mt-0.5 flex items-center gap-1.5 text-xs text-navy-soft"><CountryFlag iso2={p.countryIso2} name={p.countryName} />{p.countryName}</p>
  </div>
);
const Head = ({ p, t, dim = false }: { p: StaffProfession; t: T; dim?: boolean }) => (
  <div className="flex items-center gap-2.5">
    <span className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-lg ${dim ? 'bg-surface text-navy-muted' : 'bg-teal-rail text-teal'}`}><Icon name={dim ? 'lock' : ICON[p]} className="h-4.5 w-4.5" /></span>
    <div className="min-w-0"><h3 className="truncate text-sm font-bold text-navy">{t(`staff.prof.${p}`)}</h3><p className="truncate text-2xs text-navy-muted">{t(`staff.area.${p}`)}</p></div>
  </div>
);
const ERROR_CODES = ['staff_disabled', 'offer_not_found', 'offer_used', 'offer_expired', 'profession_locked', 'slot_occupied', 'member_not_found', 'not_authenticated', 'unknown'] as const;
/** Texts of the dialogs: PLAIN DATA only (a Client Component cannot receive a function from the server). */
export function dialogLabels(t: T): DialogLabels {
  return {
    cancel: t('staff.dlgCancel'), working: t('staff.dlgWorking'), name: t('staff.dlgName'), experience: t('staff.experience'), salary: t('staff.weeklySalary'),
    current: t('staff.dlgCurrent'), next: t('staff.dlgNew'), diffLabel: t('staff.dlgDiff'),
    errors: Object.fromEntries(ERROR_CODES.map((c) => [c, t(`staff.err.${c}`)])),
  };
}
const CARD = 'flex flex-col gap-3 rounded-card border border-line bg-card p-3.5 shadow-card';

export function StaffView({ state, t, locale, now, demo = false, initialTab = 'mine', initialProfession }: {
  state: Extract<StaffState, { enabled: true }>; t: T; locale: Locale; now: Date; demo?: boolean; initialTab?: 'mine' | 'market'; initialProfession?: string;
}) {
  const unlockedIds = STAFF_PROFESSIONS.filter((p) => stateOf(state.professions, p)?.unlocked);
  const labels = dialogLabels(t);
  const line = (m: Pick<StaffMember, 'firstName' | 'surname' | 'experience' | 'weeklySalary'>) => ({ name: full(m), experience: m.experience, salary: t('staff.perWeek', { amount: money(m.weeklySalary, locale) }) });
  const left = timeUntil(state.nextRefreshAt, now);
  const refresh = left.days > 0 ? t('staff.timeDH', { d: left.days, h: left.hours }) : t('staff.timeHM', { h: left.hours, m: left.minutes });

  const mineCards = STAFF_PROFESSIONS.map((p) => {
    const s = stateOf(state.professions, p);
    if (!s) return null;
    if (!s.unlocked) {
      return (
        <div key={p} className={`${CARD} opacity-80`}>
          <Head p={p} t={t} dim />
          <p className="flex items-center gap-1.5 text-xs font-semibold text-navy-soft"><Icon name="lock" className="h-3.5 w-3.5" />{t('staff.lockedFrom', { league: t(`league.${s.unlockLeague}`) })}</p>
        </div>
      );
    }
    if (!s.member) {
      return (
        <div key={p} className={CARD}>
          <Head p={p} t={t} />
          <div><StatusBadge label={t('staff.vacant')} /></div>
          <div className="mt-auto"><GoMarket profession={p} label={t('staff.hire')} /></div>
        </div>
      );
    }
    const m = s.member;
    return (
      <div key={p} className={CARD}>
        <Head p={p} t={t} />
        <Person p={m} />
        <Experience value={m.experience} t={t} />
        <Salary amount={m.weeklySalary} t={t} locale={locale} />
        <p className="text-2xs text-navy-muted">{t('staff.workedWeeks', { n: m.workedWeeks })}</p>
        <div className="mt-auto">
          <DismissControl memberId={m.id} person={line(m)} labels={labels} demo={demo}
            texts={{ button: t('staff.dismiss'), title: t('staff.dlgDismissTitle', { name: full(m) }), text: t('staff.dlgDismissText'), warning: t('staff.dlgFinal', { name: full(m) }), confirm: t('staff.dlgConfirmDismiss') }} />
        </div>
      </div>
    );
  });

  const offerCard = (p: StaffProfession, o: StaffOffer): ReactNode => {
    const cur = stateOf(state.professions, p)?.member ?? null;
    return (
      <div key={o.id} className={CARD}>
        <Person p={o} />
        <p className="flex items-center gap-1.5 text-xs font-semibold text-teal-dark"><Icon name={ICON[p]} className="h-3.5 w-3.5" />{t(`staff.prof.${p}`)}</p>
        <Experience value={o.experience} t={t} />
        <Salary amount={o.weeklySalary} t={t} locale={locale} />
        <div className="mt-auto">
          {cur ? (
            <HireControl offerId={o.id} mode="swap" next={line(o)} current={line(cur)} diff={signed(costDifference(cur.weeklySalary, o.weeklySalary), locale)} labels={labels} demo={demo}
              texts={{ button: t('staff.swap'), title: t('staff.dlgSwapTitle'), text: t('staff.dlgSwapText'), confirm: t('staff.dlgConfirmSwap'), warning: t('staff.dlgFinal', { name: full(cur) }) }} />
          ) : (
            <HireControl offerId={o.id} mode="hire" next={line(o)} labels={labels} demo={demo}
              texts={{ button: t('staff.hireShort'), title: t('staff.dlgHireTitle', { name: full(o) }), text: t('staff.dlgHireText'), confirm: t('staff.dlgConfirmHire') }} />
          )}
        </div>
      </div>
    );
  };

  const panels: Record<string, ReactNode> = {};
  for (const p of unlockedIds) {
    const offers = offersFor(state.market, p);
    const used = Math.max(0, 3 - offers.length);
    panels[p] = (
      <div className="space-y-2">
        <div className="grid gap-3 md:grid-cols-3">
          {offers.map((o) => offerCard(p, o))}
          {Array.from({ length: used }, (_, i) => (
            <div key={`used-${i}`} className="flex items-center justify-center rounded-card border border-dashed border-line bg-surface p-3.5 text-center text-xs text-navy-muted">{t('staff.marketUsed')}</div>
          ))}
        </div>
        {offers.length === 0 && used === 0 && <p className="text-xs text-navy-muted">{t('staff.marketNone')}</p>}
      </div>
    );
  }

  const market = (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-2 rounded-card border border-line bg-card px-3.5 py-2.5 shadow-card">
        <p className="flex items-center gap-1.5 text-sm font-bold text-navy"><Icon name="calendar" className="h-4 w-4 text-teal" />{t('staff.marketRefresh', { time: refresh })}</p>
        <p className="text-2xs text-navy-muted">{t('staff.marketRule')}</p>
      </div>
      <p className="text-xs text-navy-soft">{t('staff.marketHint')}</p>
      <ProfessionPicker ariaLabel={t('staff.marketPick')} items={unlockedIds.map((p) => ({ id: p, label: t(`staff.prof.${p}`), icon: ICON[p] }))} panels={panels} />
    </div>
  );

  const first = unlockedIds.includes(initialProfession as StaffProfession) ? (initialProfession as string) : (unlockedIds[0] ?? 'coach');
  return (
    <div className="space-y-3">
      <PageHeader icon={<Icon name="staff" className="h-4.5 w-4.5" />} title={t('nav.staff')} subtitle={t('staff.subtitle')} />
      {demo && <p className="rounded-lg border border-dashed border-warn bg-warn/10 px-3 py-2 text-xs font-semibold text-warn">{t('staff.demoBanner')}</p>}
      {state.events.length > 0 && (
        <div role="status" className="rounded-card border border-warn bg-warn/10 p-3.5">
          <h2 className="flex items-center gap-1.5 text-sm font-bold text-warn"><Icon name="bell" className="h-4 w-4" />{t('staff.noticeTitle')}</h2>
          <ul className="mt-1.5 space-y-1 text-xs text-navy">
            {state.events.map((e) => <li key={e.id}>{t('staff.noticeText', { league: t(`league.${e.league}`), profession: t(`staff.prof.${e.profession}`), name: full(e) })}</li>)}
          </ul>
          <div className="mt-2"><NoticeAck label={t('staff.noticeOk')} demo={demo} /></div>
        </div>
      )}
      <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
        <SummaryCard icon={<Icon name="staff" className="h-4.5 w-4.5" />} label={t('staff.sumEmployees')} value={state.summary.employees} />
        <SummaryCard icon={<Icon name="building" className="h-4.5 w-4.5" />} label={t('staff.sumProfessions')} value={`${state.summary.availableProfessions} / ${STAFF_PROFESSIONS.length}`} />
        <SummaryCard icon={<Icon name="coin" className="h-4.5 w-4.5" />} label={t('staff.sumWeeklyCost')} value={money(state.summary.weeklyCost, locale)} />
      </div>
      <p className="flex items-start gap-2 text-xs text-navy-soft"><StatusBadge label={t('staff.prelimTag')} tone="warn" /><span>{t('staff.prelimNote')}</span></p>
      <StaffUi initialTab={initialTab} initialProfession={first}>
        <StaffTabs ariaLabel={t('staff.tabsLabel')} labels={{ mine: t('staff.tabMine'), market: t('staff.tabMarket') }}
          mine={<div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">{mineCards}</div>} market={market} />
      </StaffUi>
    </div>
  );
}
