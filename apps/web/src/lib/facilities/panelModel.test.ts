/** Spustenie: npx tsx src/lib/facilities/panelModel.test.ts */
import { visibleMax, upgradeState, dependentMax, levelView, PANEL_ORDER } from './panelModel';
import { maxFacilityLevel, LEAGUES } from '../leagues';

let pass = 0, fail = 0;
function check(name: string, cond: boolean, detail = '') {
  if (cond) { pass++; console.log(`  PASS  ${name}`); } else { fail++; console.log(`  FAIL  ${name}  ${detail}`); }
}
const j = (x: unknown) => JSON.stringify(x);

// Všetkých päť ligových limitov
const expected = { rookie: 3, amateur: 6, continental: 9, pro: 12, elite: 15 } as const;
for (const lg of LEAGUES) check(`liga ${lg}: viditeľné úrovne 1–${expected[lg]}`, visibleMax(maxFacilityLevel(lg)) === expected[lg]);

// Rookie, budovy na L1: 1/3, ukazovateľ s 3 segmentmi, ďalšie vylepšenie dostupné (L1 -> L2) pre Tímové centrum aj závislé (TC 1 -> limit 4)
{
  const v = levelView(1, 1, 3);
  check('Rookie L1: 1/3 a 3 segmenty', v.effective === 1 && v.segments === 3 && !v.builtAboveEffective);
  check('Rookie L1: Tímové centrum sa dá vylepšiť na 2', j(upgradeState('teamCenter', 1, 3, 1)) === j({ kind: 'available', from: 1, to: 2 }));
  check('Rookie L1: tréning sa dá vylepšiť na 2', j(upgradeState('training', 1, 3, 1)) === j({ kind: 'available', from: 1, to: 2 }));
}
// Rookie s dosiahnutým maximom 3
for (const id of PANEL_ORDER) check(`Rookie L3: ${id} = maximum ligy`, upgradeState(id, 3, 3, 3).kind === 'leagueMax');
// Elite s 15
check('Elite L15: maximum ligy (nezobrazí sa viac)', upgradeState('training', 15, 15, 15).kind === 'leagueMax' && visibleMax(15) === 15);

// Limit Tímového centra +3: TC 1 -> závislé max 4; v Amateur (6) sa tréning na 4 zastaví
check('Amateur, TC 1, tréning 4: blokuje Tímové centrum (max 4)', j(upgradeState('training', 4, 6, 1)) === j({ kind: 'teamCenterLimit', allowedMax: 4 }));
check('Amateur, TC 1, tréning 3: ešte dostupné', upgradeState('training', 3, 6, 1).kind === 'available');
check('Amateur, TC 3, tréning 4: dostupné (limit 6)', upgradeState('training', 4, 6, 3).kind === 'available');
check('limit TC platí pre regeneráciu aj technické zázemie', upgradeState('recovery', 4, 9, 1).kind === 'teamCenterLimit' && upgradeState('technical', 4, 9, 1).kind === 'teamCenterLimit');
check('limit TC neplatí pre samotné TC ani akadémiu', upgradeState('teamCenter', 4, 9, 1).kind === 'available' && upgradeState('academy', 4, 9, 1).kind === 'available');
check('nezávislý limit akadémie: akadémia 6 pri TC 1 v Amateur = maximum ligy, nie limit TC', upgradeState('academy', 6, 6, 1).kind === 'leagueMax');
check('ligový limit má prednosť pred TC pri rovnosti', upgradeState('training', 6, 6, 1).kind === 'leagueMax');
check('dependentMax: TC1 -> 4, TC1 v Rookie -> 3, TC12 v Elite -> 15', dependentMax(6, 1) === 4 && dependentMax(3, 1) === 3 && dependentMax(15, 12) === 15);

// Zostup: vybudované 9 v Amateur (6) -> účinná 6, nič sa nestratilo; po postupe sa obnoví
{
  const down = levelView(9, 6, 6);
  check('zostup: vybudované 9, účinná 6, segmenty 6, príznak "vybudované vyššie"', down.built === 9 && down.effective === 6 && down.segments === 6 && down.builtAboveEffective);
  check('zostup: vylepšovanie = maximum ligy', upgradeState('training', 9, 6, 9).kind === 'leagueMax');
  const back = levelView(9, 9, 9);
  check('po postupe sa účinok obnoví (účinná 9)', back.effective === 9 && !back.builtAboveEffective);
}
check('účinná úroveň sa nikdy nezobrazí nad segmentmi', levelView(5, 5, 3).effective === 3);

console.log(`\n  ${pass}/${pass + fail} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
