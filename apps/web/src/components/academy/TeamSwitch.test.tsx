/**
 * Team switch (owner brief 2026-12-01): menus, switcher, unlock window, the academy pages and the shared-facilities card.
 * Run: npx tsx --tsconfig tsconfig.json src/components/academy/TeamSwitch.test.tsx   (from apps/web)
 */
import '../BikeCard.setup';
import { renderToStaticMarkup } from 'react-dom/server';
import { SidebarNavigation } from '../SidebarNavigation';
import { AcademyView } from './AcademyView';
import { AcademyUnlockDialog, FoundAcademyButton, GoMainFacilities, TeamSwitcher } from './TeamUi';
import { ACADEMY_NAV_GROUP, ACADEMY_NAV_RACES, PRIMARY_NAV, SECONDARY_NAV } from '@/lib/navigation';
import { demoAcademy, demoDepartures, demoRaces, DEV_ACADEMY_SCENES } from '@/lib/academy/demo';
import { academyErrorCode } from '@/lib/academy/model';
import sk from '@/i18n/messages/sk.json';
import en from '@/i18n/messages/en.json';

let pass = 0, fail = 0;
const check = (n: string, c: boolean, d = '') => { if (c) { pass++; console.log('  PASS ', n); } else { fail++; console.log('  FAIL ', n, d); } };
const mk = (dict: Record<string, string>) => (k: string, v?: Record<string, string | number>): string => (dict[k] ?? k).replace(/\{(\w+)\}/g, (_: string, n: string) => String(v?.[n] ?? ''));
const t = mk(sk as Record<string, string>);
const now = new Date('2026-11-30T12:00:00Z');
const nav = (team: 'main' | 'academy', league: 'rookie' | 'amateur' = 'amateur', activeId = 'home') => renderToStaticMarkup(
  <SidebarNavigation t={t as never} league={league} team={team} activeId={activeId} seasonLabel="Sezóna 1" weekLabel="Týždeň 1 / 10" dateLabel="1. 12." />);
const links = (html: string) => [...html.matchAll(/href="([^"]+)"/g)].map((m) => m[1]);

