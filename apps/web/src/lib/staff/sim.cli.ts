/**
 * Staff development simulation: experience and weekly salary over 10 and 20 seasons for different starting experience, plus the offer probabilities by
 * club season. Pure TypeScript mirror of the SQL formulas (the SQL itself is compared with this file by supabase/tests/staff.test.sh, section "parity").
 * Run (from apps/web):  npx tsx --tsconfig tsconfig.json src/lib/staff/sim.cli.ts > ../../docs/personal/SIMULACIA_PERSONALU.md
 * ALL numbers are TESTING values (BALANCE_PLACEHOLDER), base salary 100 for every profession.
 */
import { STAFF_DISTRIBUTION, STAFF_OFFERS } from './config';
import { memberStats, weekStart } from './formulas';

const eur = (n: number) => n.toLocaleString('sk-SK').replace(/ /g, ' ') + ' €';
const M0 = weekStart(30);                                // hired exactly on a game-week boundary
const at = (w: number) => new Date(M0.getTime() + w * 7 * 86_400_000);
const starts = [1, 10, 20, 50, 90, 100];

function table(seasons: number): string {
  const rows: string[] = [];
  rows.push(`| Sezóna | ${starts.map((s) => `štart ${s} %`).join(' | ')} |`);
  rows.push(`|---:|${starts.map(() => '---:').join('|')}|`);
  for (let s = 0; s <= seasons; s++) {
    if (seasons > 10 && s % 2 === 1 && s > 10) continue;
    rows.push(`| ${s} | ${starts.map((st) => { const m = memberStats('coach', st, M0, null, at(s * 10)); return `${m.experience} % · ${eur(m.salary)}`; }).join(' | ')} |`);
  }
  return rows.join('\n');
}
function reach(st: number) { for (let w = 0; w < 100000; w++) if (memberStats('coach', st, M0, null, at(w)).experience >= 100) return w; return -1; }
function cumulative(st: number, seasons: number) { let sum = 0; for (let w = 0; w < seasons * 10; w++) sum += memberStats('coach', st, M0, null, at(w)).salary; return sum; }

/** probability of each experience range for a club season (analytic, the distribution truncated at the season maximum, density kept) */
function probs(max: number) {
  const parts = STAFF_DISTRIBUTION.map((b) => ({ ...b, w: b.min > max ? 0 : b.weight * (Math.min(b.max, max) - b.min + 1) / (b.max - b.min + 1) }));
  const tot = parts.reduce((s, b) => s + b.w, 0);
  return parts.map((b) => ({ range: `${b.min}–${b.max} %`, p: b.w / tot }));
}
// Monte Carlo check of the same distribution (a fixed-seed generator, 200 000 draws)
function mc(max: number): number[] {
  let seed = 123456789; const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };
  const tot = STAFF_DISTRIBUTION.reduce((s, b) => s + (b.min > max ? 0 : b.weight * (Math.min(b.max, max) - b.min + 1) / (b.max - b.min + 1)), 0);
  const hits = STAFF_DISTRIBUTION.map(() => 0); const N = 200_000;
  for (let i = 0; i < N; i++) {
    let u = rnd() * tot;
    for (let k = 0; k < STAFF_DISTRIBUTION.length; k++) { const b = STAFF_DISTRIBUTION[k]; if (b.min > max) continue; const w = b.weight * (Math.min(b.max, max) - b.min + 1) / (b.max - b.min + 1); if (u < w) { hits[k]++; break; } u -= w; }
  }
  return hits.map((h) => h / N);
}

