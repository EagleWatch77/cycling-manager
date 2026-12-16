/** Kalibrácia: technické opotrebovanie bez servisu na Tour (bez šumu, úroveň 1) podľa ligy a Tour → /tmp/simw/calib.json */
import { writeFileSync } from 'node:fs';
import { TOURS } from '../../apps/web/src/data/tours';
import { visibleStageCount, LEAGUES } from '../../apps/web/src/lib/leagues';
import * as W from './wear';
const out: any = {};
// kópia výpočtu zo wear.ts: použijeme simulate() s jedným manažérom bez šumu nejde, preto počítame priamo cez simulate na politike 'none' a N=1 nie je deterministické; tu opakujeme vzorec
const { TARGET, C } = W as any;
for (const lg of LEAGUES) {
  out[lg] = TOURS.map((t, ti) => ({ tour: t.name, stages: Math.min(visibleStageCount(lg), t.masterStages.length), km: t.masterStages.slice(0, visibleStageCount(lg)).reduce((a, s) => a + s.distanceKm, 0), wear: (W as any).tourWear(ti, lg) }));
}
writeFileSync('/tmp/simw/calib.json', JSON.stringify({ target: TARGET, byLeague: out }, null, 1));
console.log('calib OK');
