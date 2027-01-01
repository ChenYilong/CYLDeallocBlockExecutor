// The linters of lint/profile.json: samples first, then the sources, then the gate. Run through Tests/check-lint.sh, which
// gives it a clean copy of the files git knows. Usage: node Tests/lint.mjs <clean copy> <group>...
// Groups: core (every linter that runs on Linux), dart, apple (Swift and Objective-C, macOS), all.
// Exit 0: clean; 1: a finding the gate fails on, or a failed sample; 2: a tool could not run.
import { spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, join, relative, resolve } from 'node:path';
import { findingLines, printable } from './lint-annotation.mjs';
import { wxmlProblems, wxssProblems } from './lint-markup.mjs';

const [rootArg, ...groupArgs] = process.argv.slice(2);
// Real paths: the linters report them, and macOS keeps TMPDIR behind a symbolic link.
const root = realpathSync(resolve(rootArg));
const work = realpathSync(mkdtempSync(join(tmpdir(), 'cyl-lint-run.')));
process.on('exit', () => rmSync(work, { recursive: true, force: true }));
class ToolError extends Error {}
const die = (message) => { throw new ToolError(message); };

const profile = JSON.parse(readFileSync(join(root, 'lint/profile.json'), 'utf8'));
const groups = { core: ['kotlin', 'typescript', 'javascript', 'arkts', 'powershell', 'yaml', 'github-actions', 'shell', 'python', 'wxml', 'wxss'], dart: ['dart'], apple: ['swift', 'objective-c'] };
groups.all = [...groups.core, ...groups.dart, ...groups.apple];
const severities = ['error', 'warning', 'off'];

function run(command, args, { ok = [0], ...options } = {}) {
  const result = spawnSync(command, args, { encoding: 'utf8', maxBuffer: 1 << 28, ...options });
  if (result.error) die(`${command}: ${result.error.message}`);
  if (!ok.includes(result.status)) die(`${basename(command)} exit ${result.status}\n${result.stdout}${result.stderr}`);
  return result;
}
const tools = new Map();
function tool(name) {
  if (!tools.has(name)) tools.set(name, run('bash', [join(root, 'Tests/lint-tool.sh'), name], { stdio: ['ignore', 'pipe', 'inherit'] }).stdout.trim());
  return tools.get(name);
}
const parse = (text, what) => { try { return JSON.parse(text); } catch { return die(`${what}: not JSON\n${text.slice(0, 2000)}`); } };

// Every file of the copy, without documents and samples.
function walk(directory, found = []) {
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const path = join(directory, entry.name);
    if (entry.isDirectory()) walk(path, found);
    else if (entry.isFile()) found.push(path);
  }
  return found;
}
const sources = walk(root).map((p) => relative(root, p)).filter((p) => !p.startsWith('docs/') && !p.startsWith('lint/tests/')).sort((a, b) => a.localeCompare(b, 'en'));
const having = (...endings) => sources.filter((p) => endings.some((e) => p.endsWith(e)));
// git's copy of a symbolic link to the root is not followed, so no file is read twice.
// A rule is `severity` or [severity, options...]; enabled() gives [id, severity, options].
const enabled = (rules) => Object.entries(rules).map(([id, value]) => [id, ...(Array.isArray(value) ? [value[0], value.slice(1)] : [value, []])])
  .filter(([, severity]) => severity !== 'off');

