import type { Locale } from '@/i18n/config';
import { Icon } from '@/components/ui/Icon';
import { PageHeader } from '@/components/ui/PageHeader';
import { SummaryCard } from '@/components/ui/SummaryCard';
import { SectionCard } from '@/components/ui/SectionCard';
import { EmptyState } from '@/components/ui/EmptyState';
import { ProgressBar } from '@/components/ui/ProgressBar';
import { StatusBadge } from '@/components/ui/StatusBadge';
import { CountryFlag } from '@/components/ui/CountryFlag';
import { TOURS } from '@/data/tours';
import type { AcademyDepartures, AcademyJunior, AcademyJuniorDeparture, AcademyOffer, AcademyOverview, AcademyRaces } from '@/lib/academy/model';
import { attributesOf, revealGroups, sparklinePoints, type RevealGroup } from '@/lib/academy/view';
import { OfferActions, ReleaseButton, SuccessorButton, type ActionLabels } from './AcademyActions';
import { GoMainFacilities } from './TeamUi';

type T = (key: string, vars?: Record<string, string | number>) => string;

const dateTime = (iso: string, locale: Locale) =>
  new Intl.DateTimeFormat(locale, { weekday: 'short', day: 'numeric', month: 'numeric', hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Bratislava' }).format(new Date(iso));
const dateOnly = (iso: string, locale: Locale) =>
  new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'numeric', year: 'numeric', timeZone: 'Europe/Bratislava' }).format(new Date(iso));

function Stars({ n, label }: { n: number; label: string }) {
  return <span className="text-sm tracking-wider text-teal" role="img" aria-label={`${label}: ${n}/5`}>{'★'.repeat(n)}<span className="text-line">{'★'.repeat(5 - n)}</span></span>;
}

function OvrLine({ junior }: { junior: AcademyJunior }) {
  const values = junior.ovr_history.map((h) => h.ovr);
  return (
    <svg viewBox="0 0 120 28" className="h-7 w-28 text-teal" role="img" aria-label={values.join(' → ')}>
      <polyline points={sparklinePoints(values)} fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round" strokeLinecap="round" />
    </svg>
  );
}

function GroupBlock({ group, junior, t, locale, now }: { group: RevealGroup; junior: AcademyJunior; t: T; locale: Locale; now: Date }) {
  const title = t(group.id === 'performance' ? 'academy.groupPerformance' : group.id === 'techniqueTactics' ? 'academy.groupTechniqueTactics' : 'academy.groupDevelopment');
  return (
    <div className="rounded-lg bg-surface px-2.5 py-2">
      <div className="flex flex-wrap items-center justify-between gap-x-2 gap-y-0.5">
        <p className="text-2xs font-bold uppercase tracking-wide text-navy-muted">{title}</p>
        {group.unlocked
          ? <StatusBadge label={t('academy.revealed')} tone="teal" />
          : <span className="flex items-center gap-1 text-2xs font-semibold text-navy-muted"><Icon name="lock" className="h-3 w-3" />{t('academy.revealOn', { date: dateOnly(group.availableAt, locale), days: group.daysLeft })}</span>}
      </div>
      {group.unlocked && group.id !== 'development' && (
        <ul className="mt-1.5 grid grid-cols-1 gap-x-4 gap-y-1 sm:grid-cols-2">
          {attributesOf(group.id, junior.attributes).map((a) => (
            <li key={a.key} className="flex items-center gap-2">
              <span className="w-28 shrink-0 truncate text-2xs text-navy-soft">{t(`attr.${a.key}`)}</span>
              <ProgressBar value={(a.value / 200) * 100} className="flex-1" />
              <span className="w-7 text-right text-2xs font-bold tabular-nums text-navy">{a.value}</span>
            </li>
          ))}
        </ul>
      )}
      {group.unlocked && group.id === 'development' && junior.development && (
        <div className="mt-1.5 space-y-1">
          <p className="flex items-center justify-between text-2xs text-navy-soft">{t('academy.potentialEstimate')}<Stars n={junior.development.potential_stars} label={t('academy.potentialEstimate')} /></p>
          <p className="flex items-center justify-between text-2xs text-navy-soft">{t('academy.trainabilityEstimate')}
            <span className="font-bold text-navy">{t(`academy.trainability${junior.development.trainability_band === 'low' ? 'Low' : junior.development.trainability_band === 'medium' ? 'Medium' : 'High'}`)}</span></p>
          <p className="text-2xs italic text-navy-muted">{t('academy.estimateNote')}</p>
        </div>
      )}
    </div>
  );
}

