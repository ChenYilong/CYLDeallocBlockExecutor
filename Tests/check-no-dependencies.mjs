// The library depends on no other library, on every port (L5). Run from anywhere: node Tests/check-no-dependencies.mjs
// Development and peer dependencies are allowed. Android `:binding` is not the core and is not checked.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = new URL('../', import.meta.url);
const read = (path) => readFileSync(fileURLToPath(new URL(path, root)), 'utf8').replaceAll('\r', '');
const problems = [];
const forbid = (path, text, pattern) => {
  for (const line of text.split('\n')) if (pattern.test(line)) problems.push(`${path}: ${line.trim()}`);
};
const withoutLineComments = (text, mark) => text.split('\n').filter((l) => !l.trim().startsWith(mark)).join('\n');

const podspec = 'CYLDeallocBlockExecutor.podspec';
forbid(podspec, withoutLineComments(read(podspec), '#'), /\.dependency\b/);

forbid('Package.swift', withoutLineComments(read('Package.swift'), '//'), /\bdependencies\s*:|\.package\s*\(/);

// The Kotlin standard library comes from the Kotlin plugin; only test dependencies may be declared.
const core = 'Android/core/build.gradle.kts';
forbid(core, withoutLineComments(read(core), '//'), /^\s*(implementation|api|compileOnly|runtimeOnly)\s*[("]/);

// pubspec: the only entry under `dependencies:` is the Flutter SDK.
const pubspec = 'Flutter/pubspec.yaml';
// Line by line, not one regular expression: the section is every indented or blank line after `dependencies:`
// (a nested optional group inside `*` backtracks exponentially, SonarCloud javascript:S5852).
const pubspecLines = read(pubspec).split('\n');
const start = pubspecLines.findIndex((l) => l.startsWith('dependencies:'));
if (start < 0) problems.push(`${pubspec}: no dependencies section found`);
else {
  const entries = [];
  for (const l of pubspecLines.slice(start + 1)) {
    if (!l.trim()) continue;
    if (!/^[ \t]/.test(l)) break;
    if (!l.trim().startsWith('#')) entries.push(l.trimEnd());
  }
  if (entries.join('|') !== '  flutter:|    sdk: flutter') problems.push(`${pubspec}: dependencies are not only the Flutter SDK: ${entries.join(' ')}`);
}

// The HarmonyOS module manifest is JSON5; this one is plain JSON.
for (const path of ['ReactNative/package.json', 'MiniProgram/package.json', 'HarmonyOS/package.json',
  'HarmonyOS/oh-package.json5', 'HarmonyOS/cyldeallocblockexecutor/oh-package.json5']) {
  const manifest = JSON.parse(read(path));
  const names = Object.keys({ ...manifest.dependencies, ...manifest.optionalDependencies });
  if (names.length) problems.push(`${path}: dependencies: ${names.join(', ')}`);
}

if (problems.length) {
  console.error('The library must not depend on another library:\n' + problems.join('\n'));
  process.exit(1);
}
console.log('No dependencies: podspec, Swift package, Android core, Flutter, React Native, HarmonyOS, Mini Program.');
