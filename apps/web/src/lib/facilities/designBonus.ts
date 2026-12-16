/**
 * Zázemie — SCHVÁLENÁ KRIVKA BONUSOV (v0.2.11, DECISIONS S22/S23) a pracovné maximá budov.
 * Jediný spoločný zdroj NÁVRHOVÝCH bonusov pre rozhranie Zázemia: žiadny panel nepočíta bonus sám.
 *
 * Toto NIE JE herná logika. Produkčné výpočty tréningu, regenerácie, servisu a pretekov (config.ts, SQL) sa tu nemenia a nečítajú.
 * Každý účinok nesie stav: 'active' = už funguje v hre, 'planned' = schválený/pracovný, zatiaľ neimplementovaný (UI ho nesmie
 * vydávať za aktívny). BALANCE_PLACEHOLDER: maximá okrem akadémie sú pracovné hodnoty.
 */
import { MAX_FACILITY_LEVEL } from './config';

/** Podiel maximálneho bonusu podľa EFEKTÍVNEJ úrovne (index 0 = úroveň 1). Tvar krivky akadémie, schválený pre všetky budovy. */
export const BONUS_SHARE_BY_LEVEL: readonly number[] = [
  0, 0.10, 0.20, 0.30, 0.40, 0.50, 0.60, 0.65, 0.70, 0.75, 0.80, 0.85, 0.90, 0.95, 1.00,
];

export function bonusShare(effectiveLevel: number): number {
  const i = Math.min(MAX_FACILITY_LEVEL, Math.max(1, Math.floor(effectiveLevel))) - 1;
  return BONUS_SHARE_BY_LEVEL[i];
}

export type EffectStatus = 'active' | 'planned';
/** Smer účinku: 'up' = bonus (+), 'down' = zníženie (−). */
export type EffectDirection = 'up' | 'down';
export type EffectKey =
  | 'trainingDev' | 'trainingDecline'
  | 'recoveryEnergy' | 'recoveryFatigue'
  | 'techService' | 'techWait' | 'techRepair'
  | 'academyDev';
export type EffectBuilding = 'training' | 'recovery' | 'technical' | 'academy';

export interface EffectDef { key: EffectKey; max: number; direction: EffectDirection; status: EffectStatus }

/** Maximá na úrovni 15 (podiel 100 %). Tréningové centrum a akadémia: schválené; Regeneračné a Technické zázemie: pracovné. */
export const FACILITY_EFFECTS: Record<EffectBuilding, readonly EffectDef[]> = {
  training: [
    { key: 'trainingDev', max: 0.25, direction: 'up', status: 'planned' },
    { key: 'trainingDecline', max: 0.30, direction: 'down', status: 'planned' },
  ],
  recovery: [
    { key: 'recoveryEnergy', max: 0.30, direction: 'up', status: 'planned' },
    { key: 'recoveryFatigue', max: 0.20, direction: 'up', status: 'planned' },
  ],
  technical: [
    { key: 'techService', max: 0.30, direction: 'down', status: 'planned' },
    { key: 'techWait', max: 0.40, direction: 'down', status: 'planned' },
    { key: 'techRepair', max: 0.30, direction: 'down', status: 'planned' },
  ],
  // Rozvojový bonus akadémie už funguje (lib/academy/config.ts ACADEMY_TRAINING_BONUS, tá istá krivka); max +20 %.
  academy: [
    { key: 'academyDev', max: 0.20, direction: 'up', status: 'active' },
  ],
};

export interface EffectValue { key: EffectKey; direction: EffectDirection; status: EffectStatus; /** zlomok 0–1, napr. 0.1625 */ fraction: number }

/** Návrhové účinky budovy na danej EFEKTÍVNEJ úrovni. */
export function effectValues(building: EffectBuilding, effectiveLevel: number): EffectValue[] {
  const share = bonusShare(effectiveLevel);
  return FACILITY_EFFECTS[building].map((d) => ({ key: d.key, direction: d.direction, status: d.status, fraction: d.max * share }));
}

/** "+16,3 %" / "−30 %" (znamienko podľa smeru, najviac 1 desatinné miesto, desatinný oddeľovač podľa jazyka). Nula sa zobrazí bez znamienka: "0 %". */
export function formatEffect(fraction: number, direction: EffectDirection, locale: string): string {
  const pct = Math.round(fraction * 1000) / 10;
  const num = new Intl.NumberFormat(locale, { maximumFractionDigits: 1 }).format(pct);
  if (pct === 0) return `${num} %`;
  return `${direction === 'up' ? '+' : '−'}${num} %`;
}
