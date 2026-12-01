#!/usr/bin/env node
/**
 * Runs every *.test.ts / *.test.tsx under src with tsx and judges each file by FACTS, not by the word "FAIL":
 *   - a non-zero exit code is a failure (ERR),
 *   - a line that reports a failed check is a failure: a line starting with "FAIL " (a check name follows), "FAIL: <n>" / "failed <n>" with n > 0,
 *   - the summary text "FAIL: 0" / "failed 0" is NOT a failure.
 * Usage (from apps/web):  node scripts/run-tests.mjs [filter]      Exit code 1 when any file failed. Prints one line per file and a summary.
 */
import { spawnSync } from 'node:child_process';
import { readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const filter = process.argv[2] ?? '';
const walk = (d) => readdirSync(d).flatMap((n) => { const p = join(d, n); return statSync(p).isDirectory() ? walk(p) : /\.test\.tsx?$/.test(n) ? [p] : []; });
const files = walk('src').filter((f) => f.includes(filter)).sort();

/** The failed-check lines of one output (exported shape is tested in scripts/run-tests.selftest.mjs). */
export function failedLines(output) {
  return output.split('\n').filter((l) => {
    if (/^\s*(?:✗\s*)?FAIL\s+\S/.test(l) && !/^\s*FAIL:/.test(l)) return true;           // "  FAIL  name (detail)"
    const m = l.match(/\bFAIL:\s*(\d+)/i) ?? l.match(/\bfailed[:\s]+(\d+)/i);
    return m ? Number(m[1]) > 0 : false;                                                  // summary lines: only when the count is above 0
  });
}

if (import.meta.url === `file://${process.argv[1]}` || process.argv[1]?.endsWith('run-tests.mjs')) {
  let ok = 0; const bad = [];
  for (const f of files) {
    const r = spawnSync('npx', ['--no-install', 'tsx', '--tsconfig', 'tsconfig.json', f], { encoding: 'utf8', timeout: 180000, shell: process.platform === 'win32' });
    const out = `${r.stdout ?? ''}\n${r.stderr ?? ''}`;
    const failed = failedLines(out);
    if (r.status !== 0) { bad.push(f); console.log(`ERR   ${f}  (exit ${r.status})`); }
    else if (failed.length) { bad.push(f); console.log(`FAIL  ${f}  (${failed[0].trim().slice(0, 90)})`); }
    else { ok++; console.log(`OK    ${f}`); }
  }
  console.log(`\n${ok} OK, ${bad.length} not OK of ${files.length}${bad.length ? `: ${bad.join(', ')}` : ''}`);
  process.exit(bad.length ? 1 : 0);
}
