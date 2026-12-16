/**
 * SIMULÁCIA VPLYVU TRÉNERA (EXPERIMENT, mimo produkcie). Nič v hre, DB ani migráciách sa nemení; tento súbor len IMPORTUJE skutočný kód hry:
 *  - weeklyTraining() / seasonStart() / accumulate()  = lib/training/development/core.ts (tréning 1.0, model V2, vrátane poklesu s vekom)
 *  - officialOvr()                                    = lib/rider/score.ts overallRating() (C-083, F4)
 *  - generateMarketRider()                            = generátor jazdcov trhu / akadémie (potenciál z pásiem, vlohy, trénovateľnosť)
 *  - trainingCenterMultiplierAtStep()                 = bonus tréningového centra podľa veku
 *  - AGE_WINDOWS, MAX_AGE, academyTrainingBonus, EXPERIENCE_PER_TOUR = lib/academy/config.ts
 *  - STAFF_DISTRIBUTION, maxByClubSeason, weeklyGain  = lib/staff/config.ts
 * Jediný nový prvok (EXP): bonus trénera = bonusMax * skúsenosti/100 násobí týždenný rozpočet tréningového progresu (rovnako ako bonus akadémie v parity skripte).
 * Spustenie: cd apps/web && tsx --tsconfig tsconfig.json ../../tools/sim-trener/sim.ts <typ:main|u19|u23|elite> <scenar> <bonusMax%> <tcStep|acLevel> [N] [outdir]
 */
import { writeFileSync, mkdirSync } from 'node:fs';
import { weeklyTraining, seasonStart, accumulate } from '../../apps/web/src/lib/training/development/core';
import { DEV_CONFIG, SHAPE_OF_PLAN, PHYSICAL, TECHNICAL, type DevRider } from '../../apps/web/src/lib/training/development/config';
import { generateMarketRider } from '../../apps/web/src/lib/training/development/initialMarket';
import { LAUNCH_MARKET_CONFIG } from '../../apps/web/src/lib/training/development/launchMarket';
import { officialOvr } from '../../apps/web/src/lib/training/development/ovr';
import { trainingCenterMultiplierAtStep } from '../../apps/web/src/lib/facilities/config';
import { STAFF_DISTRIBUTION, STAFF_EXPERIENCE, STAFF_OFFERS } from '../../apps/web/src/lib/staff/config';
import { AGE_WINDOWS, MAX_AGE, academyTrainingBonus, EXPERIENCE_PER_TOUR, TRAINING, type AcademyKind } from '../../apps/web/src/lib/academy/config';
import { SKILL_ATTRIBUTES, POTENTIAL_BANDS, type SkillAttribute } from '../../apps/web/src/lib/rider/config';
import { ageFactor } from '../../apps/web/src/lib/training/config';
import { calendar, kindsOf, stageSize } from '../../apps/web/src/lib/training/sim/career2/model2';
import { TACT_W } from '../../apps/web/src/lib/training/sim/career/params';
import { TACT_TYPE_W2 } from '../../apps/web/src/lib/training/sim/career3/modelF2';
import { tauE } from '../../apps/web/src/lib/training/sim/career3/modelE';
import { mulberry32 } from '../../apps/web/src/lib/training/development/aptitude';

export const A0 = 17, A1 = 38, NAGE = A1 - A0 + 1;                      // sledované veky 17..38
const TACT: SkillAttribute[] = ['positioning', 'attackTiming', 'reaction', 'energyManagement', 'breakawaySkill'];
const SEED0 = 20261216;
const EXPK = 14 * 1.5, TACTK = 12 * 1.5, RHO = 0.956;                   // EXP: F4 kandidát B (rast Skúseností a Taktiky z pretekov ×1,5), NIE je v hre

export type Scenario = 'none' | 'long' | 'repl' | 'ideal';
const MAXBY = STAFF_OFFERS.maxByClubSeason;
const capOf = (clubSeason: number) => MAXBY[Math.min(clubSeason, MAXBY.length) - 1];

