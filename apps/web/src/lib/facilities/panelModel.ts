/**
 * Zázemie — čistý model panelov (bez I/O, testovateľný): ktoré úrovne hráč vidí, čo bráni ďalšiemu vylepšeniu a ako sa rozlišuje
 * vybudovaná a efektívna úroveň. Nepridáva žiadne herné pravidlo: limity počíta computeFacilityCaps() (capMath.ts), ktoré zrkadlí
 * databázovú funkciu upgrade_facility(); tu sa iba rozhoduje o ZOBRAZENÍ.
 */
import { MAX_FACILITY_LEVEL, TEAM_CENTER_LEVEL_LEAD, type FacilityId, type FacilityLevel } from './config';
import { computeFacilityCaps } from './capMath';

/** Budovy zobrazené na stránke (Skauting bol zo zázemia zrušený; typ FacilityId ho kvôli databáze ešte nesie). */
export type PanelBuilding = Exclude<FacilityId, 'scouting'>;
export const PANEL_ORDER: readonly PanelBuilding[] = ['teamCenter', 'training', 'recovery', 'technical', 'academy'];

/** Najvyššia úroveň, ktorú hráč v danej lige vidí (ligový strop; adminský override ho zdvihne na 15). Mimo nej sa nič nezobrazuje. */
export function visibleMax(leagueCap: number): number {
  return Math.min(MAX_FACILITY_LEVEL, Math.max(1, Math.floor(leagueCap)));
}

export type UpgradeState =
  | { kind: 'available'; from: number; to: number }
  /** Vybudované je už ligové maximum (v Elite = 15). */
  | { kind: 'leagueMax' }
  /** Liga by ďalšiu úroveň ešte dovolila, ale Tímové centrum nie: treba najprv vylepšiť Tímové centrum. */
  | { kind: 'teamCenterLimit'; allowedMax: number };

/** Môže hráč túto budovu vylepšiť (nezohľadňuje vypnutú ekonomiku/flagy — tie rieši stránka zvlášť). */
export function upgradeState(id: PanelBuilding, built: number, leagueCap: number, teamCenterBuilt: number): UpgradeState {
  const lc = visibleMax(leagueCap);
  if (built >= lc) return { kind: 'leagueMax' };
  const caps = computeFacilityCaps(lc as FacilityLevel, teamCenterBuilt as FacilityLevel);
  if (built >= caps[id]) return { kind: 'teamCenterLimit', allowedMax: caps[id] };
  return { kind: 'available', from: built, to: built + 1 };
}

/** Najvyššia úroveň závislých budov (Tréning, Regenerácia, Technické zázemie) pri danej úrovni Tímového centra, orezaná ligou. */
export function dependentMax(leagueCap: number, teamCenterLevel: number): number {
  return Math.min(visibleMax(leagueCap), Math.min(MAX_FACILITY_LEVEL, teamCenterLevel + TEAM_CENTER_LEVEL_LEAD));
}

export interface LevelView {
  /** Účinná úroveň (podľa nej sa počítajú účinky a plní ukazovateľ). */
  effective: number;
  built: number;
  /** Počet segmentov ukazovateľa = ligové maximum. */
  segments: number;
  /** Vybudovaná úroveň je vyššia než účinná (po zostupe): hráč o úrovne neprišiel, len sa dočasne neuplatňujú. */
  builtAboveEffective: boolean;
}

export function levelView(built: number, effective: number, leagueCap: number): LevelView {
  const segments = visibleMax(leagueCap);
  const eff = Math.min(effective, segments);
  return { effective: eff, built, segments, builtAboveEffective: built > eff };
}