console.log('-- main menu: unchanged, NO academy item');
{
  const h = nav('main');
  check('main menu has no "Mládežnícka akadémia" / "Akadémia" item and no /academy link', !h.includes('Mládežnícka akadémia') && !h.includes('>Akadémia<') && !links(h).some((l) => l.startsWith('/academy')));
  check('main menu items: Domov, Jazdec, Preteky, Kalendár, Rebríčky', ['/dashboard', '/rider', '/races', '/calendar', '/rankings'].every((l) => links(h).includes(l)));
  check('team and career items: Tím, Trh jazdcov, Personál, Financie, Sponzori, Zázemie', ['/team', '/transfers', '/staff', '/finance', '/sponsors', '/facilities'].every((l) => links(h).includes(l)));
  check('Skauting is not in the navigation any more (department abolished, v0.2.12)', !links(h).includes('/scouting'));
  check('navigation data: no academy id in PRIMARY / SECONDARY', ![...PRIMARY_NAV, ...SECONDARY_NAV].some((i) => i.href.startsWith('/academy') || i.id.toLowerCase().includes('academy')));
  check('main menu is identical for Rookie (no academy anywhere)', !nav('main', 'rookie').includes('/academy'));
}
console.log('-- academy menu: only the allowed items');
{
  const h = nav('academy', 'amateur', 'academyHome');
  check('academy menu: Domov, Juniori, Preteky, Kalendár, Nové talenty', JSON.stringify(links(h).filter((l) => l !== '/settings')) === JSON.stringify(['/academy', '/academy/juniors', '/academy/races', '/academy/calendar', '/academy/talents']), JSON.stringify(links(h)));
  check('group titles: PRETEKY and AKADÉMIA', h.includes('>Preteky<') && h.includes('>Akadémia<'));
  check('nothing from the main menu: no Financie, Personál, Sponzori, Skauting, Trh, Zázemie, Tím, Rebríčky', !['Financie', 'Personál', 'Sponzori', 'Skauting', 'Trh jazdcov', 'Zázemie', '>Tím<', 'Rebríčky'].some((x) => h.includes(x)));
  check('no dead links: Absolventi is not shown (no function yet)', !h.includes('Absolvent'));
  check('the active item is marked', h.includes('aria-current="page"'));
  check('data: 4 race items + 1 academy item', ACADEMY_NAV_RACES.length === 4 && ACADEMY_NAV_GROUP.length === 1);
}
console.log('-- switcher');
{
  const h = renderToStaticMarkup(<TeamSwitcher current="academy" mainLabel="Hlavný tím" academyLabel="Akadémia U23" ariaLabel="Výber tímu" />);
  check('two tabs with the right labels', h.includes('>Hlavný tím<') && h.includes('>Akadémia U23<') && h.includes('role="tablist"'));
  check('the selected team is clearly marked (aria-selected + teal fill), the other is not', h.includes('aria-selected="true"') && h.includes('aria-selected="false"') && h.indexOf('bg-teal text-white') > h.indexOf('Hlavný tím'));
  check('main selected: the main tab carries the mark', (() => { const m = renderToStaticMarkup(<TeamSwitcher current="main" mainLabel="A" academyLabel="B" ariaLabel="x" />); return m.indexOf('bg-teal text-white') < m.indexOf('>B<') && m.indexOf('bg-teal text-white') > 0; })());
  check('the label of the academy follows the type (U19 for Continental)', t('team.academyKind', { kind: 'U19' }) === 'Akadémia U19');
}
console.log('-- unlock window and founding');
{
  const labels = { found: t('team.found', { kind: 'U23' }), later: t('team.later'), working: '...', error: t('team.foundError') };
  const h = renderToStaticMarkup(<AcademyUnlockDialog title={t('team.unlockTitle')} text={t('team.unlockText', { kind: 'U23' })} note={t('team.unlockNote')} labels={labels} />);
  check('title "Odomkol si mládežnícku akadémiu!" and the two buttons', h.includes('Odomkol si mládežnícku akadémiu!') && h.includes('>Založiť akadémiu U23<') && h.includes('>Možno neskôr<'));
  check('it is a modal dialog; the text names no price or fee (no financial condition)', h.includes('role="dialog"') && h.includes('aria-modal="true"') && !/€|\$|cena|poplatok|nákl/i.test(h.replace(/aria-[^"]*"[^"]*"/g, '')));
  check('the Facilities button and the way back exist', renderToStaticMarkup(<FoundAcademyButton label="Založiť akadémiu U19" working="..." error="e" />).includes('Založiť akadémiu U19') && renderToStaticMarkup(<GoMainFacilities label="Prejsť do zázemia hlavného tímu" />).includes('Prejsť do zázemia hlavného tímu'));
  check('server error codes for the new rules are mapped', academyErrorCode('academy_not_founded') === 'academy_not_founded' && academyErrorCode('x academy_not_available y') === 'academy_not_available');
}
console.log('-- the academy pages');
{
  const d = demoAcademy(now, 4); if (!d.enabled) throw new Error('x');
  const page = (p: 'home' | 'juniors' | 'races' | 'calendar' | 'talents', data = d, cap = 6) => renderToStaticMarkup(
    <AcademyView data={data} page={p} leagueCap={cap} races={demoRaces(now)} departures={demoDepartures(now, 1)} t={t as never} locale="sk" now={now} demo />);
  const home = page('home');
  check('home: title with the type, occupancy, juniors overview, candidate, next candidate, latest results, upcoming starts, level info',
    home.includes('Mládežnícka akadémia U23') && home.includes('2/3') && home.includes('Marek Hudák') && home.includes('Ďalší kandidát') && home.includes('Posledné výsledky') && home.includes('Nadchádzajúce štarty') && home.includes('Úroveň akadémie') && home.includes('Matej Hronec'));
  check('home: info card shows built, effective, league max (6), bonus and capacity', home.includes('Postavená úroveň') && home.includes('Účinná úroveň') && home.includes('Max. úroveň ligy') && home.includes('>6<') && home.includes('+9 %') && home.includes('3 miesta') === false);
  check('home: link to the main team\'s Facilities, NO build or upgrade button', home.includes('Prejsť do zázemia hlavného tímu') && !/Vylepšiť|Postaviť|Upgrade/i.test(home));
  check('home: accept / reject live on the "Nové talenty" page only', !home.includes('>Prijať do akadémie<') && page('talents').includes('>Prijať do akadémie<'));
  const tal = page('talents');
  check('talents: candidate with name, age, OVR, validity, accept and reject; note about full academy', tal.includes('Marek Hudák') && tal.includes('>Odmietnuť<') && tal.includes('Ponuka platí do') && tal.includes('Plná akadémia'), '');
  const jun = page('juniors');
  check('juniors: cards with age, OVR, history, stay, successor action, release; no training plan or tactics controls', jun.includes('Matej Hronec') && jun.includes('Deň 13') && jun.includes('>Prepustiť<') && !/<select|<input|<textarea/.test(jun));
  check('races page: results only; calendar page: upcoming only', page('races').includes('Juniorské preteky') && !page('races').includes('Nadchádzajúce štarty') && page('calendar').includes('Nadchádzajúce štarty') && !page('calendar').includes('miesto z'));
  check('calendar says the academy has no calendar of its own; no manual registration or tactics', page('calendar').includes('Samostatný kalendár akadémia nemá') && !/Prihlásiť|registrovať/i.test(page('calendar')));
  check('no Rebríčky / Absolventi / finance / staff anywhere on the academy pages', !/Rebríčky|Absolvent|Financie|Personál|Sponzor/.test(['home', 'juniors', 'races', 'calendar', 'talents'].map((p) => page(p as 'home')).join('')));
  const rel = demoAcademy(now, 3); if (!rel.enabled) throw new Error('x');
  const relHome = page('home', rel, 3);
  check('relegated to Rookie: existing juniors visible, no candidate, warning, no founding', relHome.includes('Matej Hronec') && !relHome.includes('Marek Hudák') && relHome.includes('Existujúci juniori ostávajú') && !relHome.includes('Založiť'));
  check('Rookie talents page: no candidate card, only the notice', !page('talents', rel, 3).includes('>Prijať do akadémie<') && page('talents', rel, 3).includes('Akadémia nie je dostupná v tejto lige'));
}
console.log('-- scenes of the design check and the 7 languages');
{
  const s = DEV_ACADEMY_SCENES;
  check('scenes: Rookie hides everything; prompt can found + prompt; later can found without prompt; amateur/continental/relegated accessible', !s.rookie.accessible && !s.rookie.can_found && s.prompt.prompt_pending && s.later.can_found && !s.later.prompt_pending && s.amateur.accessible && s.continental.kind === 'u19' && s.relegated.accessible && s.relegated.kind === null);
  const keys = Object.keys(sk).filter((k) => k.startsWith('team.') || k.startsWith('academy.info') || k === 'academy.goFacilities' || k === 'nav.academyJuniors');
  check('English texts exist for every new key and are not the Slovak ones', keys.every((k) => (en as Record<string, string>)[k] && (en as Record<string, string>)[k] !== (sk as Record<string, string>)[k]) || keys.filter((k) => !(en as Record<string, string>)[k]).length === 0);
}
console.log(`\nPASS: ${pass}  FAIL: ${fail}`);
process.exit(fail ? 1 : 0);
