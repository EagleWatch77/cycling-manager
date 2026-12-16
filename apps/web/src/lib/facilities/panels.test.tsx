/**
 * Zázemie v0.2.12 — scenáre rozhrania na skutočných paneloch (buildFacilityPanels + FacilityPanel vyrenderovaný na HTML).
 * Spustenie: npx tsx --tsconfig tsconfig.json src/lib/facilities/panels.test.tsx   (z apps/web)
 */
import '../../components/BikeCard.setup';
import { renderToStaticMarkup } from 'react-dom/server';
import { FacilityPanel } from '../../components/facilities/FacilityPanel';
import { buildFacilityPanels, type PanelsInput } from './panels';
import { effectiveFacilityLevel, computeFacilityCaps } from './capMath';
import { maxFacilityLevel, LEAGUES, type LeagueId } from '../leagues';
import { ACADEMY_CAPACITY } from '../academy/config';
import { NO_ACADEMY_STATE, type AcademyState } from '../academy/model';
import type { FacilityLevel } from './config';
import { LOCALES } from '../../i18n/config';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

let pass = 0, fail = 0;
const check = (n: string, c: boolean, d = '') => { if (c) { pass++; console.log('  PASS ', n); } else { fail++; console.log('  FAIL ', n, d); } };

const dict = (l: string) => JSON.parse(readFileSync(join(process.cwd(), `src/i18n/messages/${l}.json`), 'utf8')) as Record<string, string>;
const mk = (d: Record<string, string>) => (k: string, v?: Record<string, string | number>): string => (d[k] ?? `§${k}§`).replace(/\{(\w+)\}/g, (_: string, n: string) => String(v?.[n] ?? '§'));
const sk = mk(dict('sk'));