function JuniorCard({ junior, departure, hasSuccessor, t, locale, now, demo, labels }: { junior: AcademyJunior; departure?: AcademyJuniorDeparture; hasSuccessor: boolean; t: T; locale: Locale; now: Date; demo: boolean; labels: ActionLabels }) {
  const name = `${junior.first_name} ${junior.surname}`;
  const groups = revealGroups(junior, now);
  return (
    <SectionCard icon="rider" title={<span className="flex items-center gap-2 normal-case"><CountryFlag iso2={junior.country_iso2} name={junior.country_name} />{name}</span>}
      action={<span className="flex items-center gap-1.5">{departure?.is_successor && <StatusBadge label={t('academy.successorBadge')} tone="warn" />}<StatusBadge label={junior.kind.toUpperCase()} tone="teal" /></span>}>
      <div className="min-w-0 space-y-3 p-3.5">
        <div className="flex flex-wrap items-center gap-x-5 gap-y-2">
          <div><p className="text-2xs uppercase tracking-wide text-navy-muted">{t('academy.age')}</p><p className="text-lg font-bold tabular-nums text-navy">{junior.age}</p></div>
          <div><p className="text-2xs uppercase tracking-wide text-navy-muted">{t('academy.ovr')}</p><p className="text-lg font-bold tabular-nums text-navy">{junior.ovr}</p></div>
          <div className="min-w-0"><p className="text-2xs uppercase tracking-wide text-navy-muted">{t('academy.ovrHistory')}</p><OvrLine junior={junior} /></div>
          <p className="ml-auto text-xs font-semibold text-teal-dark">{t('academy.stayDay', { n: junior.days_in_academy + 1 })}</p>
        </div>
        {departure && (
          <div className="space-y-0.5 rounded-lg bg-surface px-2.5 py-2 text-2xs text-navy-soft">
            <p className="font-semibold text-navy">{t('academy.leavesAt', { date: dateOnly(departure.leaves_at, locale), age: departure.leaves_age })}</p>
            {!departure.is_successor && <p>{t('academy.leavesAtSuccessor', { date: dateOnly(departure.leaves_at_as_successor, locale) })}</p>}
            {departure.over_category_limit && <p className="font-semibold text-warn">{t('academy.overLimitNote')}</p>}
          </div>
        )}
        <div className="space-y-2">{groups.map((g) => <GroupBlock key={g.id} group={g} junior={junior} t={t} locale={locale} now={now} />)}</div>
        <div className="flex flex-wrap justify-end gap-2">
          {departure && <SuccessorButton riderId={junior.id} name={name} isSuccessor={departure.is_successor} hasOther={hasSuccessor && !departure.is_successor} demo={demo} labels={labels} />}
          <ReleaseButton riderId={junior.id} name={name} demo={demo} labels={labels} />
        </div>
      </div>
    </SectionCard>
  );
}

function OfferCard({ offer, t, locale, full, demo, labels }: { offer: AcademyOffer; t: T; locale: Locale; full: boolean; demo: boolean; labels: ActionLabels }) {
  const name = `${offer.first_name} ${offer.surname}`;
  return (
    <SectionCard icon="sprout" tone="tint" title={t('academy.offerTitle')} action={<StatusBadge label={offer.kind.toUpperCase()} tone="teal" />}>
      <div className="min-w-0 space-y-3 p-3.5">
        <div className="flex flex-wrap items-center gap-x-6 gap-y-2">
          <p className="flex items-center gap-2 text-base font-bold text-navy"><CountryFlag iso2={offer.country_iso2} name={offer.country_name} />{name}</p>
          <div><p className="text-2xs uppercase tracking-wide text-navy-muted">{t('academy.age')}</p><p className="text-lg font-bold tabular-nums text-navy">{offer.age}</p></div>
          <div><p className="text-2xs uppercase tracking-wide text-navy-muted">{t('academy.ovr')}</p><p className="text-lg font-bold tabular-nums text-navy">{offer.ovr}</p></div>
        </div>
        <p className="text-2xs text-navy-soft">{t('academy.offerHidden')}</p>
        <p className="text-2xs font-semibold text-teal-dark">{t('academy.offerValid', { date: dateTime(offer.valid_until, locale) })}</p>
        <OfferActions offerId={offer.id} name={name} full={full} demo={demo} labels={labels} />
      </div>
    </SectionCard>
  );
}

