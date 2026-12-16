/** Kalibrácia kapacity životnosti (štandardné Tour) tak, aby skutočný priemerný vek kusu (v Tour ligy) pri ligovom strope, bez mechanika, politike 'predict'
 *  a starostlivom manažérovi zodpovedal schváleným cieľom (rám 6,4→8; kolesá 5→6,4; plášte ~1; brzdy 2→2,4; pohon 3→4 Tour Rookie→Elite).
 *  Spustenie: cd apps/web && tsx --tsconfig tsconfig.json ../../tools/sim-bicykel/calib2.ts */
import { writeFileSync } from 'node:fs';
import { simulate, getCapPts, setCapPts, tourLoad, LIFE_TARGET_TOURS, C } from './wear2';
const LG = ['rookie', 'amateur', 'continental', 'pro', 'elite'] as const;
const want = (ci: number, i: number) => { const [lo, hi] = LIFE_TARGET_TOURS[C[ci]]; return ci === 2 ? 1.15 + 0.0 * i : lo + (hi - lo) * i / 4; };
let caps = getCapPts().map((r) => r.slice());
for (let it = 0; it < 7; it++) {
  setCapPts(caps);
  const nxt = caps.map((r) => r.slice());
  let worst = 0;
  for (let i = 0; i < 5; i++) {
    const r = simulate({ id: 'c', league: LG[i], N: 500, seasons: 14, levels: 'cap', wearL10: 0.65, policy: 'predict', steady: true } as any);
    for (let ci = 0; ci < 5; ci++) {
      const obs = r.lifeToursSum[ci] / Math.max(1, r.lifeStagesN[ci]);   // Tour na kus
      const w = want(ci, i); worst = Math.max(worst, Math.abs(obs / w - 1));
      if (ci === 2) continue;          // plášte: kapacita = rezerva na najnáročnejšiu Tour (nekalibruje sa)
      nxt[ci][i] = caps[ci][i] * Math.pow(w / obs, 0.8);
    }
  }
  console.log('iter', it, 'max odchýlka', (100 * worst).toFixed(1) + ' %');
  caps = nxt;
}
// monotónnosť a zápis
for (let ci = 0; ci < 5; ci++) for (let i = 1; i < 5; i++) caps[ci][i] = Math.max(caps[ci][i], caps[ci][i - 1] * 1.02);
writeFileSync(new URL('./' + (process.env.LIFE_CAL ?? 'life_cal.json'), import.meta.url), JSON.stringify({ note: 'kapacita životnosti v štandardných Tour pri úrovniach 2/4/6/8/10 (ligové stropy)', caps }, null, 1));
console.log(JSON.stringify(caps.map((r) => r.map((x) => +x.toFixed(2)))));
