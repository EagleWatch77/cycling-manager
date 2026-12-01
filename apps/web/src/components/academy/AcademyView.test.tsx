/**
 * Academy page (presentational part): states, the real-day reveal groups, what is NEVER shown, destructive actions disabled / confirmed.
 * Run: npx tsx --tsconfig tsconfig.json src/components/academy/AcademyView.test.tsx   (from apps/web)
 */
import '../BikeCard.setup';
import { renderToStaticMarkup } from 'react-dom/server';
import { AcademyView } from './AcademyView';
import { demoAcademy, demoDepartures, demoRaces } from '@/lib/academy/demo';
import { academyErrorCode } from '@/lib/academy/model';
import { attributesOf, daysLeft, revealGroups, sparklinePoints } from '@/lib/academy/view';
import sk from '@/i18n/messages/sk.json';

let pass = 0, fail = 0;
const check = (n: string, c: boolean, d = '') => { if (c) { pass++; console.log('  PASS ', n); } else { fail++; console.log('  FAIL ', n, d); } };
const t = ((k: string, v?: Record<string, string | number>) => ((sk as Record<string, string>)[k] ?? k).replace(/\{(\w+)\}/g, (_: string, n: string) => String(v?.[n] ?? ''))) as never;
const now = new Date('2026-11-30T12:00:00Z');
type Props = Parameters<typeof AcademyView>[0];
const PAGES = ['home', 'talents', 'juniors', 'races', 'calendar'] as const;
const renderPage = (page: Props['page'], data: Props['data'], demo = false, races?: Props['races'], departures?: Props['departures']) => renderToStaticMarkup(<AcademyView data={data} page={page} leagueCap={9} races={races} departures={departures} t={t} locale="sk" now={now} demo={demo} />);
/** all five pages together = what the old single page showed (the content checks below do not depend on which page holds it) */
const render = (data: Props['data'], demo = false, races?: Props['races'], departures?: Props['departures']) => PAGES.map((p) => renderPage(p, data, demo, races, departures)).join('\n');
const count = (html: string, s: string) => html.split(s).length - 1;

// states
check('flag OFF: "not open yet", nothing else', (() => { const h = render({ enabled: false }); return h.includes('Akadémia zatiaľ nie je sprístupnená') && !h.includes('Kandidát týždňa'); })());
{
  const d = demoAcademy(now); if (!d.enabled) throw new Error('x');
  const h = render({ ...d, kind: null, available: false, juniors: [], occupied: 0 });
  check('Rookie with NO juniors: "not available in this league"', h.includes('Akadémia nie je dostupná v tejto lige') && !h.includes('Kandidát týždňa'));
  const hj = render({ ...d, kind: null, available: false });
  check('Rookie WITH juniors: warning banner, no candidate, existing juniors stay visible and releasable', hj.includes('Existujúci juniori ostávajú') && hj.includes('Matej Hronec') && hj.includes('Luca Moretti') && !hj.includes('Kandidát týždňa') && hj.includes('>Prepustiť<'));
}
{
  const h = render({ enabled: true, kind: 'u23', available: true, built_level: 1, effective_level: 1, training_bonus_pct: 0, capacity: 3, occupied: 0, next_offer_at: '2026-12-06T23:00:00Z', offer: null, juniors: [] });
  check('no offer and no juniors: two empty states with the next candidate date', h.includes('Tento týždeň nie je voľný kandidát') && h.includes('Akadémia je zatiaľ prázdna') && h.includes('Ďalší kandidát'));
  check('type U23, occupancy 0/3, bonus +0 %', h.includes('>U23<') && h.includes('0/3') && h.includes('+0 %'));
}