const tourName = (id: string) => TOURS.find((x) => x.id === id)?.name ?? id;

function UpcomingList({ races, t, locale }: { races: AcademyRaces; t: T; locale: Locale }) {
  if (!races.enabled || races.upcoming.length === 0) return <EmptyState compact icon="calendar" title={t('academy.calendarNoneTitle')} text={t('academy.calendarNoneText')} />;
  return (
    <ul className="space-y-1" aria-label={t('academy.racesUpcoming')}>
      {races.upcoming.map((u) => (
        <li key={u.tour_id} className="flex flex-wrap items-center justify-between gap-x-3 gap-y-0.5 rounded-lg bg-surface px-2.5 py-2 text-xs text-navy">
          <span className="font-semibold">{tourName(u.tour_id)}</span>
          <span className="text-navy-soft">{t('academy.racesStarts', { date: dateOnly(u.starts_at, locale), n: u.juniors })}</span>
        </li>
      ))}
    </ul>
  );
}

function ResultsList({ races, t, limit }: { races: AcademyRaces; t: T; limit?: number }) {
  if (!races.enabled) return null;
  const rows = limit ? races.results.slice(0, limit) : races.results;
  if (rows.length === 0) return <EmptyState compact icon="trophy" title={t('academy.racesNoneTitle')} text={t('academy.racesNoneText')} />;
  return (
    <ul className="space-y-1" aria-label={t('academy.racesResults')}>
      {rows.map((r) => (
        <li key={`${r.junior_id}-${r.season_id}-${r.tour_id}`} className="space-y-1.5 rounded-lg bg-surface px-2.5 py-2 text-xs text-navy">
          <div className="flex flex-wrap items-center gap-x-3 gap-y-0.5">
            <span className="min-w-0 flex-1 font-semibold">{r.first_name} {r.last_name} · {tourName(r.tour_id)} · {r.kind.toUpperCase()}</span>
            {r.final && r.position !== null && r.participants !== null
              ? <span className="tabular-nums"><span className="text-navy-muted">{t('academy.racesOverall')}: </span>{t('academy.racesPlace', { pos: r.position, of: r.participants })}</span>
              : null}
            <StatusBadge label={t(`academy.raceStatus.${r.status}`)} tone="teal" />
            <span className="font-semibold tabular-nums text-teal-dark">{t('academy.racesExperience', { n: r.experience_gained })}</span>
          </div>
          {r.final
            ? r.stages.length > 0 && (
                <ul className="flex flex-wrap gap-1" aria-label={t('academy.racesStages')}>
                  {r.stages.map((st) => (
                    <li key={st.n} title={t(`academy.stageDifficulty.${st.difficulty}`)} className="rounded bg-card px-1.5 py-0.5 text-2xs tabular-nums text-navy-soft">
                      {t('academy.racesStageLabel', { n: st.n })} <span className="font-bold text-navy">{st.position}.</span> <span className="text-navy-muted">{t(`academy.stageDifficulty.${st.difficulty}`)}</span>
                    </li>
                  ))}
                </ul>
              )
            : <p className="text-2xs italic text-navy-muted">{t('academy.racesPending', { n: r.pending })}</p>}
        </li>
      ))}
    </ul>
  );
}

