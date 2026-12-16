/**
 * Prints ONE SQL statement that evaluates 1500 deterministic cases (profession, start, hire, end, moment) with the DATABASE function staff_member_stats and counts the cases
 * where its experience, weeks, blocks or salary differ from this TypeScript mirror. Used by supabase/tests/staff.test.sh ("parity"): the result must be 0 bad of 1500.
 */
import { STAFF_PROFESSIONS } from './config';
import { memberStats, weekStart } from './formulas';

let seed = 20261202; const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };
const int = (a: number, b: number) => a + Math.floor(rnd() * (b - a + 1));
const iso = (d: Date) => d.toISOString().replace('T', ' ').replace('Z', '+00');
const rows: string[] = [];
for (let i = 0; i < 1500; i++) {
  const p = STAFF_PROFESSIONS[int(0, 4)];
  const start = i % 11 === 0 ? 100 : i % 13 === 0 ? int(97, 100) : int(1, 100);
  const base = weekStart(int(0, 300));
  const kind = i % 5;                                                     // 0: exactly on a boundary, 1: one second after, 2..4: random moment of the week
  const hired = new Date(base.getTime() + (kind === 0 ? 0 : kind === 1 ? 1000 : int(0, 7 * 86_400 - 1) * 1000));
  const ended = i % 3 === 0 ? new Date(hired.getTime() + int(0, 60 * 7 * 86_400) * 1000) : null;
  const at = new Date(hired.getTime() + int(0, 400 * 7 * 86_400) * 1000);
  const m = memberStats(p, start, hired, ended, at);
  rows.push(`('${p}', ${start}, '${iso(hired)}', ${ended ? `'${iso(ended)}'` : 'null'}, '${iso(at)}', ${m.experience}, ${m.salary}, ${m.weeks}, ${m.periods})`);
}
console.log(`select count(*) filter (where (s->>'experience')::int <> e or (s->>'salary')::bigint <> sal or (s->>'weeks')::int <> w or (s->>'periods')::int <> per) || ' bad of ' || count(*) from (
  select public.staff_member_stats(p, st, h::timestamptz, en::timestamptz, a::timestamptz) s, e, sal, w, per from (values
${rows.join(',\n')}
  ) v(p, st, h, en, a, e, sal, w, per)) x;`);