/** jedna ponuka trénera: pásmo podľa váhy a prekrytia s maximom trhu (pásmo rozrezané maximom si drží hustotu), rovnomerne vo vnútri */
function offer(r: () => number, cap: number): number {
  const mass = STAFF_DISTRIBUTION.map((b) => b.weight * Math.max(0, Math.min(b.max, cap) - b.min + 1) / (b.max - b.min + 1));
  let u = r() * mass.reduce((a, b) => a + b, 0), i = 0;
  while (i < mass.length - 1 && u >= mass[i]) { u -= mass[i]; i++; }
  const b = STAFF_DISTRIBUTION[i], hi = Math.min(b.max, cap);
  return b.min + Math.floor(r() * (hi - b.min + 1));
}
const bestOf3 = (r: () => number, cap: number) => Math.max(offer(r, cap), offer(r, cap), offer(r, cap));

/** skúsenosti trénera v týždni w (1..10) klubovej sezóny c; tréner sa najíma na začiatku klubovej sezóny, +2 za každý celý odpracovaný týždeň */
export function makeTrainer(seed: number, sc: Scenario, cMax: number) {
  const exp0: number[] = [], from: number[] = [];
  let cur = { e: 0, f: 1 };
  for (let c = 1; c <= cMax; c++) {
    const o = bestOf3(mulberry32((seed * 2654435761 + c * 40503) >>> 0), capOf(c));
    if (c === 1) cur = { e: o, f: 1 };
    else if (sc === 'repl') { const now = Math.min(STAFF_EXPERIENCE.max, cur.e + STAFF_EXPERIENCE.weeklyGain * 10 * (c - cur.f)); if (o > now) cur = { e: o, f: c }; }
    exp0[c] = cur.e; from[c] = cur.f;
  }
  return (c: number, w: number): number => sc === 'none' ? 0 : sc === 'ideal' ? 100
    : Math.min(STAFF_EXPERIENCE.max, exp0[c] + STAFF_EXPERIENCE.weeklyGain * (10 * (c - from[c]) + (w - 1)));
}

export interface Pop { n: number; startAge: Int8Array; shape: Int8Array; pot: Int16Array; tra: Int16Array; kind?: number; riders: ReturnType<typeof generateMarketRider>[] }
const bandPot = (r: () => number, minPot: number) => {                                 // potenciál z pásiem podmienený na >= minPot (pre populáciu výnimočných talentov)
  const bs = POTENTIAL_BANDS.filter((b) => b.max >= minPot); const tot = bs.reduce((a, b) => a + b.share, 0); let u = r() * tot;
  for (const b of bs) { if (u < b.share) { const lo = Math.max(b.min, minPot); return lo + Math.floor(r() * (b.max - lo + 1)); } u -= b.share; }
  return 100;
};
export function makePop(type: string, n: number): Pop {
  const riders = [], startAge = new Int8Array(n), shape = new Int8Array(n), pot = new Int16Array(n), tra = new Int16Array(n);
  const rng = mulberry32(SEED0 ^ (type.length * 7919) ^ type.charCodeAt(0));
  for (let i = 0; i < n; i++) {
    const seed = (SEED0 + i * 7 + type.charCodeAt(0) * 100003) >>> 0;
    let m;
    if (type === 'main' || type === 'elite') { m = generateMarketRider(seed, { min: 69, max: 75 }, LAUNCH_MARKET_CONFIG); }           // skutočný generátor štartovného trhu: OVR 69-75, vek 17-20
    else {
      const k = type as AcademyKind, ws = AGE_WINDOWS[k]; let u = rng(), w = ws[ws.length - 1];
      for (const x of ws) { if (u < x.probability) { w = x; break; } u -= x.probability; }
      m = generateMarketRider(seed, { min: w.ovrMin, max: w.ovrMax }, LAUNCH_MARKET_CONFIG); m = { ...m, age: w.age };                 // okno OVR podľa veku vstupu (AGE_WINDOWS)
    }
    if (type === 'elite') m = { ...m, hidden: { ...m.hidden, potential: bandPot(rng, 88) } };                                             // výnimočný talent: potenciál >= 88 (5 hviezdičiek)
    riders.push(m); startAge[i] = m.age; shape[i] = SHAPE_OF_PLAN.indexOf(m.inferredShape as never); pot[i] = m.hidden.potential; tra[i] = m.hidden.trainability;
  }
  return { n, startAge, shape, pot, tra, riders };
}