// demo 1: one fresh junior (nothing revealed), one at day 150 (performance + technique/tactics)
{
  const d = demoAcademy(now, 1); const h = render(d, true);
  check('summary: type, level built/effective, bonus, occupancy 2/3', h.includes('>U19<') && h.includes('Postavená úroveň') && h.includes('Max. úroveň ligy') && h.includes('+14 %') && h.includes('2/3'));
  check('candidate card shows name, age, OVR and the hidden-abilities note', h.includes('Tomáš Varga') && h.includes('Skutočné schopnosti kandidáta'));
  check('two junior cards', h.includes('Matej Hronec') && h.includes('Luca Moretti'));
  check('day counters (day 13 and day 151)', h.includes('Deň 13 v akadémii') && h.includes('Deň 151 v akadémii'));
  const m2 = (d as { juniors: { attributes: Record<string, number> }[] }).juniors;
  check('server data: junior 1 has no attribute, junior 2 has 7 + 12', Object.keys(m2[0].attributes).length === 0 && Object.keys(m2[1].attributes).length === 19);
  check('locked groups show the real reveal date and days left', count(h, 'Odhalí sa') === 3 + 1, String(count(h, 'Odhalí sa')));   // 3 for junior 1, 1 (development) for junior 2
  check('demo note shown, actions disabled', h.includes('Ukážkové údaje') && count(h, 'disabled=""') >= 4);
  check('development estimate is NOT shown before day 210', !h.includes('Potenciál (odhad)') && !h.includes('Trénovateľnosť (odhad)'));
  check('hidden values never rendered', !/trainability"|professionalism|aptitude|vitality|"potential"/.test(h));
}
// demo 2: full academy (3/3), a junior with everything revealed
{
  const d = demoAcademy(now, 2); const h = render(d, false);
  check('3/3 occupied: accept is disabled and the hint says why', h.includes('Akadémia je plná') && /disabled=""[^>]*>Prijať do akadémie/.test(h));
  check('day 230 junior shows the development estimate with stars and a trainability word', h.includes('Potenciál (odhad)') && h.includes('★') && h.includes('stredná') && h.includes('Ide o odhady'));
  check('release is available for every junior', count(h, '>Prepustiť<') === 3);
  check('confirmation dialogs are closed by default (destructive actions need a click)', !h.includes('role="dialog"'));
}

// junior races (stage 5)
{
  const d = demoAcademy(now, 1);
  const h = render(d, true, demoRaces(now));
  check('races section: upcoming Tour with the number of starting juniors and two results', h.includes('Juniorské preteky') && h.includes('Coastal Tour') && h.includes('Danube Tour') && h.includes('Highlands Tour'), h.slice(0, 0));
  check('final result shows the overall place, status and +2 experience', h.includes('2. miesto z 5') && h.includes('Dokončil') && h.includes('+2 skúseností'));
  check('final result shows the stage places with the stage profile', h.includes('E1') && h.includes('rovinatá') && h.includes('horská') && h.includes('kopcovitá'));
  check('a Tour that still waits for other starters shows NO place, only the explanation', h.includes('Čakáme na ostatných účastníkov Tour (3)') && count(h, 'miesto z') === 2, String(count(h, 'miesto z')));   // the final Tour: once on the home page (latest results), once on the Preteky page
  check('rule text says: real juniors only, no computer-controlled riders', h.includes('žiadni počítačoví jazdci'));
  check('home: no latest results without juniors, no races section when the races are unavailable', !renderPage('home', { ...(d as Extract<typeof d, { enabled: true }>), juniors: [], occupied: 0 }, true, demoRaces(now)).includes('Posledné výsledky') && !render(d, true, { enabled: false }).includes('Juniorské preteky'));
  check('empty results: explanation instead of an empty list', render(d, true, { enabled: true, upcoming: [], results: [] }).includes('Zatiaľ žiadne výsledky'));
  check('no hidden values in the results markup', !/potential|trainab|professional|aptitude/i.test(h.slice(h.indexOf('Juniorské preteky'))));
}

// stage 6: successor, departure, departed juniors
{
  const d = demoAcademy(now, 2);
  const h = render(d, true, demoRaces(now), demoDepartures(now, 2));
  check('every junior shows when he must leave and at what age', count(h, 'Povinný odchod:') === 3 && h.includes('pri dovŕšení 21 rokov') && h.includes('pri dovŕšení 20 rokov'));
  check('the successor has a badge and the cancel button; the others get "make successor"', h.includes('>Nástupca<') && count(h, '>Zrušiť nástupníctvo<') === 1 && count(h, '>Určiť za nástupcu<') === 2);
  check('the successor above the category limit is explained (trains, no longer races)', h.includes('trénuje ako nástupca, ale už nepreteká'));
  check('non-successors are told they could stay a year longer as the successor', count(h, 'Ako nástupca môže zostať o rok dlhšie') === 2);
  check('departed juniors: waiting for the market, not deleted, no price anywhere', h.includes('Odišli z akadémie') && h.includes('Adam Kováč') && h.includes('Čaká na prestupový trh') && h.includes('žiadna pokuta') && !/€|EUR|cena|price/i.test(h.slice(h.indexOf('Odišli z akadémie'))));
  check('note: at most one planned successor, automatic replacement not active', h.includes('najviac jedného naplánovaného nástupcu') && h.includes('zatiaľ nie je aktívne'));
  const none = render(d, true, demoRaces(now), { enabled: false });
  check('without departure data the page still works (no buttons, no section)', !none.includes('Určiť za nástupcu') && !none.includes('Odišli z akadémie') && none.includes('Luca Moretti'));
  const rookie = demoAcademy(now, 3);
  const hr = render(rookie, true, demoRaces(now), demoDepartures(now, 3));
  check('Rookie with juniors: successor buttons and departed list remain available', hr.includes('Existujúci juniori ostávajú') && hr.includes('Odišli z akadémie') && hr.includes('Určiť za nástupcu'));
}

// helpers
{
  const j = (demoAcademy(now, 2) as { juniors: Parameters<typeof revealGroups>[0][] }).juniors;
  check('reveal groups follow reveal_stage', [0, 1, 2].map((i) => revealGroups(j[i], now).filter((g) => g.unlocked).length).join() === '0,2,3');
  check('days left rounds up and never goes negative', daysLeft('2026-12-02T00:00:01Z', now) === 2 && daysLeft('2026-11-01T00:00:00Z', now) === 0);
  check('attributesOf returns only keys the server sent', attributesOf('performance', { climbing: 50, secret: 99 }).length === 1 && attributesOf('development', { climbing: 50 }).length === 0);
  check('sparkline: n points, flat line for one value, empty for none', sparklinePoints([1, 2, 3]).split(' ').length === 3 && sparklinePoints([5]).split(' ').length === 1 && sparklinePoints([]) === '');
  check('error codes of the database map to stable codes', academyErrorCode('P0001: academy_full') === 'academy_full' && academyErrorCode('x offer_expired y') === 'offer_expired' && academyErrorCode('boom') === 'unknown' && academyErrorCode(null) === 'unknown');
}
console.log(`\nPASS: ${pass}  FAIL: ${fail}`);
process.exit(fail ? 1 : 0);
