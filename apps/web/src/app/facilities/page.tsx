import { getServerDictionary } from '@/i18n/server';
import { isAdmin } from '@/lib/admin/auth';
import { getMyFacilities, getFacilityCaps, getMyLeague, getEffectiveFacilities, getUpgradesEnabled } from '@/lib/facilities/repository';
import { academyTrainingBonus } from '@/lib/academy/config';
import { loadAcademyState } from '@/lib/academy/repository';
import { FoundAcademyButton } from '@/components/academy/TeamUi';
import { SectionCard } from '@/components/ui/SectionCard';
import {
  TECHNICAL_RISK_REDUCTION, TEAM_CENTER_RIDER_CAPACITY, TEAM_CENTER_STAFF_CAPACITY,
  upgradePrice, effectLevelOf, MAX_FACILITY_LEVEL, TEAM_CENTER_LEVEL_LEAD, type FacilityId, type FacilityLevel,
} from '@/lib/facilities/config';
import { scoutingAccuracyLabelKey } from '@/lib/facilities/scouting';
import { AppShell } from '@/components/AppShell';
import { Icon } from '@/components/ui/Icon';
import { PageHeader } from '@/components/ui/PageHeader';
import { FacilityCard, type FacilityCardProps } from '@/components/facilities/FacilityCard';

/**
 * Real local assets only — verified to exist under public/ground/.
 */
const FACILITY_META: Record<FacilityId, { icon: string; nameKey: string; descKey: string; image: string | null }> = {
  training: { icon: 'chart', nameKey: 'facilities.trainingCenter', descKey: 'facilities.trainingDesc', image: '/ground/training.png' },
  recovery: { icon: 'heart', nameKey: 'facilities.recoveryCenter', descKey: 'facilities.recoveryDesc', image: '/ground/regeneracne.png' },
  scouting: { icon: 'search', nameKey: 'facilities.scoutingDept', descKey: 'facilities.scoutingDesc', image: '/ground/scouting.png' },
  technical: { icon: 'cog', nameKey: 'facilities.technicalFacility', descKey: 'facilities.technicalDesc', image: '/ground/technicke.png' },
  teamCenter: { icon: 'team', nameKey: 'facilities.teamCenter', descKey: 'facilities.teamCenterDesc', image: '/ground/timove.png' },
  academy: { icon: 'sprout', nameKey: 'facilities.academy', descKey: 'facilities.academyDesc', image: null },
};

/** Card render order — Zázemie UI redesign V2 (see the chat report, item 3). */
const FACILITY_ORDER: readonly FacilityId[] = ['training', 'recovery', 'scouting', 'technical', 'teamCenter', 'academy'];

function pct(v: number): number {
  return Math.round(v * 100);
}

/**
 * Zázemie — a single page (no per-facility detail routes, no Bike Service
 * section, no "Ako funguje Zázemie" info panel — both removed in the
 * Zázemie UI redesign V2, see the chat report: this page is now just a
 * header + 5 compact facility cards). All effect numbers still come from
 * lib/facilities/config.ts (the one canonical source, UNCHANGED — this is
 * a visual/UX redesign only, no game-logic/economy change); all
 * level/cap state comes from lib/facilities/repository.ts, which defers
 * every real cap/bypass decision to the server (upgrade_facility(), see
 * supabase/schema.sql).
 */
