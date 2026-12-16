/**
 * SIMULÁCIA BICYKLOV – ČASŤ 1: VÝKONNOSŤ (EXPERIMENT, mimo produkcie).
 * Nič v hre, DB ani pretekovom engine sa nemení. Súbor IMPORTUJE skutočný pretekový engine (`simulateStage`, `BALANCE_V1`,
 * `CANONICAL_REQUIRED_PERFORMANCE`) a skutočný generátor jazdcov. Jediný experimentálny prvok: hodnota `setup` jazdca
 * (násobok výkonu, v engine už existuje ako vstup ~1,00) sa tu skladá z úrovní komponentov bicykla. Engine hru nevolá, bicykel
 * v hre nič neovplyvňuje, preto je celé zloženie `setup` NAVRHNUTÉ simuláciou (nie je schválené).
 *
 * Spustenie: cd apps/web && tsx --tsconfig tsconfig.json ../../tools/sim-bicykel/perf.ts <profil> <pole narrow|wide> <polia> [outdir]
 */
import { writeFileSync, mkdirSync } from 'node:fs';
import {
  Terrain, ZERO_ATTRIBUTES, BALANCE_V1, buildStageSnapshot, simulateStage,
  BreakawayEffort, ChaseIntensity, StageApproach, CANONICAL_REQUIRED_PERFORMANCE,
} from '../../packages/race-engine/src/index';
import { generateMarketRider } from '../../apps/web/src/lib/training/development/initialMarket';
import { officialOvr } from '../../apps/web/src/lib/training/development/ovr';

export const COMPONENTS = ['frame', 'wheels', 'tires', 'brakes', 'drivetrain'] as const;
export type Comp = (typeof COMPONENTS)[number];
const REF: Record<string, number> = { FLAT: 44, HILLY: 38, CLASSICS: 40, MOUNTAIN: 24, DESCENT: 58 };
const seg = (s: number, l: number, t: Terrain) => ({ startKm: s, lengthKm: l, terrain: t, referenceSpeedKmh: REF[t], weatherEnergyMultiplier: 1 });

/** EXPERIMENT: profily etáp zostavené z terénov enginu (hra zatiaľ nemá mapovanie Tour → segmenty enginu). */
export const PROFILES: Record<string, { km: number; segs: ReturnType<typeof seg>[] }> = {
  flat: { km: 160, segs: [seg(0, 160, Terrain.FLAT)] },
  hilly: { km: 165, segs: [seg(0, 55, Terrain.FLAT), seg(55, 110, Terrain.HILLY)] },
  mountain: { km: 170, segs: [seg(0, 50, Terrain.FLAT), seg(50, 60, Terrain.HILLY), seg(110, 50, Terrain.MOUNTAIN), seg(160, 10, Terrain.DESCENT)] },
  classics: { km: 160, segs: [seg(0, 30, Terrain.FLAT), seg(30, 130, Terrain.CLASSICS)] },
};

