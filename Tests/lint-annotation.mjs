// How Tests/lint.mjs writes what it found. File names, messages and rule names come from the linted tree, and
// the GitHub runner reads a line as a workflow command when it starts with `::` or holds `##[`.

// The runner decodes these in an annotation: `%` CR LF in the message, and also `:` and `,` in a property.
const escapeData = (text) => String(text).replaceAll('%', '%25').replaceAll('\r', '%0D').replaceAll('\n', '%0A');
const escapeProperty = (text) => escapeData(text).replaceAll(':', '%3A').replaceAll(',', '%2C');

// One line of a log that is not a command.
function neutral(line) {
  const text = line.replaceAll('##[', '## [');
  return /^[\s\u0085]*::/.test(text) ? `> ${text}` : text;
}

export function findingLines(f, severity, github) {
  const text = `${f.file}:${f.line}: ${severity}: ${f.message} [${f.rule}]`;
  const lines = [neutral(text.replaceAll('\r', '%0D').replaceAll('\n', '%0A'))];
  const data = escapeData(`${f.message} [${f.rule}]`);
  if (github) lines.push(`::${severity} file=${escapeProperty(f.file)},line=${escapeProperty(f.line)}::${data}`);
  return lines;
}

// Text of several lines, an error of a linter for example.
export function printable(text) {
  return String(text).split(/\r\n|\r|\n/).map(neutral).join('\n');
}