export default async function FacilitiesPage() {
  const { t, locale } = await getServerDictionary();
  const [facilities, league, admin, upgradesEnabled, academy] = await Promise.all([getMyFacilities(), getMyLeague(), isAdmin(), getUpgradesEnabled(), loadAcademyState()]);
  const caps = await getFacilityCaps(league, facilities);
  const effective = getEffectiveFacilities(facilities, caps);

  /**
   * Current-effect title/subtitle per facility — Training Center AND
   * Recovery Center CLOSE-OUT (see the chat report): purely qualitative,
   * level-driven identity text, NEVER the internal multiplier or any
   * percentage (Training Center item 12 / Recovery Center item 15 —
   * "Nezobrazuj +5% / +10% / +15% / +20%"). Neither needs rider data — the
   * text names what the LEVEL itself specializes in / provides, not the
   * viewing player's own rider. Training Center's L1 has no subtitle (no
   * age specialization yet); Recovery Center has a subtitle at every level
   * including L1. Every other facility keeps its existing single-line
   * canonical effect text as the title, unchanged.
   */
  function currentEffect(id: FacilityId, level: FacilityLevel): { title: string; subtitle: string | null } {
    if (id === 'academy') return { title: t('facilities.academyEffect', { pct: pct(academyTrainingBonus(level)) }), subtitle: null };
    // The existing effects are defined for five steps; the 1–15 level is mapped onto a step (owner O-A1, temporary).
    const step = effectLevelOf(level);
    if (id === 'training') {
      const title = t(`facilities.trainingIdentity.l${step}`);
      const subtitle = step === 1 ? null : t(`facilities.trainingIdentitySub.l${step}`);
      return { title, subtitle };
    }
    if (id === 'recovery') {
      return { title: t(`facilities.recoveryIdentity.l${step}`), subtitle: t(`facilities.recoveryIdentitySub.l${step}`) };
    }
    if (id === 'scouting') return { title: t(scoutingAccuracyLabelKey(level)), subtitle: null };
    if (id === 'technical') return { title: t('facilities.technicalEffect', { pct: pct(TECHNICAL_RISK_REDUCTION[step]) }), subtitle: null };
    return { title: t('facilities.teamCenterEffect', { riders: TEAM_CENTER_RIDER_CAPACITY[step], staff: TEAM_CENTER_STAFF_CAPACITY[step] }), subtitle: null };
  }

  /**
   * Training Center's and Recovery Center's upgrade-modal "next effect"
   * text is a dedicated per-transition "what this unlocks" sentence (see
   * the chat report), not the generic currentEffect() of the target level
   * — the modal may say what's unlocked without repeating the identity
   * title. Every other facility keeps using the generic effectFlat() below,
   * unchanged.
   */
  function trainingUnlockText(fromStoredLevel: FacilityLevel): string {
    if (effectLevelOf(fromStoredLevel + 1) === effectLevelOf(fromStoredLevel)) return t('facilities.noNewEffect');
    return t(`facilities.trainingUnlock.l${effectLevelOf(fromStoredLevel)}`);
  }
  function recoveryUnlockText(fromStoredLevel: FacilityLevel): string {
    if (effectLevelOf(fromStoredLevel + 1) === effectLevelOf(fromStoredLevel)) return t('facilities.noNewEffect');
    return t(`facilities.recoveryUnlock.l${effectLevelOf(fromStoredLevel)}`);
  }

  function effectFlat(id: FacilityId, level: FacilityLevel): string {
    if (id !== 'academy' && effectLevelOf(level) === effectLevelOf(level - 1)) return t('facilities.noNewEffect');
    const { title, subtitle } = currentEffect(id, level);
    return subtitle ? `${title} — ${subtitle}` : title;
  }

  const cardLabels = {
    levelLabel: t('facilities.levelLabel'),
    currentEffect: t('facilities.currentEffect'),
    nextEffect: t('facilities.nextEffect'),
    levelTransition: t('facilities.levelTransition'),
    priceLabel: t('facilities.price'),
    priceProvisional: t('facilities.priceProvisional'),
    upgradeCta: t('facilities.upgradeCta'),
    maxLevel: t('facilities.maxLevel'),
    cancel: t('facilities.cancel'),
    confirmUpgrade: t('facilities.confirmUpgrade'),
    upgrading: t('facilities.upgrading'),
    upgradeError: t('facilities.upgradeError'),
    devOverrideBadge: t('facilities.devOverrideBadge'),
    storedLevelNote: t('facilities.storedLevelNote'),
  };

  // Upgrades are blocked for every manager until the economy exists (owner O-A5; admin users are exempt, the database checks it again).
  const upgradesLocked = !upgradesEnabled && !admin;

  // The academy building: only for a manager who FOUNDED the academy and whose league has one (or who still has juniors after a relegation).
  // Rookie and not-founded managers see no academy card; a manager that can found it sees the founding card instead (voluntary, free of conditions).
  const showAcademyCard = academy.enabled && academy.founded && (academy.kind !== null || academy.active_juniors > 0);
  const cards: FacilityCardProps[] = FACILITY_ORDER.filter((id) => id !== 'academy' || showAcademyCard).map((id) => {
    const storedLevel = facilities[id];
    const effectiveLevel = effective[id];
    const cap = caps[id];
    const atMax = storedLevel >= MAX_FACILITY_LEVEL;
    const academyUnavailable = id === 'academy' && league === 'rookie' && !admin;
    const locked = upgradesLocked || academyUnavailable || (!atMax && storedLevel >= cap);
    const name = t(FACILITY_META[id].nameKey);
    const effect = currentEffect(id, effectiveLevel);

    // Which limit is actually binding right now: whichever of the two caps
    // is lower is why `cap` has the value it does (see computeFacilityCaps
    // in lib/facilities/capMath.ts — cap is always the min of both). Works
    // unchanged for an admin/dev override too, since getFacilityCaps()
    // already folds the override into the league cap before caps are
    // computed.
    let lockedReason: string | null = null;
    if (academyUnavailable) {
      lockedReason = t('facilities.academyNeedsLeague');
    } else if (upgradesLocked) {
      lockedReason = t('facilities.upgradesLocked');
    } else if (locked) {
      const nextLevel = storedLevel + 1;
      const teamCenterCap = id === 'teamCenter' || id === 'academy' ? MAX_FACILITY_LEVEL : Math.min(MAX_FACILITY_LEVEL, facilities.teamCenter + TEAM_CENTER_LEVEL_LEAD);
      const isTeamCenterBound = id !== 'teamCenter' && id !== 'academy' && teamCenterCap === cap;
      lockedReason = isTeamCenterBound
        ? t('facilities.lockedTeamCenter', { level: nextLevel })
        : t('facilities.lockedLeague', { level: nextLevel });
    }

    return {
      id,
      icon: FACILITY_META[id].icon,
      image: FACILITY_META[id].image,
      name,
      description: t(FACILITY_META[id].descKey),
      storedLevel,
      effectiveLevel,
      cap,
      currentEffectTitle: effect.title,
      currentEffectSubtitle: effect.subtitle,
      nextEffectText: atMax ? null : (
        id === 'training' ? trainingUnlockText(storedLevel)
        : id === 'recovery' ? recoveryUnlockText(storedLevel)
        : effectFlat(id, (storedLevel + 1) as FacilityLevel)
      ),
      price: atMax ? null : upgradePrice(id, storedLevel) ?? null,
      upgradesLocked: upgradesLocked || academyUnavailable,
      lockedReason,
      devOverrideActive: admin && league === 'rookie' && cap > 3,
      labels: {
        ...cardLabels,
        confirmTitle: t('facilities.confirmTitle', { name, level: atMax ? storedLevel : storedLevel + 1 }),
      },
    };
  });

  return (
    <AppShell activeId="facilities" locale={locale}>
      <div className="space-y-2.5">
        <PageHeader icon={<Icon name="building" className="h-4.5 w-4.5" />} title={t('nav.facilities')} subtitle={t('facilities.subtitle')} />

        <div className="grid grid-cols-1 gap-2.5 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-5">
          {cards.map((card) => <FacilityCard key={card.id} {...card} />)}
          {academy.enabled && academy.can_found && academy.kind && (
            <SectionCard icon="sprout" tone="tint" title={t('facilities.academy')}>
              <div className="min-w-0 space-y-3 p-3.5">
                <p className="text-xs text-navy-soft">{t('facilities.academyFoundText', { kind: academy.kind.toUpperCase() })}</p>
                <FoundAcademyButton label={t('team.found', { kind: academy.kind.toUpperCase() })} working={t('academy.working')} error={t('team.foundError')} />
              </div>
            </SectionCard>
          )}
        </div>
      </div>
    </AppShell>
  );
}