/** EXPERIMENT: váhy komponentov podľa terénu (súčet 1). Varianty: V1 podľa vlastností komponentov, V2 rovnomerne, V3 dominujú rám a kolesá. */
export const WEIGHTS: Record<string, Record<string, Record<Comp, number>>> = {
  V1: {
    FLAT:     { frame: 0.20, wheels: 0.30, tires: 0.25, brakes: 0.00, drivetrain: 0.25 },
    HILLY:    { frame: 0.22, wheels: 0.26, tires: 0.17, brakes: 0.05, drivetrain: 0.30 },
    MOUNTAIN: { frame: 0.28, wheels: 0.28, tires: 0.10, brakes: 0.04, drivetrain: 0.30 },
    DESCENT:  { frame: 0.15, wheels: 0.15, tires: 0.30, brakes: 0.35, drivetrain: 0.05 },
    CLASSICS: { frame: 0.18, wheels: 0.22, tires: 0.30, brakes: 0.10, drivetrain: 0.20 },
  },
  V2: Object.fromEntries(['FLAT', 'HILLY', 'MOUNTAIN', 'DESCENT', 'CLASSICS'].map((t) => [t, { frame: .2, wheels: .2, tires: .2, brakes: .2, drivetrain: .2 }])),
  V3: {
    FLAT:     { frame: 0.35, wheels: 0.35, tires: 0.10, brakes: 0.00, drivetrain: 0.20 },
    HILLY:    { frame: 0.35, wheels: 0.35, tires: 0.08, brakes: 0.02, drivetrain: 0.20 },
    MOUNTAIN: { frame: 0.38, wheels: 0.38, tires: 0.04, brakes: 0.02, drivetrain: 0.18 },
    DESCENT:  { frame: 0.20, wheels: 0.20, tires: 0.25, brakes: 0.30, drivetrain: 0.05 },
    CLASSICS: { frame: 0.30, wheels: 0.30, tires: 0.18, brakes: 0.07, drivetrain: 0.15 },
  },
};

/** Podiel hodnôt jednotlivých terénov v etape (podľa km). */
export function weightsOfProfile(profile: string, variant = 'V1'): Record<Comp, number> {
  const p = PROFILES[profile], out = { frame: 0, wheels: 0, tires: 0, brakes: 0, drivetrain: 0 } as Record<Comp, number>;
  for (const s of p.segs) for (const c of COMPONENTS) out[c] += (s.lengthKm / p.km) * WEIGHTS[variant][s.terrain][c];
  return out;
}

/** EXPERIMENT: krivka úrovne 1..10 → 0..1 (lineárna; var. „klesajúci výnos“ = sqrt). */
export const levelShare = (lvl: number, curve: 'lin' | 'sqrt' = 'lin') => curve === 'lin' ? (lvl - 1) / 9 : Math.sqrt((lvl - 1) / 9);

/** setup = 1 + Bmax × Σ váha(komponent) × podiel úrovne komponentu (bicykel úrovne 1 má setup presne 1,00). */
export function setupOf(profile: string, levels: Record<Comp, number>, bmax: number, variant = 'V1', curve: 'lin' | 'sqrt' = 'lin'): number {
  const w = weightsOfProfile(profile, variant);
  let s = 0; for (const c of COMPONENTS) s += w[c] * levelShare(levels[c], curve);
  return 1 + bmax * s;
}

export interface FieldRider { ovr: number; attrs: Record<string, number> }
export function makeField(seed: number, type: 'narrow' | 'wide', n = 40): FieldRider[] {
  const range = type === 'narrow' ? { min: 69, max: 75 } : { min: 65, max: 95 };
  const out: FieldRider[] = [];
  for (let i = 0; i < n; i++) {
    const m = generateMarketRider(seed * 100 + i, range);
    const a: Record<string, number> = { ...ZERO_ATTRIBUTES };
    for (const k of Object.keys(a)) a[k] = (m.attributes as any)[k] ?? 0;
    out.push({ ovr: officialOvr(m.attributes as any), attrs: a });
  }
  return out;
}

export function runStage(profile: string, field: FieldRider[], setups: number[], seed: number): number[] {
  const riders = field.map((f, i) => ({
    id: 'r' + i, attributes: f.attrs as any, condition: 1, setup: setups[i], weather: 1, startEnergy: 100,
    tactics: { breakawayEffort: BreakawayEffort.NORMAL, chaseIntensity: ChaseIntensity.NONE, stageApproach: StageApproach.NORMAL },
  }));
  const snapshot = buildStageSnapshot({ stageId: 's' + seed, seed, riders, balance: BALANCE_V1 });
  const res = simulateStage({
    snapshot, stage: { id: 's' + seed, segments: PROFILES[profile].segs }, initialGroups: [riders.map((r) => r.id)],
    balance: BALANCE_V1, options: { paceOnly: false, requiredPerformance: CANONICAL_REQUIRED_PERFORMANCE } as any,
  });
  return riders.map((r) => res.riders.get(r.id)!.finishTimeSec!);
}

