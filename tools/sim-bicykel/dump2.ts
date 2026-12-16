/** Výpis parametrov pre analýzu: kapacita životnosti podľa komponentu a úrovne, záťaž Tour podľa ligy, priemerné km Tour. Spustenie z apps/web. */
import { writeFileSync } from 'node:fs';
import { TOURS } from '../../apps/web/src/data/tours';
import { visibleStageCount } from '../../apps/web/src/lib/leagues';
import { lifeCapOf, tourLoad, tourWear, C, getCapPts } from './wear2';
const LG = ['rookie', 'amateur', 'continental', 'pro', 'elite'] as const;
const out = {
  caps: C.map((_, ci) => [1, 2, 3, 4, 5, 6, 7, 8, 9, 10].map((L) => lifeCapOf(ci, L))),
  capPts: getCapPts(),
  load: Object.fromEntries(LG.map((lg) => [lg, C.map((_, ci) => tourLoad(ci, lg))])),
  km: Object.fromEntries(LG.map((lg) => [lg, TOURS.map((t) => t.masterStages.slice(0, visibleStageCount(lg)).reduce((a, s) => a + s.distanceKm, 0))])),
  tourNames: TOURS.map((t) => t.name ?? t.id),
  wear: Object.fromEntries(LG.map((lg) => [lg, TOURS.map((_, ti) => tourWear(ti, lg))])),
};
writeFileSync('/tmp/simw2/params.json', JSON.stringify(out));
console.log('ok');
