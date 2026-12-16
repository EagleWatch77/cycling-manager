/**
 * SIMULÁCIA BICYKLOV v0.2.8 – OPOTREBOVANIE, ŽIVOTNOSŤ (schválené ciele 2026-12-16), SERVIS, DNF, MECHANIK (EXPERIMENT, mimo produkcie).
 * Zmeny proti wear.ts (v0.2.7): sezóna = 5 Tour; zjazdy zaťažujú brzdy výraznejšie; životnosť komponentu je záťaž (km × profil), nie pevný počet Tour;
 * kapacita závisí len od komponentu a jeho úrovne, ciele v Tour sú pri úrovni ligového stropu; mechanik znižuje spotrebu životnosti; pravidlo výmeny pred Tour s rezervou; politika 'predict'.
 * V hre dnes NEEXISTUJE: opotrebovanie po etapách, životnosť, poruchy, DNF z technických príčin, mechanik s bonusom ani servis medzi etapami.
 * Všetko v tomto súbore je experimentálny model; z hry sa berú len skutočné vstupy:
 *   - Tour a etapy (dĺžka km, typ profilu): apps/web/src/data/tours.ts (5 Tour), počet viditeľných etáp podľa ligy: lib/leagues.ts (LEAGUE_RACE_DAYS)
 *   - ligové stropy úrovní komponentov: lib/bike/equipment.ts (LEAGUE_MAX_BIKE_LEVEL)
 *   - rast skúseností zamestnanca a ponuka trhu: lib/staff/config.ts cez makeTrainer() zo simulácie trénera (+2 za odpracovaný týždeň, max podľa veku klubu)
 * Spustenie: cd apps/web && tsx --tsconfig tsconfig.json ../../tools/sim-bicykel/wear2.ts <súbor-s-konfiguráciami.jsonl> <výstup.jsonl>
 */