/** Junior Tours (stage 5): automatic starts of the real juniors, no manual registration, tactics or live simulation; no computer-controlled riders exist. */
function RacesSection({ races, t, locale, part }: { races: AcademyRaces; t: T; locale: Locale; part: 'upcoming' | 'results' | 'latest' }) {
  if (!races.enabled) return null;
  const title = part === 'upcoming' ? t('academy.calendarTitle') : part === 'latest' ? t('academy.latestResults') : t('academy.racesTitle');
  return (
    <SectionCard icon={part === 'upcoming' ? 'calendar' : 'trophy'} title={title}>
      <div className="min-w-0 space-y-3 p-3.5">
        <p className="text-2xs text-navy-soft">{part === 'upcoming' ? t('academy.calendarRule') : t('academy.racesRule')}</p>
        {part === 'upcoming' ? <UpcomingList races={races} t={t} locale={locale} /> : <ResultsList races={races} t={t} limit={part === 'latest' ? 3 : undefined} />}
        {part !== 'latest' && <p className="text-2xs italic text-navy-muted">{t('academy.racesNote')}</p>}
      </div>
    </SectionCard>
  );
}

/** Juniors that left because of the age limit: they wait for the (future) transfer market. Not deleted, no place taken, no penalty. */
function DepartedSection({ departures, t, locale }: { departures: AcademyDepartures; t: T; locale: Locale }) {
  if (!departures.enabled || departures.departed.length === 0) return null;
  return (
    <SectionCard icon="team" title={t('academy.departedTitle')}>
      <div className="min-w-0 space-y-2 p-3.5">
        <p className="text-2xs text-navy-soft">{t('academy.departedText')}</p>
        <ul className="space-y-1">
          {departures.departed.map((d) => (
            <li key={d.junior_id} className="flex flex-wrap items-center gap-x-3 gap-y-0.5 rounded-lg bg-surface px-2.5 py-2 text-xs text-navy">
              <span className="flex min-w-0 flex-1 items-center gap-2 font-semibold"><CountryFlag iso2={d.country_iso2} name={d.country_name} />{d.first_name} {d.last_name}</span>
              <span className="text-navy-soft">{t('academy.departedRow', { age: d.age, ovr: d.ovr, date: dateOnly(d.left_at, locale) })}</span>
              <StatusBadge label={t('academy.marketWaiting')} tone="gray" />
            </li>
          ))}
        </ul>
      </div>
    </SectionCard>
  );
}

/** Compact candidate line for the academy home (accept / reject lives on the "Nové talenty" page). */
function CandidateMini({ offer, t, locale }: { offer: AcademyOffer; t: T; locale: Locale }) {
  return (
    <SectionCard icon="sprout" tone="tint" title={t('academy.offerTitle')} action={<StatusBadge label={offer.kind.toUpperCase()} tone="teal" />}>
      <div className="flex min-w-0 flex-wrap items-center gap-x-5 gap-y-2 p-3.5">
        <p className="flex items-center gap-2 text-sm font-bold text-navy"><CountryFlag iso2={offer.country_iso2} name={offer.country_name} />{offer.first_name} {offer.surname}</p>
        <span className="text-xs text-navy-soft">{t('academy.age')}: <b className="text-navy">{offer.age}</b></span>
        <span className="text-xs text-navy-soft">{t('academy.ovr')}: <b className="text-navy">{offer.ovr}</b></span>
        <span className="text-2xs font-semibold text-teal-dark">{t('academy.offerValid', { date: dateTime(offer.valid_until, locale) })}</span>
        <a href="/academy/talents" className="ml-auto text-xs font-semibold text-teal hover:underline">{t('academy.goTalents')}</a>
      </div>
    </SectionCard>
  );
}

/** Short list of the current juniors for the academy home (the full cards are on the "Juniori" page). */
function JuniorsOverview({ juniors, t }: { juniors: AcademyJunior[]; t: T }) {
  return (
    <SectionCard icon="rider" title={t('academy.juniorsTitle')} action={<a href="/academy/juniors" className="text-2xs font-semibold normal-case text-teal hover:underline">{t('academy.goJuniors')}</a>}>
      <ul className="space-y-1 p-3.5">
        {juniors.map((j) => (
          <li key={j.id} className="flex flex-wrap items-center gap-x-4 gap-y-0.5 rounded-lg bg-surface px-2.5 py-2 text-xs text-navy">
            <span className="flex min-w-0 flex-1 items-center gap-2 font-semibold"><CountryFlag iso2={j.country_iso2} name={j.country_name} />{j.first_name} {j.surname}</span>
            <span className="text-navy-soft">{t('academy.age')} {j.age}</span>
            <span className="text-navy-soft">{t('academy.ovr')} <b className="text-navy">{j.ovr}</b></span>
            <StatusBadge label={j.kind.toUpperCase()} tone="teal" />
          </li>
        ))}
      </ul>
    </SectionCard>
  );
}

