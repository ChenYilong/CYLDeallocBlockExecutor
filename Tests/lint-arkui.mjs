// ArkUI `struct` sources, which the TypeScript parser of lint/profile.json cannot read, checked by DevEco Studio's codelinter.
// DevEco Studio is needed, so this runs on a Mac that has it (Tests/run-local-ci.sh) and not on GitHub runners.
// Rules: lint/arkui-code-linter.json5. Samples first (lint/tests/arkui), then every .ets file under HarmonyOS/.
// Exit 0: clean; 1: a finding of severity error, or a failed sample; 2: the tool could not run.
// Usage: node Tests/lint-arkui.mjs   (DEVECO: the Contents folder, default /Applications/DevEco-Studio.app/Contents)
import { spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// As gate.max_warnings of lint/profile.json: the warnings of today, so a new one fails.
const maxWarnings = 2;

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const deveco = process.env.DEVECO || '/Applications/DevEco-Studio.app/Contents';
const tool = join(deveco, 'plugins/codelinter');
const fail = (message, code) => { console.error(`error: ${message}`); process.exit(code); };
if (!existsSync(join(tool, 'index.js'))) fail(`no codelinter under ${deveco}; set DEVECO`, 2);
const sdk = JSON.parse(readFileSync(join(deveco, 'sdk/default/sdk-pkg.json'), 'utf8')).data;

// The tool gets a copy of the files git knows: it may write into the project it checks.
const work = realpathSync(mkdtempSync(join(tmpdir(), 'cyl-arkui.')));
process.on('exit', () => rmSync(work, { recursive: true, force: true }));
// A fixed path, not a PATH lookup: this runs on a Mac only, where git is here.
const listed = spawnSync('/usr/bin/git', ['ls-files', '-z', '--', 'HarmonyOS'], { cwd: root, encoding: 'utf8' });
if (listed.status !== 0) fail(`git ls-files: ${listed.stderr}`, 2);
const files = listed.stdout.split('\0').filter((f) => f && existsSync(join(root, f)));
for (const file of files) {
  mkdirSync(join(work, dirname(file)), { recursive: true });
  cpSync(join(root, file), join(work, file));
}
const project = join(work, 'HarmonyOS');
const samples = ['bad', 'good'].map((kind) => ({ kind, path: join(project, `entry/src/main/ets/pages/CylSample_${kind}.ets`) }));
for (const { kind, path } of samples) cpSync(join(root, `lint/tests/arkui/eqeqeq.${kind}.sample`), path);
const sources = files.filter((f) => f.endsWith('.ets')).map((f) => join(work, f));
if (sources.length === 0) fail('no .ets file to lint', 2);
const wanted = [...samples.map((s) => s.path), ...sources];

const result = spawnSync(join(deveco, 'tools/node/bin/node'), [join(tool, 'index.js'),
  '--config', join(root, 'lint/arkui-code-linter.json5'), '--sdkPath', join(deveco, 'sdk'), '--project', project, '--workdir', tool,
  '--logPath', join(work, 'log'), '--product', 'default', '--sdkNumberVersion', sdk.apiVersion, '--sdkStringVersion', sdk.platformVersion,
  '--dir', JSON.stringify(wanted)], { cwd: project, encoding: 'utf8', maxBuffer: 1 << 28, env: { ...process.env, DEVECO_SDK_HOME: join(deveco, 'sdk') } });
if (result.error) fail(result.error.message, 2);

// One JSON object per line: progress messages, and one `{ filePath, defects }` per checked file.
const found = new Map();
for (const line of result.stdout.split('\n')) {
  let entry;
  try { entry = JSON.parse(line); } catch { continue; }
  if (entry.messageType === -1 || String(entry.content).startsWith('Some error occurred')) fail(String(entry.content), 2);
  if (entry.filePath && entry.defects) found.set(entry.filePath, [...(found.get(entry.filePath) ?? []), ...entry.defects]);
}
const unchecked = wanted.filter((path) => !found.has(path));
if (unchecked.length) fail(`codelinter reported nothing about ${unchecked.join(', ')} (exit ${result.status})\n${result.stdout.slice(-2000)}`, 2);

let failed = false;
const [bad, good] = samples.map((s) => found.get(s.path).filter((d) => d.ruleId === 'eqeqeq'));
if (bad.length === 0) { console.error('FAIL the bad sample is not reported'); failed = true; }
if (good.length !== 0) { console.error('FAIL the good sample is reported'); failed = true; }
let errors = 0;
let others = 0;
// Every file the tool reports on, module files included, apart from the samples.
for (const [path, defects] of found) {
  if (samples.some((s) => s.path === path)) continue;
  for (const d of defects) {
    const error = d.severity === 2;
    if (error) errors += 1; else others += 1;
    console.log(`${error ? 'error' : 'warning'}: ${path.slice(work.length + 1)}:${d.reportLine ?? 1}: ${String(d.description).replaceAll('\n', ' ')} (${d.ruleId})`);
  }
}
console.log(`arkui: ${sources.length} files, ${errors} errors, ${others} warnings`);
if (others > maxWarnings) console.error(`FAIL ${others} warnings, the limit is ${maxWarnings}: fix the new one`);
process.exitCode = failed || errors > 0 || others > maxWarnings ? 1 : 0;
