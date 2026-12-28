// File names, messages and rule names come from the linted tree: none of them may start a GitHub workflow command.
import assert from 'node:assert/strict';
import test from 'node:test';
import { findingLines, printable } from './lint-annotation.mjs';

// Only debug and notice commands, and no payload in a test name: the test output is in the log as well.
const values = {
  hostile: 'a%0A%,b\r::debug::y\n::notice ::z\r\n  ::debug::t ##[debug]w',
  leading: '::debug::y',
};

// The runner splits its input on CR and LF. A line is a command when it starts with `::`, or holds `##[`.
const runnerLines = (lines) => lines.join('\n').split(/\r\n|\r|\n/);
const commands = (lines) => runnerLines(lines).filter((l) => l.trimStart().startsWith('::') || l.includes('##['));
const decode = (text) => text.replace(/%(25|0D|0A|3A|2C)/g, (_, code) => String.fromCodePoint(Number.parseInt(code, 16)));

function parse(command) {
  const match = /^::(\w+) (.*)$/.exec(command);
  const end = match ? match[2].indexOf('::') : -1;
  assert.ok(end >= 0, `not an annotation: ${command}`);
  const properties = Object.fromEntries(match[2].slice(0, end).split(',').map((p) => [p.slice(0, p.indexOf('=')), decode(p.slice(p.indexOf('=') + 1))]));
  return { name: match[1], properties, data: decode(match[2].slice(end + 2)) };
}

for (const field of ['file', 'message', 'rule']) {
  for (const [kind, value] of Object.entries(values)) {
    const finding = { file: 'f.sh', line: 2, message: 'm', rule: 'r', [field]: value };
    test(`annotation: ${kind} ${field}`, () => {
      const found = commands(findingLines(finding, 'error', true));
      assert.equal(found.length, 1, `commands: ${JSON.stringify(found)}`);
      assert.deepEqual(parse(found[0]), { name: 'error', properties: { file: finding.file, line: '2' }, data: `${finding.message} [${finding.rule}]` });
    });
    test(`plain line: ${kind} ${field}`, () => {
      assert.deepEqual(commands(findingLines(finding, 'error', false)), []);
    });
  }
}

test('error text: no line is a command, and the lines stay', () => {
  const text = `FAIL ${values.hostile}\n${values.leading}`;
  assert.deepEqual(commands([printable(text)]), []);
  assert.equal(runnerLines([printable(text)]).length, runnerLines([text]).length);
});
