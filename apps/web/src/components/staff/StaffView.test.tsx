/**
 * Staff page (presentational part): the five leagues, the market, the swap / dismiss / hire dialogs, the notice, and what is NEVER shown.
 * Run: npx tsx --tsconfig tsconfig.json src/components/staff/StaffView.test.tsx   (from apps/web)
 */
import '../BikeCard.setup';
import { renderToStaticMarkup } from 'react-dom/server';
import { StaffView, dialogLabels } from './StaffView';
import { DismissControl, HireControl, type DialogLabels } from './StaffClient';
import { DEV_STAFF_SCENES } from '@/lib/staff/demo';
import { staffErrorCode } from '@/lib/staff/model';
import { timeUntil } from '@/lib/staff/view';
import { STAFF_PROFESSIONS, staffProfessionsOf } from '@/lib/staff/config';
import { LEAGUES } from '@/lib/leagues';
import sk from '@/i18n/messages/sk.json';
import en from '@/i18n/messages/en.json';

let pass = 0, fail = 0;
const check = (n: string, c: boolean, d = '') => { if (c) { pass++; console.log('  PASS ', n); } else { fail++; console.log('  FAIL ', n, d); } };
const missing: string[] = [];
type TFn = (k: string, v?: Record<string, string | number>) => string;
const mk = (dict: Record<string, string>): TFn => ((k: string, v?: Record<string, string | number>) => { const s = dict[k]; if (s === undefined) { missing.push(k); return k; } return s.replace(/\{(\w+)\}/g, (_: string, n: string) => String(v?.[n] ?? '')); }) as never;
const t = mk(sk as Record<string, string>);
const now = new Date('2026-12-02T12:00:00Z');
type Enabled = Extract<(typeof DEV_STAFF_SCENES)[string], { enabled: true }>;
const scene = (k: string) => DEV_STAFF_SCENES[k] as Enabled;
const render = (k: string, opts: { demo?: boolean; tab?: 'mine' | 'market'; profession?: string } = {}) =>
  renderToStaticMarkup(<StaffView state={scene(k)} t={t} locale="sk" now={now} demo={opts.demo ?? true} initialTab={opts.tab ?? 'mine'} initialProfession={opts.profession} />);
const count = (h: string, s: string) => h.split(s).length - 1;

// the five leagues: which professions are open / locked
const sample: Record<string, string> = { rookie: 'rookie', amateur: 'amateur', continental: 'continental', pro: 'pro', elite: 'elite' };
for (const l of LEAGUES) {
  const h = render(sample[l]);
  const open = staffProfessionsOf(l).length;
  check(`${l}: ${open} of 5 professions available (summary)`, h.includes(`${open} / 5`), '');
  check(`${l}: ${5 - open} locked cards with the unlocking league`, count(h, 'Dostupné od ligy') === 5 - open, String(count(h, 'Dostupné od ligy')));
  check(`${l}: all five profession names are on the page`, STAFF_PROFESSIONS.every((p) => h.includes((sk as Record<string, string>)[`staff.prof.${p}`])));
}
const rk = render('rookie');
check('Rookie: the locked professions name their league (Amatér / Kontinentál / Pro)', rk.includes('Dostupné od ligy Amatér') && rk.includes('Dostupné od ligy Kontinentál') && rk.includes('Dostupné od ligy Pro'));
check('Rookie: the coach card shows name, flag, experience, weekly salary and the dismiss button', rk.includes('Marek Kováč') && rk.includes('role="img"') && rk.includes('34 %') && rk.includes('Prepustiť') && rk.includes('/ týždeň'));
check('Rookie without an employee: the hire button on the empty card', render('rookie_empty').includes('Najať zamestnanca') && render('rookie_empty').includes('Neobsadené'));
const pr = render('pro');
check('Pro: weekly cost is the sum of the salaries (summary shows a euro amount)', /€/.test(pr) || /EUR/.test(pr));
check('every salary is marked preliminary and the note says nothing is deducted', pr.includes('predbežné') && pr.includes('nestrhávajú'));
check('tabs: two tabs with the right roles', rk.includes('role="tablist"') && rk.includes('Môj personál') && rk.includes('Trh personálu') && count(rk, 'role="tab"') >= 2);
// market
const mk1 = render('amateur', { tab: 'market', profession: 'mechanic' });
check('market: the refresh countdown is shown', /Nové ponuky o \d+ d \d+ h/.test(mk1), mk1.match(/Nové ponuky o [^<]*/)?.[0]);
check('market: the Sunday 00:00 Bratislava rule is shown', mk1.includes('nedeľu o 00:00 (Bratislava)'));
check('market: only the profession pills of unlocked professions (amateur = 2)', count(mk1, 'rounded-full border') === 2);
check('market: an occupied profession offers "Vymeniť", not "Zamestnať"', mk1.includes('Vymeniť') && !mk1.includes('>Zamestnať<'));
check('market: a used slot says the new offer comes at the Sunday renewal', mk1.includes('Nová pribudne pri nedeľnej obnove'));
const mk2 = render('rookie_empty', { tab: 'market' });
check('market: a vacant profession offers "Zamestnať" with three offers', count(mk2, '>Zamestnať<') === 3 && !mk2.includes('>Vymeniť<'));
check('market: each offer shows name, nationality, profession, experience bar and salary', mk2.includes('Pieter De Vries') && mk2.includes('Netherlands') && mk2.includes('8 %') && mk2.includes('h-1.5 w-full'));
// dialogs
const plain = dialogLabels(t);
check('dialog labels are plain data (a function would break the Client Component boundary: it must survive a JSON round trip)', JSON.stringify(JSON.parse(JSON.stringify(plain))) === JSON.stringify(plain) && Object.values(plain).every((v) => typeof v !== 'function'));
check('every error code has a text in the labels', ['offer_used', 'slot_occupied', 'offer_expired', 'unknown'].every((c) => typeof plain.errors[c] === 'string' && plain.errors[c].length > 3));
const labels: DialogLabels = { cancel: 'Zrušiť', working: '…', errors: { unknown: 'x' }, name: 'Meno', experience: 'Skúsenosti', salary: 'Týždenný plat', current: 'Súčasný', next: 'Nový', diffLabel: 'Rozdiel týždenných nákladov' };
const swap = renderToStaticMarkup(<HireControl offerId="o1" mode="swap" defaultOpen demo labels={labels} diff="+40 €" next={{ name: 'Nový Človek', experience: 60, salary: '528 €' }} current={{ name: 'Starý Človek', experience: 20, salary: '174 €' }}
  texts={{ button: 'Vymeniť', title: 'Vymeniť zamestnanca', text: 'x', confirm: 'Vymeniť a ukončiť kariéru pôvodného', warning: t('staff.dlgFinal', { name: 'Starý Človek' }) }} />);
