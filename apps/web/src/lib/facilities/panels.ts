/**
 * Zázemie (v0.2.12) — čisté skladanie panelov pre stránku /facilities (bez I/O, testovateľné pre všetky ligy a scenáre).
 * Z uložených úrovní, ligy a príznakov vyrobí hotové texty panelov. Nepridáva žiadne herné pravidlo: limity počíta panelModel/capMath
 * (zrkadlo databázovej upgrade_facility()), bonusy dáva spoločný zdroj designBonus.ts a nefunkčné bonusy označí ako „Plánované".
 */
import type { FacilityPanelLabels, FacilityPanelProps, EffectRowView, UpgradeView } from '@/components/facilities/FacilityPanel';
import { effectLevelOf, upgradePrice, type FacilityLevel } from './config';
import { effectValues, formatEffect, type EffectBuilding } from './designBonus';
import { dependentMax, levelView, upgradeState, visibleMax, type PanelBuilding } from './panelModel';
import { maxFacilityLevel, type LeagueId } from '../leagues';
import type { AcademyState } from '../academy/model';
import { ACADEMY_CAPACITY } from '../academy/config';

type Tr = (key: string, vars?: Record<string, string | number>) => string;

export interface PanelsInput {
  t: Tr;
  locale: string;
  league: LeagueId;
  admin: boolean;
  upgradesEnabled: boolean;
  /** Vybudované (uložené) a účinné úrovne; účinná = min(vybudovaná, limit). */
  built: Record<PanelBuilding, number>;
  effective: Record<PanelBuilding, number>;
  academy: AcademyState;
}

export interface PanelsOutput {
  panels: FacilityPanelProps[];
  /** Karta na založenie akadémie (iba ak ju hráč môže založiť a ešte ju nezaložil). */
  foundAcademyKind: string | null;
}

const META: Record<PanelBuilding, { icon: string; nameKey: string; descKey: string }> = {
  teamCenter: { icon: 'team', nameKey: 'facilities.teamCenter', descKey: 'facilities.teamCenterDesc' },
  training: { icon: 'chart', nameKey: 'facilities.trainingCenter', descKey: 'facilities.trainingDesc' },
  recovery: { icon: 'heart', nameKey: 'facilities.recoveryCenter', descKey: 'facilities.recoveryDesc' },
  technical: { icon: 'cog', nameKey: 'facilities.technicalFacility', descKey: 'facilities.technicalDesc' },
  academy: { icon: 'sprout', nameKey: 'facilities.academy', descKey: 'facilities.academyDesc' },
};