/** pretekový rast Skúseností a Taktiky (EXP, F4 kandidát B; liga Pro, 3 Tour, účasť 100 %); nezávislý od trénera */
const PRO = calendar('code', 'pro'); const TW = [2, 5, 7];
const STAGES = TW.flatMap((w) => kindsOf(w, PRO.stages));
function raceGrowth(ov: { exp: number; tact: number[]; pE: number; pT: number[] }, shape: number, tr: number, age: number) {
  const al = ageFactor(age), tw5 = TACT_TYPE_W2[shape], taper = (v: number) => Math.max(0, Math.min(1, (200 - v) / 15));
  for (const sg of STAGES) {
    const size = stageSize(sg.km, sg.kind);
    let q = accumulate(ov.pE, EXPK * size * taper(ov.exp), 12, 200, ov.exp); ov.exp = q.attr; ov.pE = q.progress;
    for (let j = 0; j < 5; j++) { const wt = tw5[j] * TACT_W[sg.kind][j]; if (wt <= 0) continue;
      q = accumulate(ov.pT[j], TACTK * wt * size * RHO * tauE(tr) * al * taper(ov.tact[j]), 12, 200, ov.tact[j]); ov.tact[j] = q.attr; ov.pT[j] = q.progress; }
  }
}

export interface RunOut { ovrP: Int16Array; ovrE: Int16Array; maxP: Int16Array; sums: Float64Array; cnt: Int32Array; exitOvr?: Int16Array }
const NA = SKILL_ATTRIBUTES.length;
export function run(pop: Pop, type: string, sc: Scenario, bmax: number, lvl: number, tcStep: number): RunOut {
  const n = pop.n, maxP = new Int16Array(n * NAGE).fill(-1), ovrP = new Int16Array(n * NAGE).fill(-1), ovrE = new Int16Array(n * NAGE).fill(-1);
  const sums = new Float64Array(NAGE * (NA + 1)), cnt = new Int32Array(NAGE), exitOvr = new Int16Array(n).fill(-1);
  const isAc = type === 'u19' || type === 'u23';
  const c0 = isAc ? 3 : 1;                                             // klubová sezóna vstupu: akadémia sa odomyká až v Amateur/Continental -> aspoň 3. klubová sezóna (predpoklad)
  const b = bmax / 100, acBonus = isAc ? academyTrainingBonus(lvl) : 0;
  for (let i = 0; i < n; i++) {
    const m = pop.riders[i], tr = makeTrainer(SEED0 + i, sc, c0 + NAGE + 2);
    const attrs = { ...m.attributes } as Record<SkillAttribute, number>;
    let r: DevRider = { age: m.age, shape: pop.shape[i], attrs, progress: {}, decline: {}, energy: 100, fatigue: 0, hidden: m.hidden, aptitude: m.aptitude };
    const ov = { exp: attrs.experience, tact: TACT.map((k) => attrs[k]), pE: 0, pT: [0, 0, 0, 0, 0] };
    let inAc = isAc;
    const maxAcAge = isAc ? MAX_AGE[type as AcademyKind] : -1;
    for (let age = m.age, s = 0; age <= A1; age++, s++) {
      const c = c0 + s;
      if (s > 0 && !inAc) r = seasonStart(r, age); else r = { ...r, age };
      if (inAc) {                                                       // AKADÉMIA: každý herný týždeň, základný režim 75 %, pripravenosť 100, bez tréningového centra
        for (let w = 1; w <= 10; w++) {
          const cfg = { ...DEV_CONFIG, roundCondition: false, weeklyBudget: DEV_CONFIG.weeklyBudget * (1 + acBonus) * (1 + b * tr(c, w) / 100) };
          r = weeklyTraining(r, { planId: r.shape, mode: 'basic' }, cfg, { readiness: TRAINING.readiness }).rider;
        }
        r.attrs.experience = Math.min(200, r.attrs.experience + 3 * EXPERIENCE_PER_TOUR.finished);   // 3 dokončené Tour za sezónu (TESTOVACIE pravidlo akadémie)
        ov.exp = r.attrs.experience;
      } else {                                                          // PROFESIONÁL: tréningové týždne = nepárne (1,3,5,7,9), plán prirodzeného typu, plný režim ak pripravenosť >= 60
        for (let w = 1; w <= 10; w += 2) {
          const R = (r.energy + (100 - r.fatigue)) / 2;
          const cfg = { ...DEV_CONFIG, weeklyBudget: DEV_CONFIG.weeklyBudget * (1 + b * tr(c, w) / 100) };
          r = weeklyTraining(r, { planId: r.shape, mode: R >= 60 ? 'full' : 'basic' }, cfg, { facilityMultiplier: trainingCenterMultiplierAtStep(tcStep as 1, age) }).rider;
        }
        raceGrowth(ov, r.shape, m.hidden.trainability, age);
      }
      const ai = age - A0;
      ovrP[i * NAGE + ai] = officialOvr(r.attrs); maxP[i * NAGE + ai] = Math.max(...PHYSICAL.map((k) => r.attrs[k]));
      const merged = { ...r.attrs, experience: inAc ? r.attrs.experience : ov.exp } as Record<SkillAttribute, number>;
      TACT.forEach((k, j) => { merged[k] = inAc ? r.attrs[k] : ov.tact[j]; });
      ovrE[i * NAGE + ai] = officialOvr(merged);
      SKILL_ATTRIBUTES.forEach((k, j) => { sums[ai * (NA + 1) + j] += r.attrs[k]; });
      sums[ai * (NA + 1) + NA] += Math.max(...TACT.map((k, j) => merged[k])) ; cnt[ai]++;
      if (inAc && age >= maxAcAge) { exitOvr[i] = ovrP[i * NAGE + ai]; inAc = false; ov.exp = r.attrs.experience; ov.tact = TACT.map((k) => r.attrs[k]); }  // odchod z akadémie na konci sezóny, v ktorej dosiahne MAX_AGE
    }
  }
  return { ovrP, ovrE, maxP, sums, cnt, exitOvr };
}