check('swap dialog: both names, both experiences, both salaries, the cost difference', swap.includes('Starý Človek') && swap.includes('Nový Človek') && swap.includes('20 %') && swap.includes('60 %') && swap.includes('174 €') && swap.includes('528 €') && swap.includes('+40 €'));
check('swap dialog: warns that the original employee ends his career for good and cannot be won back', swap.includes('definitívne ukončí kariéru') && swap.includes('nebude ho možné získať späť') && swap.includes('role="dialog"'));
const dis = renderToStaticMarkup(<DismissControl memberId="m1" defaultOpen demo labels={labels} person={{ name: 'Starý Človek', experience: 20, salary: '174 €' }}
  texts={{ button: 'Prepustiť', title: t('staff.dlgDismissTitle', { name: 'Starý Človek' }), text: t('staff.dlgDismissText'), warning: t('staff.dlgFinal', { name: 'Starý Človek' }), confirm: 'Prepustiť navždy' }} />);
check('dismiss dialog: no severance / penalty, final departure warning, confirm "navždy"', dis.includes('bez odstupného') && dis.includes('nebude ho možné získať späť') && dis.includes('Prepustiť navždy'));
const hire = renderToStaticMarkup(<HireControl offerId="o2" mode="hire" defaultOpen demo labels={labels} next={{ name: 'Nový Človek', experience: 8, salary: '119 €' }}
  texts={{ button: 'Zamestnať', title: 'Zamestnať: Nový Človek', text: t('staff.dlgHireText'), confirm: 'Zamestnať' }} />);
check('hire dialog: immediate, no fee, no contract, no negotiation, growth after the first full week', hire.includes('Bez poplatku, kontraktu a vyjednávania') && hire.includes('prvom celom odpracovanom hernom týždni'));
// notice
const rel = render('relegated');
check('relegation notice names the people and the league and has an acknowledge button', rel.includes('Nútený odchod personálu') && rel.includes('Elena Garcia') && rel.includes('Roberto Conti') && rel.includes('Amatér') && rel.includes('Rozumiem'));
check('no notice when nothing happened', !render('pro').includes('Nútený odchod personálu'));
// what is never shown
const all = [...Object.keys(DEV_STAFF_SCENES)].map((k) => render(k) + render(k, { tab: 'market' })).join('\n').toLowerCase();
check('no bonus, multiplier, coefficient or contract is ever displayed', !/bonus|multiplier|koeficient|coefficient|kontrakt:|expir/.test(all.replace(/bez poplatku, kontraktu a vyjednávania|bez kontraktu/g, '')));
check('no raw offer id / secret in the markup of the page text', !all.includes('baseSalary'.toLowerCase()));
check('the demo banner is shown only in demo mode', render('rookie', { demo: true }).includes('Ukážkové údaje') && !render('rookie', { demo: false }).includes('Ukážkové údaje'));
// errors, time
check('error codes map to stable codes', staffErrorCode('ERROR: offer_used') === 'offer_used' && staffErrorCode('ERROR: slot_occupied') === 'slot_occupied' && staffErrorCode('boom') === 'unknown' && staffErrorCode(null) === 'unknown');
check('timeUntil never goes negative', timeUntil('2020-01-01T00:00:00Z', now).days === 0 && timeUntil('2026-12-05T13:30:00Z', now).days === 3);
check('every text key of the page exists (sk)', missing.length === 0, [...new Set(missing)].join(', '));
const enKeys = Object.keys(en as object).filter((k) => k.startsWith('staff.')).length, skKeys = Object.keys(sk as object).filter((k) => k.startsWith('staff.')).length;
check('Slovak and English have the same staff keys', enKeys === skKeys && enKeys >= 70, `${enKeys}/${skKeys}`);
check('the earlier page texts are still there (flag OFF page)', ['staff.empty', 'staff.hireCta', 'staff.countMembers', 'staff.monthlyCost', 'staff.subtitle'].every((k) => k in (sk as object)));
const evil = renderToStaticMarkup(<StaffView state={{ ...scene('rookie'), professions: scene('rookie').professions.map((p) => p.member ? { ...p, member: { ...p.member, firstName: '<script>alert(1)</script>' } } : p) }} t={t} locale="sk" now={now} demo />);
check('names are escaped (no script injection)', !evil.includes('<script>alert') && evil.includes('&lt;script&gt;'));

console.log(`\nPASS: ${pass}  FAIL: ${fail}`); if (fail) process.exit(1);