export function buildFacilityPanels(inp: PanelsInput): PanelsOutput {
  const { t, locale, league, admin, built, effective, academy } = inp;
  // Hráč vidí iba úrovne svojej ligy; adminský override (testovanie) zdvihne strop na 15 (databáza ho overuje znova).
  const leagueCap = admin ? 15 : maxFacilityLevel(league);
  const economyLocked = !inp.upgradesEnabled && !admin;
  const tcBuilt = built.teamCenter;
  const devBadge = admin && maxFacilityLevel(league) < 15 ? t('facilities.devOverrideBadge') : null;

  const baseLabels = () => ({
    effects: t('facilities.effectsTitle'), afterUpgrade: t('facilities.afterUpgrade'),
    planned: t('facilities.statusPlanned'), active: t('facilities.statusActive'),
    upgradeCta: t('facilities.upgradeCta'), leagueMax: t('facilities.leagueMaxReached'),
    compare: t('facilities.compareEffects'), now: t('facilities.now'), next: t('facilities.afterUpgrade'),
    priceLabel: t('facilities.price'), operatingCostChangeLabel: t('facilities.operatingCostChange'),
    cancel: t('facilities.cancel'), confirm: t('facilities.confirmUpgrade'), working: t('facilities.upgrading'),
    error: t('facilities.upgradeError'), devBadge,
  });

  function build(id: PanelBuilding, extra: { effects: EffectRowView[]; notes?: string[]; todayLine?: string | null; blockedReason?: string | null }): FacilityPanelProps {
    const b = built[id];
    const lv = levelView(b, effective[id], leagueCap);
    const st = upgradeState(id, b, leagueCap, tcBuilt);
    const name = t(META[id].nameKey);
    let upgrade: UpgradeView;
    if (st.kind === 'leagueMax') upgrade = { state: 'leagueMax' };
    else if (st.kind === 'teamCenterLimit') upgrade = { state: 'blocked', from: b, to: b + 1, reason: t('facilities.lockedTeamCenter', { max: st.allowedMax, level: b + 1 }) };
    else if (extra.blockedReason) upgrade = { state: 'blocked', from: b, to: st.to, reason: extra.blockedReason };
    else if (economyLocked) upgrade = { state: 'blocked', from: b, to: st.to, reason: t('facilities.upgradesLocked') };
    else upgrade = { state: 'available', from: b, to: st.to };
    const to = upgrade.state === 'leagueMax' ? b : upgrade.to;
    // Cena: žiadna nie je schválená (upgradePrice vracia undefined) -> nič sa nezobrazí.
    const priceNum = upgrade.state === 'leagueMax' ? undefined : upgradePrice(id, b as FacilityLevel);
    return {
      id, icon: META[id].icon, name, description: t(META[id].descKey),
      effective: lv.effective, segments: lv.segments,
      todayLine: extra.todayLine ?? null, effects: extra.effects, notes: extra.notes ?? [],
      upgrade,
      price: priceNum != null ? `${priceNum.toLocaleString(locale)} €` : null,
      operatingCostChange: null, // ekonomika nie je definovaná: žiadne vymyslené sumy
      labels: {
        ...baseLabels(),
        level: t('facilities.levelOf', { level: lv.effective, max: lv.segments }),
        builtNote: lv.builtAboveEffective ? t('facilities.builtNote', { built: lv.built, effective: lv.effective }) : null,
        plannedNote: extra.effects.some((e) => e.status === 'planned') ? t('facilities.plannedNote') : null,
        operatingCost: null, // týždenné prevádzkové náklady sa zobrazia až po aktivácii ekonomiky
        confirmTitle: t('facilities.confirmTitle', { name, level: to }),
        levelTransition: t('facilities.levelTransition', { from: b, to }),
      } satisfies FacilityPanelLabels,
    };
  }

  const labelKey: Record<string, string> = {
    trainingDev: 'facilities.fx.trainingDev', trainingDecline: 'facilities.fx.trainingDecline',
    recoveryEnergy: 'facilities.fx.recoveryEnergy', recoveryFatigue: 'facilities.fx.recoveryFatigue',
    techService: 'facilities.fx.techService', techWait: 'facilities.fx.techWait', techRepair: 'facilities.fx.techRepair',
    academyDev: 'facilities.fx.academyDev',
  };
  /** Účinky na efektívnej úrovni; hodnoty po vylepšení iba ak je ďalšie vylepšenie skutočne dostupné (inak sa jeho bonusy nezobrazujú). */
  function effectRows(id: EffectBuilding): EffectRowView[] {
    const st = upgradeState(id, built[id], leagueCap, tcBuilt);
    const now = effectValues(id, effective[id]);
    const next = st.kind === 'available' ? effectValues(id, st.to) : null;
    return now.map((v, i) => ({
      label: t(labelKey[v.key]), value: formatEffect(v.fraction, v.direction, locale),
      nextValue: next ? formatEffect(next[i].fraction, v.direction, locale) : null, status: v.status,
    }));
  }

  // Tímové centrum: bez kapacít jazdcov a personálu; ukazuje strop závislých budov a (keď bude definovaná) úsporu nákladov.
  const tcState = upgradeState('teamCenter', tcBuilt, leagueCap, tcBuilt);
  const depNow = dependentMax(leagueCap, effective.teamCenter);
  const depNext = tcState.kind === 'available' ? dependentMax(leagueCap, tcState.to) : null;
  const panels: FacilityPanelProps[] = [
    { ...build('teamCenter', {
      effects: [{ label: t('facilities.tcDependentMax'), value: t('facilities.levelShort', { level: depNow }), nextValue: depNext != null && depNext !== depNow ? t('facilities.levelShort', { level: depNext }) : null }],
      notes: [t('facilities.teamCenterRule')],
    }), wide: true },
    build('training', { effects: effectRows('training'), todayLine: t('facilities.todayLine', { text: t(`facilities.trainingIdentity.l${effectLevelOf(effective.training)}`) }) }),
    build('recovery', { effects: effectRows('recovery'), todayLine: t('facilities.todayLine', { text: t(`facilities.recoveryIdentity.l${effectLevelOf(effective.recovery)}`) }) }),
    build('technical', { effects: effectRows('technical'), notes: [t('facilities.technicalVehicle')] }),
  ];

  // Akadémia: iba zakladateľ; v Rookie len ako výnimka pri zostupe s existujúcimi juniormi (academy.kind je v Rookie null). Nezaložená -> karta na založenie.
  const academyHere = academy.enabled && academy.founded && (academy.kind !== null || academy.active_juniors > 0);
  if (academyHere) {
    panels.push({ ...build('academy', {
      effects: effectRows('academy'),
      notes: [t('facilities.academyOccupancy', { count: academy.active_juniors, max: ACADEMY_CAPACITY }), t('facilities.academyIndependent')],
      blockedReason: league === 'rookie' && !admin ? t('facilities.academyNeedsLeague') : null,
    }), wide: true });
  }
  const foundAcademyKind = academy.enabled && academy.can_found && academy.kind && !academyHere ? academy.kind : null;
  return { panels, foundAcademyKind };
}

export { visibleMax };