/** Shared facilities: ONLY information here. Levels are built and upgraded in the main team's Facilities (same database row, no second level). */
function FacilityInfoCard({ data, leagueCap, t, demo }: { data: Extract<AcademyOverview, { enabled: true }>; leagueCap: number; t: T; demo: boolean }) {
  const rows: [string, string][] = [
    [t('academy.infoBuilt'), String(data.built_level)], [t('academy.infoEffective'), String(data.effective_level)], [t('academy.infoLeagueMax'), String(leagueCap)],
    [t('academy.trainingBonus'), `+${data.training_bonus_pct} %`], [t('academy.occupancy'), `${data.occupied}/${data.capacity}`],
  ];
  return (
    <SectionCard icon="building" title={t('academy.infoTitle')}>
      <div className="min-w-0 space-y-3 p-3.5">
        <dl className="grid grid-cols-2 gap-x-4 gap-y-2 sm:grid-cols-5">
          {rows.map(([k, v]) => <div key={k}><dt className="text-2xs uppercase tracking-wide text-navy-muted">{k}</dt><dd className="text-base font-bold tabular-nums text-navy">{v}</dd></div>)}
        </dl>
        <p className="text-2xs text-navy-soft">{t('academy.infoShared')}</p>
        <GoMainFacilities label={t('academy.goFacilities')} demo={demo} />
      </div>
    </SectionCard>
  );
}

export type AcademyPageId = 'home' | 'juniors' | 'races' | 'calendar' | 'talents';
const TITLES: Record<AcademyPageId, string> = { home: 'academy.title', juniors: 'nav.academyJuniors', races: 'nav.races', calendar: 'nav.calendar', talents: 'nav.academyTalents' };

