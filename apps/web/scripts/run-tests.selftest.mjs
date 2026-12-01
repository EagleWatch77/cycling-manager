/** Self-test of the failure judgement: node scripts/run-tests.selftest.mjs */
import { failedLines } from './run-tests.mjs';
const cases = [
  ['PASS: 22  FAIL: 0', 0], ['passed 85, failed 0', 0], ['  PASS  something', 0], ['  FAIL  a check (got 1)', 1], ['FAIL a check', 1],
  ['PASS: 3  FAIL: 2', 1], ['passed 5, failed 1', 1], ['  PASS  x\n  FAIL  y\n  FAIL  z', 2], ['FAIL: 0\nFAIL: 0', 0],
];
let bad = 0;
for (const [text, n] of cases) { const got = failedLines(text).length; if (got !== n) { bad++; console.log(`WRONG: ${JSON.stringify(text)} -> ${got}, want ${n}`); } }
console.log(bad ? `${bad} wrong` : `selftest OK (${cases.length} cases)`);
process.exit(bad ? 1 : 0);