const mean = (x: number[]) => x.reduce((a, b) => a + b, 0) / (x.length || 1);
const sd = (x: number[]) => { const m = mean(x); return Math.sqrt(mean(x.map((v) => (v - m) ** 2))); };
/** zhoda poradia: 1 ak a skôr ako b, 0,5 pri rovnosti */
const beats = (a: number, b: number) => (a < b ? 1 : a === b ? 0.5 : 0);
const winnerShare = (t: number[], mask: boolean[]) => { const m = Math.min(...t); const top = t.map((v, i) => (v === m ? i : -1)).filter((i) => i >= 0); return mean(top.map((i) => (mask[i] ? 1 : 0))); };
const rankOf = (t: number[]) => t.map((v) => 1 + t.filter((u) => u < v).length);
const BINS = [-99, -4, -2, 0, 2, 4, 99];

export interface CellSpec { name: string; setupFn: (profile: string, i: number, equipped: boolean) => number }
export interface CellStat {
  name: string; profile: string; field: string; fields: number;
  dtEquipped: number; dtEquippedSe: number; dtEquippedPct: number; dtOthers: number;
  rankGain: number; winShareBase: number; winShareVar: number;
  pairs: { bin: string; n: number; p0: number; p1: number }[];
  slopeSecPerOvr: number;
}

export function runCells(profile: string, fieldType: 'narrow' | 'wide', cells: CellSpec[], nFields: number): { stats: CellStat[]; slope: number } {
  const stats: CellStat[] = [];
  const base: { f: FieldRider[]; t0: number[]; mask: boolean[] }[] = [];
  const xs: number[] = [], ys: number[] = [];
  for (let k = 0; k < nFields; k++) {
    const f = makeField(1000 + k, fieldType);
    const mask = f.map((_, i) => i % 2 === 1);             // zvýhodnená polovica (jazdci sú vygenerovaní náhodne, takže je to náhodný výber)
    const t0 = runStage(profile, f, f.map(() => 1), 7000 + k);
    base.push({ f, t0, mask });
    const mo = mean(f.map((x) => x.ovr)), mt = mean(t0);
    f.forEach((x, i) => { xs.push(x.ovr - mo); ys.push(t0[i] - mt); });
  }
  const sxy = xs.reduce((a, x, i) => a + x * ys[i], 0), sxx = xs.reduce((a, x) => a + x * x, 0);
  const slope = sxy / sxx;                                    // s na 1 bod OVR (záporné = lepší jazdec je rýchlejší)
  for (const cell of cells) {
    const dEq: number[] = [], dOt: number[] = [], rg: number[] = [], w0: number[] = [], w1: number[] = [], pctEq: number[] = [];
    const pb = BINS.slice(1).map(() => ({ n: 0, a0: 0, a1: 0 }));
    base.forEach(({ f, t0, mask }, k) => {
      const t1 = runStage(profile, f, f.map((_, i) => cell.setupFn(profile, i, mask[i])), 7000 + k);
      const r0 = rankOf(t0), r1 = rankOf(t1);
      f.forEach((_, i) => { if (mask[i]) { dEq.push(t1[i] - t0[i]); pctEq.push(100 * (t1[i] - t0[i]) / t0[i]); rg.push(r0[i] - r1[i]); } else dOt.push(t1[i] - t0[i]); });
      w0.push(winnerShare(t0, mask)); w1.push(winnerShare(t1, mask));
      f.forEach((fi, i) => { if (!mask[i]) return; f.forEach((fj, j) => {
        if (mask[j]) return; const gap = fj.ovr - fi.ovr;
        const b = BINS.findIndex((lo, bi) => bi < BINS.length - 1 && gap > lo && gap <= BINS[bi + 1]); if (b < 0) return;
        pb[b].n++; pb[b].a0 += beats(t0[i], t0[j]); pb[b].a1 += beats(t1[i], t1[j]);
      }); });
    });
    stats.push({
      name: cell.name, profile, field: fieldType, fields: nFields,
      dtEquipped: mean(dEq), dtEquippedSe: sd(dEq) / Math.sqrt(dEq.length), dtEquippedPct: mean(pctEq), dtOthers: mean(dOt),
      rankGain: mean(rg), winShareBase: mean(w0), winShareVar: mean(w1),
      pairs: pb.map((p, i) => ({ bin: `${BINS[i]}..${BINS[i + 1]}`, n: p.n, p0: p.a0 / Math.max(1, p.n), p1: p.a1 / Math.max(1, p.n) })),
      slopeSecPerOvr: slope,
    });
  }
  return { stats, slope };
}

