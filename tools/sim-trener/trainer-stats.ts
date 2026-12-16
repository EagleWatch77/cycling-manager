/** Vývoj skúseností trénera podľa scenárov (rovnaké semená manažérov ako v sim.ts). Výstup: /tmp/simres/trainer.json */
import { writeFileSync } from 'node:fs';
import { makeTrainer } from './sim';
const N = 10000, out: Record<string, number[][]> = {};
for (const sc of ['long', 'repl'] as const) {
  const rows: number[][] = [];
  for (let c = 1; c <= 10; c++) {
    let s1 = 0, s10 = 0, full = 0, hire = 0;
    for (let i = 0; i < N; i++) { const t = makeTrainer(20261216 + i, sc, 14); const e1 = t(c, 1), e10 = t(c, 10); s1 += e1; s10 += e10; if (e10 >= 100) full++; }
    rows.push([c, s1 / N, s10 / N, 100 * full / N]);
  }
  out[sc] = rows;
}
writeFileSync('/tmp/simres/trainer.json', JSON.stringify(out)); console.log(JSON.stringify(out));
