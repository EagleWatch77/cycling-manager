/** Spustenie: npx tsx src/lib/facilities/designBonus.test.ts */
import { BONUS_SHARE_BY_LEVEL, bonusShare, effectValues, formatEffect, FACILITY_EFFECTS } from './designBonus';
import { ACADEMY_TRAINING_BONUS, academyTrainingBonus } from '../academy/config';

let pass = 0, fail = 0;
function check(name: string, cond: boolean, detail = '') {
  if (cond) { pass++; console.log(`  PASS  ${name}`); } else { fail++; console.log(`  FAIL  ${name}  ${detail}`); }
}

check('krivka má 15 úrovní, L1 = 0 %, L15 = 100 %', BONUS_SHARE_BY_LEVEL.length === 15 && BONUS_SHARE_BY_LEVEL[0] === 0 && BONUS_SHARE_BY_LEVEL[14] === 1);
check('krivka je neklesajúca', BONUS_SHARE_BY_LEVEL.every((v, i) => i === 0 || v > BONUS_SHARE_BY_LEVEL[i - 1]));
const approved = [0, 10, 20, 30, 40, 50, 60, 65, 70, 75, 80, 85, 90, 95, 100];
check('krivka = schválená tabuľka v0.2.11', approved.every((p, i) => Math.round(BONUS_SHARE_BY_LEVEL[i] * 100) === p));
check('akadémia: max × krivka = existujúci ACADEMY_TRAINING_BONUS na každej úrovni',
  Array.from({ length: 15 }, (_, i) => i + 1).every((l) => Math.abs(effectValues('academy', l)[0].fraction - academyTrainingBonus(l)) < 1e-9
    && Math.abs(effectValues('academy', l)[0].fraction - ACADEMY_TRAINING_BONUS[l - 1]) < 1e-9));
check('úroveň 15: tréning +25 % / −30 %', (() => { const v = effectValues('training', 15); return v[0].fraction === 0.25 && Math.abs(v[1].fraction - 0.30) < 1e-12; })());
check('úroveň 15: regenerácia +30 % / +20 %', (() => { const v = effectValues('recovery', 15); return Math.abs(v[0].fraction - 0.30) < 1e-12 && Math.abs(v[1].fraction - 0.20) < 1e-12; })());
check('úroveň 15: technické zázemie −30 / −40 / −30 %', (() => { const v = effectValues('technical', 15); return [0.30, 0.40, 0.30].every((m, i) => Math.abs(v[i].fraction - m) < 1e-12); })());
check('úroveň 15: akadémia +20 %', Math.abs(effectValues('academy', 15)[0].fraction - 0.20) < 1e-12);
check('úroveň 1 nedáva žiadny bonus', (['training', 'recovery', 'technical', 'academy'] as const).every((b) => effectValues(b, 1).every((e) => e.fraction === 0)));
check('úroveň 3: 20 % maxima (Rookie)', Math.abs(effectValues('training', 3)[0].fraction - 0.05) < 1e-12);
check('mimo rozsahu sa orezáva (0 -> L1, 99 -> L15)', bonusShare(0) === 0 && bonusShare(99) === 1);
check('iba akadémia je aktívna; ostatné sú plánované', Object.entries(FACILITY_EFFECTS).every(([b, defs]) => defs.every((d) => d.status === (b === 'academy' ? 'active' : 'planned'))));
check('formát: +25 % / −30 % (sk)', formatEffect(0.25, 'up', 'sk') === '+25 %' && formatEffect(0.3, 'down', 'sk') === '−30 %');
check('formát: 1 desatinné miesto a lokalizovaný oddeľovač', formatEffect(0.1625, 'up', 'sk').startsWith('+16,') && formatEffect(0.1625, 'up', 'en').startsWith('+16.'));
check('formát: nula bez znamienka', formatEffect(0, 'up', 'sk') === '0 %');

console.log(`\n  ${pass}/${pass + fail} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