import { readFileSync, appendFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import { TOURS } from '../../apps/web/src/data/tours';
import { LEAGUES, visibleStageCount, maxSeasonTours, type LeagueId } from '../../apps/web/src/lib/leagues';
import { LEAGUE_MAX_BIKE_LEVEL } from '../../apps/web/src/lib/bike/equipment';
import { makeTrainer } from '../sim-trener/sim';

export const C = ['frame', 'wheels', 'tires', 'brakes', 'drivetrain'] as const;
const TERR = ['FLAT', 'HILLY', 'MOUNTAIN', 'DESCENT', 'CLASSICS'] as const;
type Terr = (typeof TERR)[number];

/** CIELE z pôvodných dohôd (C-061, zadanie 2026-11-16): technické opotrebovanie bez servisu na bežnej trojetapovej Rookie Tour, v %. */
export const TARGET: Record<(typeof C)[number], number> = { frame: 30, wheels: 60, tires: 90, brakes: 90, drivetrain: 60 };
/** EXPERIMENT: relatívna záťaž komponentu na km podľa terénu (zjazdy zaťažujú brzdy a plášte, stúpania pohon – tá dohoda je v zadaní; čísla sú návrh). */
const REL: Record<(typeof C)[number], Record<Terr, number>> = {
  frame:      { FLAT: 1.0, HILLY: 1.0, MOUNTAIN: 1.0, DESCENT: 1.3, CLASSICS: 1.5 },
  wheels:     { FLAT: 1.0, HILLY: 1.0, MOUNTAIN: 1.0, DESCENT: 1.5, CLASSICS: 1.6 },
  tires:      { FLAT: 1.0, HILLY: 1.1, MOUNTAIN: 1.0, DESCENT: 3.0, CLASSICS: 1.8 },
  brakes:     { FLAT: 0.4, HILLY: 0.8, MOUNTAIN: 1.0, DESCENT: Number(process.env.BRAKE_DESC ?? 8), CLASSICS: 0.8 },
  drivetrain: { FLAT: 1.0, HILLY: 1.3, MOUNTAIN: 1.8, DESCENT: 0.2, CLASSICS: 1.3 },
};
/** EXPERIMENT: skladba etapy z terénov podľa označenia obtiažnosti v dátach Tour (poradie v etape). */
const MIX: Record<string, [Terr, number][]> = {
  flat: [['FLAT', 1]],
  hilly: [['FLAT', 0.33], ['HILLY', 0.67]],
  mountain: [['FLAT', 0.27], ['HILLY', 0.35], ['MOUNTAIN', 0.30], ['DESCENT', 0.08]],
  classics: [['FLAT', 0.2], ['CLASSICS', 0.8]],
};
const SLICE_KM = 5;
interface Slice { km: number; terr: Terr }
const stageSlices = (km: number, diff: string): Slice[] => {
  const out: Slice[] = [];
  for (const [t, f] of MIX[diff]) { let left = km * f; while (left > 0.01) { const k = Math.min(SLICE_KM, left); out.push({ km: k, terr: t }); left -= k; } }
  return out;
};
const stagesOf = (tourIdx: number, league: LeagueId) => TOURS[tourIdx].masterStages.slice(0, visibleStageCount(league));
const rawStage = (ci: number, st: { distanceKm: number; difficulty: string }) =>
  stageSlices(st.distanceKm, st.difficulty).reduce((a, s) => a + s.km * REL[C[ci]][s.terr], 0);

/** kalibrácia: priemer cez 5 Tour, prvé 3 etapy (Rookie) = cieľ */
const SCALE = C.map((c, ci) => {
  const tot = TOURS.map((_, ti) => stagesOf(ti, 'rookie').reduce((a, st) => a + rawStage(ci, st), 0));
  return TARGET[c] / (tot.reduce((a, b) => a + b, 0) / tot.length);
});

export interface Cfg {
  id: string; league: LeagueId; N: number; seasons: number;
  levels: number[] | 'cap' | 'one';        // úrovne [rám,kolesá,plášte,brzdy,pohon] alebo 'cap' = ligový strop, 'one' = 1
  wearL10: number;                          // násobok technického opotrebovania na úrovni 10 (úroveň 1 = 1)
  policy: 'none' | 'pretour' | 'stage' | 'auto' | 'predict';
  predM?: number;                           // rezerva politiky 'predict' (servis, ak opotrebovanie + očakávané opotrebovanie nasledujúcej etapy × predM ≥ 100 %)
  replMargin?: number;                      // rezerva pri výmene pred Tour (1,1 = starostlivý manažér; 1,0 bez rezervy; 0,5 nedbalý)
  midReplace?: boolean;                     // ručná výmena kusu MEDZI ETAPAMI, ak zostávajúca životnosť < midMargin × očakávaná spotreba nasledujúcej etapy (iba očakávaná hodnota, bez budúceho šumu)
  midMargin?: number;
  steady?: boolean;                         // true = komponenty začínajú v náhodnom veku (ustálený stav); false = všetko nové
  theta?: number;                           // hranica opotrebovania (%) pre automatický servis
  mech?: { t: number; p: number; f: number; expFixed?: number; c0?: number }; // max bonusy pri 100 % skúseností; expFixed = pevné skúsenosti, inak skutočný rast
  frameMode?: 'km' | 'season';
  failBase?: number; failLossSec?: number;
  tours?: number;
  wearScale?: number;                       // citlivostná analýza: násobok cieľov opotrebovania plášťov, bŕzd, kolies a pohonu (rám sa nemení)
}

/** SCHVÁLENÉ CIELE (2026-12-16): životnosť pri vybavení primeranom lige v Tour tejto ligy, bez mechanika. Rookie → Elite (lineárne podľa ligy).
 *  Pri mechanikovi so 100 % skúsenosťami (trvalé −20 %) vyjde horná hranica schváleného rozsahu; rám pri Elite+mechanik ≈ 10 Tour. */
export const LIFE_TARGET_TOURS: Record<(typeof C)[number], [number, number]> = { frame: [6.4, 8], wheels: [5, 6.4], tires: [1.0, 1.0], brakes: [2.0, 2.4], drivetrain: [3, 4] };
export const TIRE_RESERVE = 1.10;   // kapacita plášťov = najnáročnejšia Tour ligy + 10 % rezerva, +5 % za každý ligový stupeň (vyššia úroveň = dlhšie)
const LEAGUE_ORDER: LeagueId[] = ['rookie', 'amateur', 'continental', 'pro', 'elite'];
/** záťaž na Tour v „štandardných Tour“ (1 = Rookie 3-etapová) – priemer a maximum cez 5 Tour ligy; kPCtx = 1 (bez mechanika) */
export const tourLoad = (ci: number, league: LeagueId) => {
  const v = TOURS.map((_, ti) => stagesOf(ti, league).reduce((a, st) => a + rawStage(ci, st), 0) * SCALE[ci] / TARGET[C[ci]]);
  return { mean: v.reduce((a, b) => a + b, 0) / v.length, max: Math.max(...v), min: Math.min(...v) };
};
/** kapacita životnosti (štandardné Tour) ako funkcia komponentu a úrovne – body pri ligových stropoch 2/4/6/8/10, medzi nimi lineárne, úroveň 1 extrapoláciou */
let CAPPTS: number[][] = C.map((c, ci) => LEAGUE_ORDER.map((lg, i) => {
  const ld = tourLoad(ci, lg); const [lo, hi] = LIFE_TARGET_TOURS[c];
  const t = lo + (hi - lo) * i / 4;
  return c === 'tires' ? Math.max(t * ld.mean, TIRE_RESERVE * ld.max) * (1 + 0.05 * i) : t * ld.mean;
}));
/** kalibrácia kapacity: súbor life_cal.json (vytvára calib2.ts) prepíše body kapacity tak, aby SKUTOČNÝ priemerný vek kusu pri pravidle výmeny s rezervou zodpovedal cieľom */
export const setCapPts = (p: number[][]) => { CAPPTS = p; capCache.length = 0; };
try { const f = join(process.cwd(), '../../tools/sim-bicykel/' + (process.env.LIFE_CAL ?? 'life_cal.json')); if (existsSync(f)) CAPPTS = JSON.parse(readFileSync(f, 'utf8')).caps; } catch { /* bez kalibrácie */ }
export const getCapPts = () => CAPPTS;
/** PODLAHA kapacity: kus úrovne L musí zvládnuť najnáročnejšiu Tour „primeranej“ ligy (najnižšia liga, ktorej strop je ≥ L) s rezervou 20 % (šum ±10 % + rezerva pri výmene). */
export const FLOOR_RESERVE = 1.2;
const appropriateLeague = (lvl: number): LeagueId => LEAGUE_ORDER[Math.min(4, Math.max(0, Math.ceil(lvl / 2) - 1))];
const rawCapOf = (ci: number, lvl: number) => {
  const P = CAPPTS[ci], X = [2, 4, 6, 8, 10];
  if (lvl <= 2) return P[0] + (P[1] - P[0]) / 2 * (lvl - 2);
  for (let i = 0; i < 4; i++) if (lvl <= X[i + 1]) return P[i] + (P[i + 1] - P[i]) * (lvl - X[i]) / 2;
  return P[4];
};
const capCache: number[][] = [];
export const lifeCapOf = (ci: number, lvl: number) => {
  if (!capCache[ci] || capCache[ci].length !== 11 || (capCache as any).__src !== CAPPTS) {
    (capCache as any).__src = CAPPTS;
    for (let c = 0; c < 5; c++) {
      const arr: number[] = [0]; let prev = 0;
      for (let L = 1; L <= 10; L++) {
        const v = Math.max(rawCapOf(c, L), FLOOR_RESERVE * tourLoad(c, appropriateLeague(L)).max, prev * 1.02);
        arr.push(v); prev = v;
      }
      capCache[c] = arr;
    }
  }
  return capCache[ci][Math.round(lvl)];
};
const wearMult = (wearL10: number, lvl: number) => 1 - (1 - wearL10) * (lvl - 1) / 9;

/** deterministický „náhodný“ vstup z identifikátorov – rovnaké čísla vo všetkých variantoch (common random numbers) */
function u(a: number, b: number, c: number, d: number, e: number, k: number): number {
  let h = (a * 2654435761) ^ (b * 40503) ^ (c * 9973) ^ (d * 19937) ^ (e * 7919) ^ (k * 104729);
  h = Math.imul(h ^ (h >>> 16), 2246822507); h = Math.imul(h ^ (h >>> 13), 3266489909); h ^= h >>> 16;
  return (h >>> 0) / 4294967296;
}

export function simulate(cfg: Cfg) {
  const lev = cfg.levels === 'cap' ? Array(5).fill(LEAGUE_MAX_BIKE_LEVEL[cfg.league]) : cfg.levels === 'one' ? Array(5).fill(1) : cfg.levels;
  const nT = cfg.tours ?? 5;   // schválené 2026-12-16: sezóna má 5 Tour
  const failBase = cfg.failBase ?? 0.01, loss = cfg.failLossSec ?? 60;
  const mech = cfg.mech;
  // priemerná expozícia na sezónu (pre variant „rám raz za sezónu“)
  const nStagesLeague = visibleStageCount(cfg.league);
  const frameScale = (() => {
    if (cfg.frameMode !== 'season') return SCALE[0];
    const tot = TOURS.map((_, ti) => stagesOf(ti, cfg.league).reduce((a, st) => a + rawStage(0, st), 0));
    return TARGET.frame * 3 / (nT * (tot.reduce((a, b) => a + b, 0) / tot.length));
  })();
  const sc = SCALE.map((s, i) => (i === 0 ? frameScale : s));
  const out = {
    replMid: 0, managerSeasons: 0, toursAttempted: 0, toursFinished: 0, dnf: 0, dnfWear: 0, dnfLife: 0, failures: 0, timeLostSec: 0,
    services: [0, 0, 0, 0, 0], serviceVisits: 0, replacements: [0, 0, 0, 0, 0],
    maxWearEnd: 0, wearEndSum: [0, 0, 0, 0, 0], wearEndN: 0, stagesRidden: 0,
    lifeStages: [0, 0, 0, 0, 0], lifeStagesN: [0, 0, 0, 0, 0], lifeToursSum: [0, 0, 0, 0, 0], lifeTourN: [0, 0, 0, 0, 0], lifeKm: [0, 0, 0, 0, 0], dnfTourWear: 0, dnfTourLife: 0, dnfWearBy: [0, 0, 0, 0, 0], dnfLifeBy: [0, 0, 0, 0, 0],
    dnfTourIndexSum: 0, expSum: 0, expN: 0,
    perSeason: [] as { services: number; repl: number; dnf: number; fin: number; fail: number }[],
  };
  for (let s = 0; s < cfg.seasons; s++) out.perSeason.push({ services: 0, repl: 0, dnf: 0, fin: 0, fail: 0 });

  for (let m = 0; m < cfg.N; m++) {
    const trainer = mech ? makeTrainer(m + 1, 'long', (mech.c0 ?? 1) + cfg.seasons + 1) : null;
    const wear = [0, 0, 0, 0, 0], used = [0, 0, 0, 0, 0];
    if (cfg.steady) for (let ci = 0; ci < 5; ci++) used[ci] = u(m, 77, ci, 0, 0, 5) * 0.9 * lifeCapOf(ci, lev[ci]);     // technické opotrebovanie %, spotreba životnosti v štandardných Tour
    const age = [0, 0, 0, 0, 0], ageT = [0, 0, 0, 0, 0], ageKm = [0, 0, 0, 0, 0];   // etapy, Tour a km s aktuálnym kusom
    for (let s = 0; s < cfg.seasons; s++) {
      // výber Tour v sezóne: nT rôznych z 5
      const order = [0, 1, 2, 3, 4].map((t) => ({ t, k: u(m, s, t, 1, 1, 1) })).sort((a, b) => a.k - b.k).slice(0, nT).map((x) => x.t);
      for (let ti = 0; ti < order.length; ti++) {
        const tour = order[ti], stages = stagesOf(tour, cfg.league);
        const week = [2, 4, 6, 8, 10][ti];  // pracovný odhad kalendára: Tour v týždňoch 2, 4, 6, 8, 10 (nepotvrdené)
        const expPct = !mech ? 0 : mech.expFixed != null ? mech.expFixed : trainer!((mech.c0 ?? 1) + s, week);
        const mx = expPct / 100;
        if (mech) { out.expSum += expPct; out.expN++; }
        const kT = mech ? 1 - mech.t * mx : 1, kP = mech ? 1 - mech.p * mx : 1, kF = mech ? 1 - mech.f * mx : 1;
        out.managerSeasons += ti === 0 ? 1 : 0;
        const expStage = (ci: number, st: { distanceKm: number; difficulty: string }) => rawStage(ci, st) * sc[ci] * (ci > 0 ? (cfg.wearScale ?? 1) : 1) * wearMult(cfg.wearL10, lev[ci]) * kT;
        const svc = (ci: number, si: number, w: number, st: { distanceKm: number; difficulty: string }): boolean => {
          if (w <= 0.0001) return false;
          if (cfg.policy === 'pretour' || cfg.policy === 'stage') return true;
          if (cfg.policy === 'auto') return w >= (cfg.theta ?? 50);
          if (cfg.policy === 'predict') return (cfg.theta != null && w >= cfg.theta) || w + expStage(ci, st) * (cfg.predM ?? 1.3) >= 100;   // predikcia = deterministické očakávané opotrebovanie známej etapy; nepoužíva náhodný šum pretekov
          return false;
        };
        // PRED TOUR: výmena komponentov s nedostatočnou životnosťou (bez ohľadu na politiku servisu) a servis
        const need = (ci: number) => stages.reduce((a, st) => a + rawStage(ci, st), 0) * sc[ci] / TARGET[C[ci]] * kP * (cfg.replMargin ?? 1.1);
        let sv = 0;
        for (let ci = 0; ci < 5; ci++) {
          if (!(cfg.midReplace && used[ci] === 0) && lifeCapOf(ci, lev[ci]) - used[ci] < need(ci)) { out.replacements[ci]++; out.perSeason[s].repl++; out.lifeStages[ci] += age[ci]; out.lifeStagesN[ci]++; out.lifeToursSum[ci] += ageT[ci]; out.lifeKm[ci] += ageKm[ci]; used[ci] = 0; wear[ci] = 0; age[ci] = 0; ageT[ci] = 0; ageKm[ci] = 0; }
          else if (svc(ci, 0, wear[ci], stages[0])) { wear[ci] = 0; out.services[ci]++; out.perSeason[s].services++; sv++; }
        }
        if (sv) out.serviceVisits++;
        out.toursAttempted++;
        let finished = true;
        for (let si = 0; si < stages.length && finished; si++) {
          const st = stages[si];
          if (si > 0 && cfg.midReplace) {
            for (let ci = 0; ci < 5; ci++) {
              const needStage = rawStage(ci, st) * sc[ci] / TARGET[C[ci]] * kP * (cfg.midMargin ?? 1.3);   // očakávaná spotreba (bez šumu)
              if (used[ci] > 0 && lifeCapOf(ci, lev[ci]) - used[ci] < needStage) {
                out.replacements[ci]++; out.perSeason[s].repl++; out.replMid = (out.replMid ?? 0) + 1;
                out.lifeStages[ci] += age[ci]; out.lifeStagesN[ci]++; out.lifeToursSum[ci] += ageT[ci]; out.lifeKm[ci] += ageKm[ci];
                used[ci] = 0; wear[ci] = 0; age[ci] = 0; ageT[ci] = 0; ageKm[ci] = 0;
              }
            }
          }
          // MEDZI ETAPAMI (nie pred prvou – tá je „pred Tour“)
          if (si > 0 && (cfg.policy === 'stage' || cfg.policy === 'auto' || cfg.policy === 'predict')) {
            let sv2 = 0;
            for (let ci = 0; ci < 5; ci++) if (svc(ci, si, wear[ci], st)) { wear[ci] = 0; out.services[ci]++; out.perSeason[s].services++; sv2++; }
            if (sv2) out.serviceVisits++;
          }
          const sl = stageSlices(st.distanceKm, st.difficulty);
          const noise = Math.exp(0.10 * (u(m, s, tour, si, 2, 1) + u(m, s, tour, si, 2, 2) + u(m, s, tour, si, 2, 3) - 1.5) * 2);   // ~ ±10 % (premenlivosť trate, počasie)
          let dead = false;
          for (let k = 0; k < sl.length && !dead; k++) {
            for (let ci = 0; ci < 5; ci++) {
              const raw = sc[ci] * REL[C[ci]][sl[k].terr] * sl[k].km * noise;       // „štandardná“ expozícia (životnosť sa od wearScale nemení)
              wear[ci] += raw * (ci > 0 ? (cfg.wearScale ?? 1) : 1) * wearMult(cfg.wearL10, lev[ci]) * kT;
              used[ci] += raw / TARGET[C[ci]] * kP;
            }
            // porucha: riziko na etapu rozdelené na rezy
            let h = 0;
            for (let ci = 0; ci < 5; ci++) { const w = Math.min(1, wear[ci] / 100); h += failBase * (1 + 4 * w * w); }
            h *= kF * (sl[k].km / st.distanceKm);
            if (u(m, s, tour, si, 3, k) < h) { out.failures++; out.perSeason[s].fail++; out.timeLostSec += loss * (0.5 + u(m, s, tour, si, 4, k)); }
            // KRITICKÁ HRANICA sa vyhodnocuje po každom reze počas etapy
            for (let ci = 0; ci < 5; ci++) {
              if (wear[ci] >= 100) { dead = true; out.dnfWear++; out.dnfTourWear++; out.dnfWearBy[ci]++; break; }
              if (used[ci] >= lifeCapOf(ci, lev[ci])) { dead = true; out.dnfLife++; out.dnfTourLife++; out.dnfLifeBy[ci]++; break; }
            }
          }
          for (let ci = 0; ci < 5; ci++) { age[ci]++; ageKm[ci] += st.distanceKm; }
          out.stagesRidden++;
          if (dead) { finished = false; out.dnf++; out.perSeason[s].dnf++; out.dnfTourIndexSum += si + 1; }
        }
        for (let ci = 0; ci < 5; ci++) ageT[ci]++;
        if (finished) { out.toursFinished++; out.perSeason[s].fin++; }
        for (let ci = 0; ci < 5; ci++) { out.wearEndSum[ci] += Math.min(100, wear[ci]); out.maxWearEnd = Math.max(out.maxWearEnd, wear[ci]); }
        out.wearEndN++;
      }
    }
  }
  return out;
}

if (process.argv[1]?.endsWith('wear2.ts')) {
  const [inFile, outFile] = process.argv.slice(2);
  for (const line of readFileSync(inFile, 'utf8').split('\n').filter(Boolean)) {
    const cfg = JSON.parse(line) as Cfg; const t0 = Date.now();
    const r = simulate(cfg);
    appendFileSync(outFile, JSON.stringify({ cfg, r, sec: (Date.now() - t0) / 1000 }) + '\n');
  }
}
export { LEAGUES };

/** Pomocná funkcia pre kalibračný výpis: technické opotrebovanie (%) jednej Tour bez šumu, úroveň 1, bez servisu. */
export function tourWear(tourIdx: number, league: LeagueId): number[] {
  return C.map((_, ci) => stagesOf(tourIdx, league).reduce((a, st) => a + rawStage(ci, st), 0) * SCALE[ci]);
}

/** Pomocný výpis: technické opotrebovanie (%) jednotlivých etáp Tour pre komponent, úroveň 1, bez šumu a bez servisu. */
export function stageWear(ci: number, tourIdx: number, league: LeagueId): { name: string; diff: string; km: number; pct: number }[] {
  return stagesOf(tourIdx, league).map((st) => ({ name: (st as any).name ?? '', diff: st.difficulty, km: st.distanceKm, pct: rawStage(ci, st) * SCALE[ci] }));
}