/* ───────────────────────── CLI ───────────────────────── */
if (process.argv[1] && process.argv[1].endsWith('perf.ts')) {
  const [profile, fieldType, which = 'grid', outdir = '/tmp/simb', nStr = '150'] = process.argv.slice(2);
  mkdirSync(outdir, { recursive: true });
  const N = Number(nStr);
  const full = (l: number): Record<Comp, number> => ({ frame: l, wheels: l, tires: l, brakes: l, drivetrain: l });
  const only = (c: Comp, l: number): Record<Comp, number> => ({ ...full(1), [c]: l });
  const cells: CellSpec[] = [];
  if (which === 'grid') {
    // 4 varianty B × 5 ligových stropov (celý bicykel na úrovni stropu proti úrovni 1)
    for (const B of [0.02, 0.03, 0.045, 0.06]) for (const cap of [2, 4, 6, 8, 10])
      cells.push({ name: `B${B * 100}_cap${cap}`, setupFn: (p, _i, eq) => eq ? setupOf(p, full(cap), B) : 1 });
  } else if (which === 'comp') {
    // účinok jednotlivých komponentov pri B = 4,5 % (len jeden komponent na úrovni 10) a rôzne váhy
    for (const v of ['V1', 'V2', 'V3']) for (const c of COMPONENTS)
      cells.push({ name: `comp_${v}_${c}`, setupFn: (p, _i, eq) => eq ? setupOf(p, only(c, 10), 0.045, v) : 1 });
    cells.push({ name: 'comp_V1_sqrt_full', setupFn: (p, _i, eq) => eq ? setupOf(p, full(10), 0.045, 'V1', 'sqrt') : 1 });
    cells.push({ name: 'comp_V1_sqrt_L4', setupFn: (p, _i, eq) => eq ? setupOf(p, full(4), 0.045, 'V1', 'sqrt') : 1 });
    cells.push({ name: 'comp_V1_lin_L4', setupFn: (p, _i, eq) => eq ? setupOf(p, full(4), 0.045, 'V1', 'lin') : 1 });
  } else if (which === 'wide') {
    for (const B of [0.02, 0.03, 0.045, 0.06]) cells.push({ name: `B${B * 100}_cap10`, setupFn: (p, _i, eq) => eq ? setupOf(p, full(10), B) : 1 });
    for (const B of [0.02, 0.045, 0.06]) cells.push({ name: `B${B * 100}_cap4`, setupFn: (p, _i, eq) => eq ? setupOf(p, full(4), B) : 1 });
  }
  const t0 = Date.now();
  const { stats, slope } = runCells(profile, fieldType as any, cells, N);
  writeFileSync(`${outdir}/perf_${which}_${profile}_${fieldType}.json`, JSON.stringify({ profile, fieldType, which, N, slope, stats }, null, 1));
  console.log(`${which} ${profile} ${fieldType}: ${cells.length} buniek, ${N} polí, ${((Date.now() - t0) / 1000).toFixed(0)} s, slope ${slope.toFixed(1)} s/OVR`);
}