if (process.argv[1]?.endsWith('sim.ts')) {
  const [type, sc, bm, lv, nS, out] = process.argv.slice(2), N = Number(nS ?? 10000), dir = out ?? '/tmp/simres';
  mkdirSync(dir, { recursive: true });
  const t0 = Date.now(), pop = makePop(type, N);
  const lvl = type === 'u19' || type === 'u23' ? Number(lv) : 1, tc = type === 'u19' || type === 'u23' ? 3 : Number(lv);
  const o = run(pop, type, sc as Scenario, Number(bm), lvl, type === 'u19' || type === 'u23' ? Number(process.env.TC ?? 3) : tc);
  const name = `${type}_${sc}_b${bm}_l${lv}`;
  writeFileSync(`${dir}/${name}.json`, JSON.stringify({ name, type, sc, bm: Number(bm), lv: Number(lv), N, sec: (Date.now() - t0) / 1000, cnt: Array.from(o.cnt), sums: Array.from(o.sums) }));
  writeFileSync(`${dir}/${name}.ovrP.bin`, Buffer.from(o.ovrP.buffer)); writeFileSync(`${dir}/${name}.ovrE.bin`, Buffer.from(o.ovrE.buffer)); writeFileSync(`${dir}/${name}.maxP.bin`, Buffer.from(o.maxP.buffer)); writeFileSync(`${dir}/${name}.exit.bin`, Buffer.from(o.exitOvr!.buffer));
  writeFileSync(`${dir}/pop_${type}.json`, JSON.stringify({ startAge: Array.from(pop.startAge), shape: Array.from(pop.shape), pot: Array.from(pop.pot), tra: Array.from(pop.tra) }));
  console.log(name, 'N', N, 'sec', (Date.now() - t0) / 1000);
}