/** One component for the five pages of the academy team (the existing implementation is reused, nothing is duplicated). */
export function AcademyView({ data, page = 'home', leagueCap = 3, races = { enabled: false }, departures = { enabled: false }, t, locale, now, demo = false }: { data: AcademyOverview; page?: AcademyPageId; leagueCap?: number; races?: AcademyRaces; departures?: AcademyDepartures; t: T; locale: Locale; now: Date; demo?: boolean }) {
  const kindSuffix = data.enabled && data.kind ? ` ${data.kind.toUpperCase()}` : '';
  const title = page === 'home' ? `${t('academy.title')}${kindSuffix}` : t(TITLES[page]);
  const header = <PageHeader icon={<Icon name="sprout" className="h-5 w-5" />} title={title} subtitle={t(page === 'home' ? 'academy.subtitle' : `academy.subtitle.${page}`)} />;
  if (!data.enabled) {
    return <div className="min-w-0 space-y-4">{header}<EmptyState icon="sprout" title={t('academy.disabledTitle')} text={t('academy.disabledText')} /></div>;
  }
  const unavailable = !data.available || !data.kind;
  const full = data.occupied >= data.capacity;
  const labels: ActionLabels = {
    accept: t('academy.accept'), reject: t('academy.reject'), release: t('academy.release'), confirm: t('academy.confirm'), cancel: t('academy.cancel'), working: t('academy.working'),
    rejectTitle: t('academy.rejectTitle'), rejectText: t('academy.rejectText'), releaseTitle: t('academy.releaseTitle'), releaseText: t('academy.releaseText'), fullHint: t('academy.fullHint'),
    setSuccessor: t('academy.setSuccessor'), clearSuccessor: t('academy.clearSuccessor'), successorSetTitle: t('academy.successorSetTitle'), successorSetText: t('academy.successorSetText'), successorReplaceText: t('academy.successorReplaceText'), successorClearTitle: t('academy.successorClearTitle'), successorClearText: t('academy.successorClearText'),
    errors: { full: t('academy.err.full'), expired: t('academy.err.expired'), notOpen: t('academy.err.notOpen'), notAvailable: t('academy.err.notAvailable'), generic: t('academy.err.generic') },
  };
  const notice = unavailable && <p role="status" className="rounded-lg bg-warn/10 px-3 py-2 text-xs font-semibold text-warn">{t('academy.notAvailableTitle')} — {t('academy.notAvailableText')} {t('academy.keepJuniors')}</p>;
  const noOffer = <SectionCard icon="sprout" tone="tint" title={t('academy.offerTitle')}><EmptyState compact icon="calendar" title={t('academy.noOfferTitle')} text={t('academy.noOfferText', { date: dateTime(data.next_offer_at, locale) })} /></SectionCard>;
  const juniorCards = data.juniors.length === 0
    ? unavailable ? <EmptyState icon="lock" title={t('academy.notAvailableTitle')} text={t('academy.notAvailableText')} /> : <EmptyState icon="rider" title={t('academy.noJuniorsTitle')} text={t('academy.noJuniorsText')} />
    : <div className="grid min-w-0 gap-3 xl:grid-cols-2">{data.juniors.map((j) => <JuniorCard key={j.id} junior={j} departure={departures.enabled ? departures.juniors.find((d) => d.junior_id === j.id) : undefined} hasSuccessor={departures.enabled && departures.successor_id !== null} t={t} locale={locale} now={now} demo={demo} labels={labels} />)}</div>;
  const summary = (
    <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
      <SummaryCard icon={<Icon name="flag" className="h-5 w-5" />} label={t('academy.type')} value={data.kind ? data.kind.toUpperCase() : '—'} />
      <SummaryCard icon={<Icon name="team" className="h-5 w-5" />} label={t('academy.occupancy')} value={`${data.occupied}/${data.capacity}`} />
      <SummaryCard icon={<Icon name="calendar" className="h-5 w-5" />} label={t('academy.nextCandidate')} value={dateTime(data.next_offer_at, locale)} />
    </div>
  );
  return (
    <div className="min-w-0 space-y-4">
      {header}
      {demo && <p role="status" className="rounded-lg bg-warn/10 px-3 py-2 text-xs font-semibold text-warn">{t('academy.demoNote')}</p>}
      {page === 'home' && (<>
        {summary}
        {notice}
        {!unavailable && (data.offer ? <CandidateMini offer={data.offer} t={t} locale={locale} /> : noOffer)}
        {data.juniors.length > 0 ? <JuniorsOverview juniors={data.juniors} t={t} /> : <>
          <h2 className="text-window uppercase tracking-wide text-teal-dark">{t('academy.juniorsTitle')}</h2>{juniorCards}</>}
        {data.juniors.length > 0 && <RacesSection races={races} t={t} locale={locale} part="latest" />}
        {races.enabled && races.upcoming.length > 0 && <RacesSection races={races} t={t} locale={locale} part="upcoming" />}
        <FacilityInfoCard data={data} leagueCap={leagueCap} t={t} demo={demo} />
      </>)}
      {page === 'juniors' && (<>
        {notice}
        {juniorCards}
        {data.juniors.length > 0 && departures.enabled && <p className="text-2xs text-navy-soft">{t('academy.successorNote')}</p>}
        <DepartedSection departures={departures} t={t} locale={locale} />
      </>)}
      {page === 'races' && <RacesSection races={races} t={t} locale={locale} part="results" />}
      {page === 'calendar' && <RacesSection races={races} t={t} locale={locale} part="upcoming" />}
      {page === 'talents' && (<>
        {notice}
        {unavailable ? null : data.offer ? <OfferCard offer={data.offer} t={t} locale={locale} full={full} demo={demo} labels={labels} /> : noOffer}
        {!unavailable && <p className="text-2xs text-navy-soft">{t('academy.talentsNote', { n: data.capacity })}</p>}
      </>)}
      <p className="text-2xs italic text-navy-muted">{t('academy.testingNote')}</p>
    </div>
  );
}
