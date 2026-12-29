// Structure checks for the Mini Program markup files, which no linter of lint/profile.json reads: WXML tags and quotes,
// WXSS braces and declarations. Nothing else is checked (no element names, attributes or property values).
// Each function gives [{ line, message }].

const lineAt = (text, index) => text.slice(0, index).split('\n').length;

// The end of the text that starts at `from` and closes with `end`, or -1.
const past = (text, end, from) => {
  const at = text.indexOf(end, from);
  return at < 0 ? -1 : at + end.length;
};

// A scan of one file: the position `i`, what is still open, and what was found.
const scanOf = (text) => ({ text, i: 0, open: [], problems: [] });
const fail = (scan, index, message) => scan.problems.push({ line: lineAt(scan.text, index), message });

const tagStart = /<([A-Za-z][\w:.-]*)/y;
const attribute = /\s*([^\s"'<>/=]+)(\s*=\s*("[^"]*"|'[^']*'))?/y;
const tagEnd = /\s*(\/?)>/y;
const closingTag = /<\/([A-Za-z][\w:.-]*)\s*>/y;

// Matches a sticky pattern at the position and moves past it.
function match(scan, pattern) {
  pattern.lastIndex = scan.i;
  const m = pattern.exec(scan.text);
  if (m) scan.i = pattern.lastIndex;
  return m;
}

// Moves past `start ... stop` (a comment, braces); false when the position does not begin with `start`.
function skip(scan, start, stop) {
  if (!scan.text.startsWith(start, scan.i)) return false;
  const next = past(scan.text, stop, scan.i + start.length);
  if (next < 0) fail(scan, scan.i, `${start} has no ${stop}`);
  scan.i = next < 0 ? scan.text.length : next;
  return true;
}

function closeTag(scan) {
  const at = scan.i;
  const m = match(scan, closingTag);
  if (!m) {
    fail(scan, at, 'broken closing tag');
    scan.i += 2;
    return;
  }
  const last = scan.open.pop();
  if (!last) fail(scan, at, `</${m[1]}> closes no tag`);
  else if (last.name !== m[1]) fail(scan, at, `</${m[1]}> closes <${last.name}> of line ${lineAt(scan.text, last.at)}`);
}

// The content of <wxs> is JavaScript.
function skipScript(scan, at) {
  const next = past(scan.text, '</wxs>', scan.i);
  if (next < 0) fail(scan, at, '<wxs> has no </wxs>');
  scan.i = next < 0 ? scan.text.length : next;
}

function openTag(scan) {
  const at = scan.i;
  const m = match(scan, tagStart);
  if (!m) {
    scan.i += 1;
    return;
  }
  while (match(scan, attribute));
  const close = match(scan, tagEnd);
  if (!close) fail(scan, at, `<${m[1]}> is not closed by > (an unfinished attribute?)`);
  else if (close[1]) return;
  else if (m[1] === 'wxs') skipScript(scan, at);
  else scan.open.push({ name: m[1], at });
}

export function wxmlProblems(text) {
  const scan = scanOf(text);
  while (scan.i < text.length) {
    if (skip(scan, '<!--', '-->') || skip(scan, '{{', '}}')) continue;
    if (text.startsWith('</', scan.i)) closeTag(scan);
    else openTag(scan);
  }
  for (const last of scan.open) fail(scan, last.at, `<${last.name}> has no </${last.name}>`);
  return scan.problems;
}

// The text of a WXSS block since the last `{`, `}` or `;` is one declaration.
function endDeclaration(scan) {
  const value = scan.segment.trim();
  if (scan.open.length && value && !value.includes(':')) fail(scan, scan.segmentAt, `declaration without ':': ${value}`);
  scan.segment = '';
}

// A comment or a string from the position on; an unclosed one ends the scan. A string is part of the declaration.
function skipQuoted(scan, start, stop, message) {
  const next = past(scan.text, stop, scan.i + start.length);
  if (next < 0) fail(scan, scan.i, message);
  else if (start !== '/*') scan.segment += scan.text.slice(scan.i, next);
  scan.i = next < 0 ? scan.text.length : next;
}

function punctuation(scan, c) {
  if (c === '{') {
    scan.open.push(scan.i);
    scan.segment = '';
  } else if (c === '}') {
    endDeclaration(scan);
    if (scan.open.pop() === undefined) fail(scan, scan.i, '} closes no {');
  } else if (c === ';') {
    endDeclaration(scan);
  } else {
    if (!scan.segment.trim()) scan.segmentAt = scan.i;
    scan.segment += c;
  }
  scan.i += 1;
}

export function wxssProblems(text) {
  const scan = { ...scanOf(text), segment: '', segmentAt: 0 };
  while (scan.i < text.length) {
    const c = text[scan.i];
    if (text.startsWith('/*', scan.i)) skipQuoted(scan, '/*', '*/', '/* has no */');
    else if (c === '"' || c === "'") skipQuoted(scan, c, c, `${c} has no closing quote`);
    else punctuation(scan, c);
  }
  for (const at of scan.open) fail(scan, at, '{ has no }');
  return scan.problems;
}