type Lv = { teamCenter: number; training: number; recovery: number; technical: number; academy: number };
function scenario(o: { league: LeagueId; built: Lv; academy?: Partial<AcademyState>; admin?: boolean; upgrades?: boolean; locale?: string }) {
  const admin = o.admin ?? false;
  const leagueCap = (admin ? 15 : maxFacilityLevel(o.league)) as FacilityLevel;
  const caps = computeFacilityCaps(leagueCap, o.built.teamCenter as FacilityLevel);
  const effective = Object.fromEntries((Object.keys(o.built) as (keyof Lv)[]).map((k) => [k, effectiveFacilityLevel(o.built[k] as FacilityLevel, caps[k])])) as Lv;
  const input: PanelsInput = {
    t: o.locale ? mk(dict(o.locale)) : sk, locale: o.locale ?? 'sk', league: o.league, admin, upgradesEnabled: o.upgrades ?? false,
    built: o.built, effective, academy: { ...NO_ACADEMY_STATE, ...o.academy },
  };
  const out = buildFacilityPanels(input);
  const html = out.panels.map((p) => ({ id: p.id, html: renderToStaticMarkup(<FacilityPanel {...p} />), p }));
  return { ...out, html, all: html.map((h) => h.html).join('\n') };
}
const L = (n: number): Lv => ({ teamCenter: n, training: n, recovery: n, technical: n, academy: n });
const segs = (h: string) => (h.match(/h-2 flex-1 rounded-full/g) ?? []).length;
const lit = (h: string) => (h.match(/h-2 flex-1 rounded-full bg-teal"/g) ?? []).length;

console.log('-- Rookie, všetky budovy na úrovni 1');
{
  const s = scenario({ league: 'rookie', built: L(1) });
  check('päť panelov nie je: iba Tímové centrum + 3 závislé (akadémia sa v Rookie nezobrazuje)', s.html.map((h) => h.id).join() === 'teamCenter,training,recovery,technical');
  check('každý panel ukazuje „Úroveň 1/3" a ukazovateľ s 3 segmentmi, 1 vyplnený', s.html.every((h) => h.html.includes('Úroveň 1/3') && segs(h.html) === 3 && lit(h.html) === 1));
  check('nezobrazuje sa žiadna úroveň nad 3 ani „/15"', !s.all.includes('/15') && !/Úroveň (4|5|6|7|8|9|10|11|12|13|14|15)\b/.test(s.all));
  check('Vylepšiť je dostupné v Tímovom centre aj v závislých budovách až po zablokovanej ekonomike → vypnuté (neaktívna ekonomika)', s.html.every((h) => h.html.includes('disabled') && h.html.includes(sk('facilities.upgradesLocked'))));
  check('žiadne sumy, ceny ani prevádzkové náklady', !/€/.test(s.all) && !s.all.includes('Týždenné prevádzkové'));
}
console.log('-- Rookie, dosiahnuté maximum 3');
{
  const s = scenario({ league: 'rookie', built: L(3) });
  check('každý panel hlási „Dosiahnuté maximum ligy" a nemá tlačidlo Vylepšiť', s.html.every((h) => h.html.includes('Dosiahnuté maximum ligy') && !h.html.includes('>Vylepšiť<')));
  check('plný ukazovateľ 3/3 a žiadne bonusy „po vylepšení"', s.html.every((h) => lit(h.html) === 3 && !h.html.includes('→')));
  check('v Rookie na úrovni 3 je bonus 20 % maxima (tréning +5 %, −6 %)', s.html.find((h) => h.id === 'training')!.html.includes('+5 %') && s.html.find((h) => h.id === 'training')!.html.includes('−6 %'));
}
console.log('-- ligové limity');
{
  const exp: Record<LeagueId, number> = { rookie: 3, amateur: 6, continental: 9, pro: 12, elite: 15 };
  for (const lg of LEAGUES) {
    const s = scenario({ league: lg, built: L(1) });
    check(`${lg}: ukazovateľ má ${exp[lg]} segmentov a text „Úroveň 1/${exp[lg]}"`, s.html.every((h) => segs(h.html) === exp[lg] && h.html.includes(`Úroveň 1/${exp[lg]}`)));
  }
  const e = scenario({ league: 'elite', built: L(15) });
  check('Elite 15/15: maximum ligy a žiadny ďalší stupeň', e.html.every((h) => h.html.includes('Dosiahnuté maximum ligy')));
}
console.log('-- limit Tímového centra +3');
{
  const s = scenario({ league: 'continental', built: { teamCenter: 1, training: 4, recovery: 4, technical: 4, academy: 1 }, upgrades: true });
  const tr = s.html.find((h) => h.id === 'training')!;
  check('tréning 4 pri Tímovom centre 1 (liga 9): blokované vysvetlením, že treba vyššie Tímové centrum', tr.html.includes('vyžaduje vyššie Tímové centrum') && tr.html.includes('najviac úroveň 4'));
  check('blokované tlačidlo je vypnuté a nezobrazuje bonusy ďalšej úrovne', tr.html.includes('disabled') && !tr.html.includes('→'));
  check('Tímové centrum: strop závislých budov 4 → 5 po vylepšení Tímového centra', s.html.find((h) => h.id === 'teamCenter')!.html.includes('Úroveň 4') && s.html.find((h) => h.id === 'teamCenter')!.html.includes('Úroveň 5'));
  check('Tímové centrum je dostupné na vylepšenie (liga dovoľuje 9)', !s.html.find((h) => h.id === 'teamCenter')!.html.includes('disabled'));
  const free = scenario({ league: 'continental', built: { teamCenter: 3, training: 4, recovery: 4, technical: 4, academy: 1 }, upgrades: true });
  check('pri Tímovom centre 3 sa tréning 4 → 5 dá vylepšiť', !free.html.find((h) => h.id === 'training')!.html.includes('disabled'));
}
console.log('-- zostup s vybudovanými vyššími úrovňami');
{
  const s = scenario({ league: 'rookie', built: { teamCenter: 9, training: 9, recovery: 9, technical: 9, academy: 1 } });
  const tr = s.html.find((h) => h.id === 'training')!;
  check('Rookie: účinná 3/3, ukazovateľ 3 segmenty plný', tr.html.includes('Úroveň 3/3') && segs(tr.html) === 3 && lit(tr.html) === 3);
  check('hráč vidí, že vybudovaná úroveň 9 zostala a po návrate sa obnoví', tr.html.includes('Vybudovaná úroveň 9') && tr.html.includes('obnoví'));
  check('bonusy sa počítajú z účinnej úrovne 3 (nie z 9)', tr.html.includes('+5 %') && !tr.html.includes('+15 %'));
  const back = scenario({ league: 'amateur', built: { teamCenter: 9, training: 9, recovery: 9, technical: 9, academy: 1 } });
  check('po postupe do Amateur účinná 6/6 (a poznámka o vybudovaných 9 zostáva)', back.html.find((h) => h.id === 'training')!.html.includes('Úroveň 6/6'));
}
console.log('-- akadémia');
{
  const A = { enabled: true, founded: true, kind: 'u23' as const, active_juniors: 3, accessible: true };
  const s = scenario({ league: 'amateur', built: { teamCenter: 1, training: 1, recovery: 1, technical: 1, academy: 6 }, academy: A, upgrades: true });
  const ac = s.html.find((h) => h.id === 'academy')!;
  check('založená akadémia: úroveň 6/6, rozvojový bonus +10 %, obsadenosť 3/3 (kapacita z ACADEMY_CAPACITY)', ac.html.includes('Úroveň 6/6') && ac.html.includes('+10 %') && ac.html.includes('Obsadenosť akadémie: 3/3'));
  check('kapacita akadémie je 3 (jeden zdroj)', ACADEMY_CAPACITY === 3);
  { const e0 = scenario({ league: 'amateur', built: L(1), academy: { enabled: true, founded: true, kind: 'u19', active_juniors: 0 } }); check('prázdna akadémia: 0/3', e0.html.find((x) => x.id === 'academy')!.html.includes('0/3')); }
  check('akadémia nepodlieha limitu Tímového centra (TC 1, akadémia 6 = maximum ligy, nie blokácia TC)', ac.html.includes('Dosiahnuté maximum ligy') && !ac.html.includes('vyžaduje vyššie Tímové centrum'));
  check('akadémia nie je blokovaná pri TC 1 ani keď liga dovolí viac', (() => { const c = scenario({ league: 'continental', built: { teamCenter: 1, training: 1, recovery: 1, technical: 1, academy: 6 }, academy: A, upgrades: true }); const h = c.html.find((x) => x.id === 'academy')!.html; return !h.includes('disabled') && h.includes('+12 %') && h.includes('→'); })());
  check('rozvojový bonus akadémie je aktívny (bez štítku „Plánované"), max +20 % na L15', (() => { const e = scenario({ league: 'elite', built: { ...L(15) }, academy: A }); const h = e.html.find((x) => x.id === 'academy')!.html; return h.includes('+20 %') && !h.includes('Plánované'); })());
  const none = scenario({ league: 'amateur', built: L(1), academy: { enabled: true, founded: false, can_found: true, kind: 'u23' } });
  check('nezaložená akadémia: žiadny panel, ale ponuka na založenie', !none.html.some((h) => h.id === 'academy') && none.foundAcademyKind === 'u23');
  const rk = scenario({ league: 'rookie', built: L(1), academy: { enabled: true, founded: true, kind: null, active_juniors: 0 } });
  check('Rookie bez juniorov: akadémia sa nezobrazí', !rk.html.some((h) => h.id === 'academy'));
  const rj = scenario({ league: 'rookie', built: { ...L(1), academy: 4 }, academy: { enabled: true, founded: true, kind: null, active_juniors: 2 }, upgrades: true });
  const rja = rj.html.find((h) => h.id === 'academy');
  check('zostup do Rookie s existujúcimi juniormi: akadémia zostáva (účinná 3/3, vybudované 4), ďalšie vylepšenie nie je ponúknuté', !!rja && rja.html.includes('Úroveň 3/3') && rja.html.includes('Vybudovaná úroveň 4') && rja.html.includes('Dosiahnuté maximum ligy'));
  const off = scenario({ league: 'amateur', built: L(1), academy: { enabled: false, founded: true, kind: 'u23', active_juniors: 2 } });
  check('vypnutá funkcia akadémie (flag): panel sa nezobrazí', !off.html.some((h) => h.id === 'academy') && off.foundAcademyKind === null);
}
console.log('-- ekonomika, stav aktívnych a plánovaných účinkov, admin');
{
  const s = scenario({ league: 'elite', built: L(15), upgrades: false });
  check('plánované účinky nesú štítok „Plánované" (tréning, regenerácia, technické zázemie)', ['training', 'recovery', 'technical'].every((id) => s.html.find((h) => h.id === id)!.html.includes('Plánované')));
  check('účinky na úrovni 15 = schválené maximá', (() => { const g = (id: string) => s.html.find((h) => h.id === id)!.html; return g('training').includes('+25 %') && g('training').includes('−30 %') && g('recovery').includes('+30 %') && g('recovery').includes('+20 %') && g('technical').includes('−30 %') && g('technical').includes('−40 %'); })());
  check('upozornenie, že plánované účinky ešte nie sú aktívne', s.all.includes('ešte nie sú v hre aktívne'));
  check('sprievodné vozidlo je súčasť Technického zázemia (bez samostatného nákupu)', s.html.find((h) => h.id === 'technical')!.html.includes('Sprievodné vozidlo je súčasťou') && !s.all.toLowerCase().includes('kúpiť'));
  check('Tímové centrum bez kapacít jazdcov a personálu', !/jazdcov ·|kapacit/i.test(s.html.find((h) => h.id === 'teamCenter')!.html));
  check('bonusy najbližšej úrovne sú viditeľné aj pri vypnutej ekonomike (v rámci limitov)', (() => { const o = scenario({ league: 'amateur', built: L(1), upgrades: false }); return o.html.find((h) => h.id === 'training')!.html.includes('+2,5 %'); })());
  const inEco = scenario({ league: 'amateur', built: L(1), upgrades: true });
  check('so zapnutou ekonomikou je Vylepšiť aktívne; cena sa nevymýšľa (žiadna nie je schválená)', !inEco.html.find((h) => h.id === 'training')!.html.includes('disabled') && !/€/.test(inEco.all));
  const adm = scenario({ league: 'rookie', built: L(1), admin: true, upgrades: false });
  check('admin: Vylepšiť aktívne aj bez ekonomiky a označenie testovacieho režimu', !adm.html.find((h) => h.id === 'training')!.html.includes('disabled') && adm.all.includes('Dev override'));
  check('admin v Rookie vidí strop 15 (override)', adm.html.every((h) => h.html.includes('/15')));
}
console.log('-- bez obrázkov, bez Skautingu');
{
  const s = scenario({ league: 'pro', built: L(5), upgrades: true });
  check('žiadne obrázky ani cesty /ground/', !/<img|\/ground\//.test(s.all));
  check('žiadny panel ani text Skautingu', !/skaut|scout/i.test(s.all) && !s.html.some((h) => (h.id as string) === 'scouting'));
}
console.log('-- všetky jazyky (bez chýbajúcich kľúčov a nevyplnených premenných)');
for (const lc of LOCALES) {
  const s = scenario({ league: 'continental', built: { teamCenter: 1, training: 4, recovery: 2, technical: 2, academy: 3 }, locale: lc, upgrades: true, academy: { enabled: true, founded: true, kind: 'u23', active_juniors: 2 } });
  const d = scenario({ league: 'rookie', built: { teamCenter: 9, training: 9, recovery: 9, technical: 9, academy: 1 }, locale: lc });
  const txt = s.all + d.all;
  check(`${lc}: bez „§" (chýbajúci kľúč/premenná) a bez surových kľúčov`, !txt.includes('§') && !/facilities\.\w+/.test(txt));
}

console.log(`\n  ${pass}/${pass + fail} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