const out: string[] = [];
out.push('# Simulácia vývoja personálu (TESTOVACIE hodnoty)\n');
out.push('Všetky čísla sú **BALANCE_PLACEHOLDER**: základný plat 100 € pre každú profesiu, rast skúseností +2 body za celý herný týždeň, plat = round(100 × 2^(skúsenosti/25) × 1,15^bloky). Zamestnanec nastúpi presne na začiatku herného týždňa. Bunka = skúsenosti · týždenný plat po uplynutí sezóny (10 herných týždňov). Vypočítané TypeScript zrkadlom vzorcov; jeho zhodu s databázou kontroluje test `staff.test.sh` (časť „parity“).\n');
out.push('## 10 sezón\n'); out.push(table(10) + '\n');
out.push('## 20 sezón (od 10. sezóny každá druhá)\n'); out.push(table(20) + '\n');
out.push('## Kedy sa dosiahne 100 % a koľko to stojí\n');
out.push('| Štart | 100 % po týždňoch | po sezónach | Celkový plat za 10 sezón | Celkový plat za 20 sezón | Plat po 10 sezónach | Plat po 20 sezónach |');
out.push('|---:|---:|---:|---:|---:|---:|---:|');
for (const st of starts) out.push(`| ${st} % | ${reach(st)} | ${(reach(st) / 10).toFixed(1)} | ${eur(cumulative(st, 10))} | ${eur(cumulative(st, 20))} | ${eur(memberStats('coach', st, M0, null, at(100)).salary)} | ${eur(memberStats('coach', st, M0, null, at(200)).salary)} |`);
out.push('\nPoznámka: po dosiahnutí 100 % skúsenosti už nerastú, ale plat rastie o 15 % každých ďalších 10 odpracovaných týždňov (týždeň dosiahnutia 100 % sa do prvého bloku nepočíta; kto nastúpi so 100 %, počíta od nástupu). Plat nemá herný strop, len technickú ochranu pred pretečením (9 007 199 254 740 991).\n');
out.push('## Udržateľnosť: plný tím piatich profesií na 100 % (všetci nastúpili naraz so 100 %)\n');
out.push('| Po sezónach | Plat jedného | Týždenne päť zamestnancov | Za sezónu (10 týždňov) |'); out.push('|---:|---:|---:|---:|');
for (const s of [0, 1, 2, 3, 5, 10, 15, 20]) { const one = memberStats('coach', 100, M0, null, at(s * 10)).salary; out.push(`| ${s} | ${eur(one)} | ${eur(one * 5)} | ${eur(one * 5 * 10)} |`); }
out.push('\n## Pravdepodobnosť rozsahov skúseností ponúk podľa veku klubu\n');
out.push('Rozdelenie je zadané pásmami s váhou, vnútri pásma rovnomerne; pásmo orezané maximom sezóny klubu si zachová hustotu (podmienené rozdelenie). Zhoda analytického výpočtu s 200 000 simulovanými ponukami je v stĺpci „simulácia“.\n');
out.push('| Sezóna klubu | Max. skúsenosti | ' + STAFF_DISTRIBUTION.map((b) => `${b.min}–${b.max} %`).join(' | ') + ' |'); out.push('|---:|---:|' + STAFF_DISTRIBUTION.map(() => '---:').join('|') + '|');
STAFF_OFFERS.maxByClubSeason.forEach((max, i) => { const p = probs(max); const m = mc(max); out.push(`| ${i + 1}${i === 4 ? '+' : ''} | ${max} % | ` + p.map((x, k) => `${(x.p * 100).toFixed(1)} % (sim. ${(m[k] * 100).toFixed(1)} %)`).join(' | ') + ' |'); });
const p90 = probs(100)[5].p;
out.push(`\nPonuka v rozsahu 90–100 % je pre klub v 5. sezóne a ďalej **${(p90 * 100).toFixed(1)} %** na ponuku. Šanca, že medzi troma ponukami jednej profesie je aspoň jedna z nich: **${((1 - (1 - p90) ** 3) * 100).toFixed(1)} %** týždenne; medzi všetkými 15 ponukami (Elite, všetkých päť profesií): **${((1 - (1 - p90) ** 15) * 100).toFixed(1)} %** týždenne. Pre sezóny klubu 1 až 4 je pravdepodobnosť 0 %.`);
console.log(out.join('\n'));