// Each linter: lint(rules, directory, files) -> [{ file (relative to directory), line, rule, message }]
const linters = {
  swiftlint(section, rules, directory, files) {
    const config = join(work, 'swiftlint.yml');
    writeFileSync(config, JSON.stringify({ only_rules: rules.map(([id]) => id), ...Object.fromEntries(rules.map(([id, severity]) => [id, { severity }])) }));
    const result = run(tool('swiftlint'), ['lint', '--config', config, '--no-cache', '--quiet', '--reporter', 'json', ...files], { cwd: directory, ok: [0, 2] });
    return parse(result.stdout, 'swiftlint').map((f) => ({ file: relative(directory, resolve(directory, f.file)), line: f.line, rule: f.rule_id, message: f.reason }));
  },
  detekt(section, rules, directory, files) {
    const config = {};
    for (const [id] of rules) {
      const [set, rule] = id.split('/');
      config[set] ??= { active: true };
      config[set][rule] = { active: true };
    }
    const configFile = join(work, 'detekt.yml');
    const report = join(work, 'detekt.sarif');
    writeFileSync(configFile, JSON.stringify({ build: { maxIssues: -1 }, ...config }));
    rmSync(report, { force: true });
    run('java', ['-jar', tool('detekt'), '--config', configFile, '--input', files.join(','), '--base-path', directory, '--report', `sarif:${report}`], { cwd: directory });
    return parse(readFileSync(report, 'utf8'), 'detekt').runs.flatMap((r) => r.results).map((f) => {
      const [set, rule] = f.ruleId.split('.').slice(-2);
      const at = f.locations[0].physicalLocation;
      const file = decodeURIComponent(at.artifactLocation.uri.replace(/^file:\/\//, ''));
      return { file: relative(directory, resolve(directory, file)), line: at.region.startLine, rule: `${set}/${rule}`, message: f.message.text };
    });
  },
  eslint(section, rules, directory, files) {
    const modules = tool('eslint');
    // The configuration lives beside node_modules, so that its import resolves.
    const config = join(dirname(modules), `cyl-${process.pid}.config.mjs`);
    const object = {
      files: section.files,
      languageOptions: { ecmaVersion: 'latest', sourceType: 'module' },
      linterOptions: { reportUnusedDisableDirectives: 'off' },
      rules: Object.fromEntries(rules.map(([id, severity, options]) => [id, [severity === 'warning' ? 'warn' : severity, ...options]])),
    };
    writeFileSync(config, `import tseslint from 'typescript-eslint';
const config = ${JSON.stringify(object)};
if (${JSON.stringify(section.extension !== 'js')}) config.languageOptions.parser = tseslint.parser;
// react-hooks is not installed; the stub lets the disable comment for its rule in ReactNative/src stand.
config.plugins = { '@typescript-eslint': tseslint.plugin, 'react-hooks': { rules: { 'exhaustive-deps': { create: () => ({}) } } } };
export default [config];
`);
    try {
      const result = run(process.execPath, [join(modules, 'eslint/bin/eslint.js'), '--no-config-lookup', '--config', config, '--no-warn-ignored', '--format', 'json', ...files], { cwd: directory, ok: [0, 1] });
      return parse(result.stdout, 'eslint').flatMap((f) => f.messages.map((m) => ({
        file: relative(directory, f.filePath), line: m.line ?? 1, rule: m.ruleId ?? 'parse-error', message: m.message,
      })));
    } finally {
      rmSync(config, { force: true });
    }
  },
  shellcheck(section, rules, directory, files) {
    const result = run(tool('shellcheck'), ['--norc', `--severity=${section.settings.severity}`, '-f', 'json', ...files], { cwd: directory, ok: [0, 1] });
    return parse(result.stdout, 'shellcheck').map((f) => ({ file: f.file, line: f.line, rule: 'shellcheck', message: `SC${f.code}: ${f.message}` }));
  },
  psscriptanalyzer(section, rules, directory, files) {
    const list = join(work, 'pssa.json');
    writeFileSync(list, JSON.stringify({ module: tool('psscriptanalyzer'), rules: rules.map(([id]) => id), files: files.map((f) => join(directory, f)) }));
    const script = `$ErrorActionPreference = 'Stop'
$in = Get-Content -Raw -LiteralPath $env:CYL_PSSA | ConvertFrom-Json
Import-Module $in.module
$found = @(foreach ($file in $in.files) { Invoke-ScriptAnalyzer -Path $file -IncludeRule $in.rules })
ConvertTo-Json -InputObject @($found | ForEach-Object { @{ file = $_.ScriptPath; line = $_.Line; rule = $_.RuleName; message = $_.Message; severity = "$($_.Severity)" } })`;
    const result = run(tool('pwsh'), ['-NoProfile', '-NonInteractive', '-Command', script], { env: { ...process.env, CYL_PSSA: list, POWERSHELL_TELEMETRY_OPTOUT: '1' } });
    return parse(result.stdout, 'PSScriptAnalyzer').map((f) => ({ file: relative(directory, f.file), line: f.line, rule: f.severity === 'ParseError' ? 'parse-error' : f.rule, message: f.message }));
  },
  yamllint(section, rules, directory, files) {
    const config = join(work, 'yamllint.json');
    writeFileSync(config, JSON.stringify({ rules: Object.fromEntries(rules.map(([id, severity]) => [id, { level: severity }])) }));
    const result = run(tool('yamllint'), ['-c', config, '-f', 'parsable', ...files], { cwd: directory, ok: [0, 1] });
    return result.stdout.split('\n').filter(Boolean).map((line) => {
      const m = /^(.+?):(\d+):\d+: \[\w+\] (.*?)(?: \(([\w-]+)\))?$/.exec(line) ?? die(`yamllint: ${line}`);
      return { file: m[1], line: Number(m[2]), rule: m[4] ?? 'syntax', message: m[3] };
    });
  },
  actionlint(section, rules, directory, files) {
    const result = run(tool('actionlint'), ['-shellcheck', tool('shellcheck'), '-pyflakes=', '-format', '{{json .}}', ...files], { cwd: directory, ok: [0, 1] });
    return parse(result.stdout, 'actionlint').map((f) => ({ file: f.filepath, line: f.line, rule: f.kind, message: f.message }));
  },
  'clang-tidy'(section, rules, directory, files) {
    const binary = tool('clang-tidy');
    const sdk = run('xcrun', ['--sdk', 'iphonesimulator', '--show-sdk-path']).stdout.trim();
    const resources = run('xcrun', ['clang', '-print-resource-dir']).stdout.trim();
    const module = join(work, 'module');
    // The Objective-C files import this Swift library: generate its header and module map.
    if (!existsSync(module)) {
      mkdirSync(module);
      run('xcrun', ['--sdk', 'iphonesimulator', 'swiftc', '-emit-module', '-parse-as-library', '-target', 'arm64-apple-ios15.0-simulator', '-sdk', sdk,
        '-module-name', 'CYLDeallocBlockExecutor', '-emit-module-path', join(module, 'CYLDeallocBlockExecutor.swiftmodule'),
        '-emit-objc-header-path', join(module, 'CYLDeallocBlockExecutor-Swift.h'), ...having('.swift').filter((p) => p.startsWith('CYLDeallocBlockExecutor/')).map((p) => join(root, p))]);
      writeFileSync(join(module, 'module.modulemap'), 'module CYLDeallocBlockExecutor { header "CYLDeallocBlockExecutor-Swift.h" export * }\n');
    }
    const includes = [...new Set(having('.h').map((p) => join(root, dirname(p))))].map((p) => `-I${p}`);
    const found = [];
    for (const file of files) {
      const result = run(binary, [`--checks=-*,${rules.map(([id]) => id).join(',')}`, join(directory, file), '--', '-x', 'objective-c', '-fobjc-arc', '-fmodules',
        `-fmodules-cache-path=${join(work, 'clang-modules')}`, '-isysroot', sdk, '-resource-dir', resources, '-target', 'arm64-apple-ios15.0-simulator',
        `-I${module}`, `-I${join(directory, dirname(file))}`, ...includes], { ok: [0, 1] });
      const lines = [...result.stdout.matchAll(/^(.+?):(\d+):\d+: (?:warning|error): (.*) \[([^\]]+)\]$/gm)];
      if (result.status !== 0 && lines.length === 0) die(`clang-tidy ${file}\n${result.stdout}${result.stderr}`);
      for (const m of lines) {
        const rule = m[4].split(',')[0];
        found.push({ file: relative(directory, m[1]), line: Number(m[2]), rule: rule === 'clang-diagnostic-error' ? 'parse-error' : rule, message: m[3] });
      }
    }
    return found;
  },
  ruff(section, rules, directory, files) {
    const result = run(tool('ruff'), ['check', '--isolated', '--no-cache', `--select=${rules.map(([id]) => id).join(',')}`, '--output-format=json', ...files], { cwd: directory, ok: [0, 1] });
    // A file that cannot be parsed has no rule code of its own.
    return parse(result.stdout, 'ruff').map((f) => ({ file: relative(directory, f.filename), line: f.location.row, rule: !f.code || f.code === 'invalid-syntax' ? 'parse-error' : f.code, message: f.message }));
  },
  markup(section, rules, directory, files) {
    const [[rule]] = rules;
    const check = section.settings.language === 'wxml' ? wxmlProblems : wxssProblems;
    return files.flatMap((file) => check(readFileSync(join(directory, file), 'utf8')).map((p) => ({ file, rule, ...p })));
  },
  'dart analyze'(section, rules, directory) {
    const flutter = process.env.FLUTTER || (existsSync(join(process.env.HOME, 'develop/flutter/bin/flutter')) ? join(process.env.HOME, 'develop/flutter/bin/flutter') : 'flutter');
    const version = parse(run(flutter, ['--version', '--machine']).stdout.replace(/^[^{]*/, ''), 'flutter --version');
    if (version.frameworkRevision !== section.settings.flutterRevision) die(`Flutter ${section.settings.flutterVersion} (${section.settings.flutterRevision}) is pinned, found ${version.flutterVersion} (${version.frameworkRevision})`);
    // Only the rules of the profile: the copies of analysis_options.yaml are replaced.
    const options = JSON.stringify({
      analyzer: { exclude: ['build/**', 'android/**', 'ios/**', 'example/android/**', 'example/ios/**'], errors: Object.fromEntries(rules.map(([id, severity]) => [id, severity])) },
      linter: { rules: rules.map(([id]) => id) },
    });
    const found = [];
    for (const name of ['', 'example']) {
      const project = join(directory, 'Flutter', name);
      if (!existsSync(join(project, 'pubspec.yaml'))) continue;
      writeFileSync(join(project, 'analysis_options.yaml'), options);
      run(flutter, ['pub', 'get'], { cwd: project });
    }
    const result = run(join(dirname(flutter === 'flutter' ? run('which', ['flutter']).stdout.trim() : flutter), 'dart'), ['analyze', '--format=json'], { cwd: join(directory, 'Flutter'), ok: [0, 1, 2, 3] });
    for (const d of parse(result.stdout.slice(result.stdout.indexOf('{')), 'dart analyze').diagnostics) {
      found.push({ file: relative(directory, d.location.file), line: d.location.range.start.line, rule: d.code, message: d.problemMessage });
    }
    return found;
  },
};

// What each linter reads.
const inputs = {
  swift: () => having('.swift'),
  'objective-c': () => having('.m'),
  kotlin: () => having('.kt', '.kts'),
  dart: () => having('.dart').filter((p) => p.startsWith('Flutter/')),
  typescript: () => having('.ts', '.tsx'),
  javascript: () => having('.js', '.mjs', '.cjs', '.jsx'),
  arkts: () => having('.ets'),
  shell: () => having('.sh'),
  powershell: () => having('.ps1', '.psm1', '.psd1'),
  python: () => having('.py'),
  wxml: () => having('.wxml'),
  wxss: () => having('.wxss'),
  yaml: () => having('.yml', '.yaml'),
  'github-actions': () => sources.filter((p) => /^\.github\/workflows\/[^/]+\.ya?ml$/.test(p)),
};
const extensions = { swift: 'swift', 'objective-c': 'm', kotlin: 'kt', dart: 'dart', typescript: 'ts', javascript: 'js', arkts: 'ets', shell: 'sh', powershell: 'ps1', python: 'py', wxml: 'wxml', wxss: 'wxss', yaml: 'yml', 'github-actions': 'yml' };
const sampleName = (rule) => rule.replaceAll('/', '.').replaceAll('@', '');

// Where the samples of a language go: dart analyzes its package, actionlint its workflow folder, the others any folder.
const sampleFolders = { dart: 'Flutter/lib/cyl_samples', 'github-actions': '.github/workflows' };

// Copies the two samples of every rule into the folder; a missing one is a problem.
function copySamples(name, rules, directory, folder, problems) {
  const expected = [];
  for (const [rule] of rules) {
    for (const kind of ['bad', 'good']) {
      const source = `lint/tests/${name}/${sampleName(rule)}.${kind}.sample`;
      if (!existsSync(join(root, source))) { problems.push(`${name}: ${rule} has no ${source}`); continue; }
      const file = `${folder}/${sampleName(rule).replaceAll('.', '_').replaceAll('-', '_')}_${kind}.${extensions[name]}`;
      cpSync(join(root, source), join(directory, file));
      expected.push({ rule, kind, file });
    }
  }
  return expected;
}

// What is wrong with the findings of one sample, or nothing.
function sampleProblem(name, { rule, kind }, reported) {
  if (kind === 'bad') {
    if (reported.some((f) => f.rule === rule)) return undefined;
    const rulesReported = reported.map((f) => f.rule).join(', ') || 'nothing';
    return `${name}: ${rule} does not report its bad sample (reported: ${rulesReported})`;
  }
  if (!reported.some((f) => f.rule === rule || f.rule === 'parse-error')) return undefined;
  const messages = reported.map((f) => [f.rule, f.message].join(' ')).join('; ');
  return `${name}: the good sample of ${rule} is reported: ${messages}`;
}

// Every enabled rule reports its bad sample and stays silent on its good one.
function samples(name, section, rules) {
  const directory = mkdtempSync(join(work, `samples-${name}.`));
  if (name === 'dart') cpSync(join(root, 'Flutter'), join(directory, 'Flutter'), { recursive: true });
  const folder = sampleFolders[name] ?? 'samples';
  mkdirSync(join(directory, folder), { recursive: true });
  const problems = [];
  const expected = copySamples(name, rules, directory, folder, problems);
  if (expected.length === 0) return problems;
  if (name === 'github-actions') run('git', ['init', '-q', directory]);
  const found = linters[section.tool](section, rules, directory, expected.map((e) => e.file));
  const wrong = expected.map((e) => sampleProblem(name, e, found.filter((f) => f.file === e.file)));
  return [...problems, ...wrong.filter(Boolean)];
}

// A limit for a rule that does not exist would never be checked.
function checkLimits() {
  for (const [name, limits] of Object.entries(profile.gate.max_warnings ?? {})) {
    for (const rule of Object.keys(limits)) if (!(rule in (profile.languages[name]?.rules ?? {}))) die(`lint/profile.json: max_warnings names ${name} ${rule}, which is no rule`);
  }
}

function checkProfile() {
  for (const [name, section] of Object.entries(profile.languages)) {
    for (const [rule, value] of Object.entries(section.rules)) if (!severities.includes([value].flat()[0])) die(`lint/profile.json: ${name} ${rule}: severity ${value}; use ${severities.join(', ')}`);
    if (name !== 'ast-grep' && !(name in inputs)) die(`lint/profile.json: unknown section ${name}`);
  }
  checkLimits();
  for (const [ending, language] of [['.java', 'Java'], ['.mm', 'Objective-C++']]) {
    if (having(ending).length) die(`no ${language} linter is set up, but the repository has ${language} files: ${having(ending).join(', ')}`);
  }
}

// The files of one language. A file that the linter cannot read is named in the profile with the reason, and must exist.
function filesOf(name, section) {
  const ignored = Object.keys(section.ignore ?? {});
  for (const file of ignored) if (!sources.includes(file)) die(`lint/profile.json: ${name} ignores ${file}, which does not exist`);
  for (const file of ignored) console.log(`not linted: ${file}: ${section.ignore[file]}`);
  const files = inputs[name]().filter((f) => !ignored.includes(f));
  if (files.length === 0) die(`${name}: no file to lint`);
  return files;
}

function print(f, severity) {
  for (const line of findingLines(f, severity, Boolean(process.env.GITHUB_ACTIONS))) console.log(line);
}

// The warnings of a rule may not grow past gate.max_warnings (0 where the profile gives no number).
function overLimit(name, warnings) {
  const limits = profile.gate.max_warnings?.[name] ?? {};
  let over = false;
  for (const rule of new Set([...Object.keys(limits), ...Object.keys(warnings)])) {
    const [count, limit] = [warnings[rule] ?? 0, limits[rule] ?? 0];
    if (count > limit) {
      console.error(printable(`FAIL ${name}: ${rule} has ${count} warnings, the limit is ${limit}: fix the new one`));
      over = true;
    } else if (count < limit) {
      console.log(`${name}: ${rule} has ${count} warnings, lower its limit of ${limit} in lint/profile.json`);
    }
  }
  return over;
}

// Runs the samples and the sources of one language; true in `failed` when the gate fails.
function lintLanguage(name, failOn) {
  const section = profile.languages[name] ?? die(`lint/profile.json has no section ${name}`);
  const rules = enabled(section.rules);
  console.log(`== ${name} (${section.tool}, ${rules.length} rules)`);
  const problems = samples(name, section, rules);
  for (const problem of problems) console.error(printable(`FAIL ${problem}`));
  const files = filesOf(name, section);
  // dart analyze rewrites analysis_options.yaml, so it gets its own copy.
  let directory = root;
  if (name === 'dart') {
    directory = join(work, 'dart-sources');
    cpSync(join(root, 'Flutter'), join(directory, 'Flutter'), { recursive: true });
  }
  const severityOf = Object.fromEntries(rules.map(([id, severity]) => [id, severity]));
  const found = linters[section.tool](section, rules, directory, files);
  let errors = 0;
  const warnings = {};
  for (const f of found) {
    // A rule that the profile does not list (a parse error, a compiler message) is an error.
    const severity = severityOf[f.rule] ?? 'error';
    if (failOn.has(severity)) errors += 1;
    else warnings[f.rule] = (warnings[f.rule] ?? 0) + 1;
    print(f, severity);
  }
  const over = overLimit(name, warnings);
  return { failed: problems.length > 0 || errors > 0 || over, line: `${name}: ${files.length} files, ${rules.length} rules, ${errors} errors, ${found.length - errors} warnings` };
}

function main() {
  const wanted = [...new Set(groupArgs.flatMap((g) => groups[g] ?? die(`no group ${g}; groups: ${Object.keys(groups).join(', ')}`)))];
  checkProfile();
  const failOn = new Set(profile.gate.fail_on);
  const results = wanted.map((name) => lintLanguage(name, failOn));
  const failed = results.some((r) => r.failed);
  console.log(`== gate (fails on: ${[...failOn].join(', ')})`);
  for (const result of results) console.log(result.line);
  console.log(failed ? 'gate: FAILED' : 'gate: passed');
  return failed ? 1 : 0;
}

try {
  process.exitCode = main();
} catch (error) {
  console.error(printable(`error: ${error instanceof ToolError ? error.message : error.stack}`));
  process.exitCode = 2;
}
