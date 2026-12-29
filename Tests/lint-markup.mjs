// Structure checks for the Mini Program markup files, which no linter of lint/profile.json reads: WXML tags and quotes,
// WXSS braces and declarations. Nothing else is checked (no element names, attributes or property values).
// Each function gives [{ line, message }].

const lineAt = (text, index) => text.slice(0, index).split('\n').length;

// The end of the text that starts at `from` and closes with `end`, or -1.
const past = (text, end, from) => {
  const at = text.indexOf(end, from);
  return at < 0 ? -1 : at + end.length;
};

export function wxmlProblems(text) {
  const problems = [];
  const open = [];
  const fail = (index, message) => problems.push({ line: lineAt(text, index), message });
  const tag = /<([A-Za-z][\w:.-]*)/y;
  const attribute = /\s*([^\s"'<>\/=]+)(\s*=\s*("[^"]*"|'[^']*'))?/y;
  const end = /\s*(\/?)>/y;
  const closing = /<\/([A-Za-z][\w:.-]*)\s*>/y;
  let i = 0;
  const match = (pattern) => {
    pattern.lastIndex = i;
    const m = pattern.exec(text);
    if (m) i = pattern.lastIndex;
    return m;
  };
  const skip = (start, stop) => {
    if (!text.startsWith(start, i)) return false;
    const next = past(text, stop, i + start.length);
    if (next < 0) fail(i, `${start} has no ${stop}`);
    i = next < 0 ? text.length : next;
    return true;
  };
  while (i < text.length) {
    const at = i;
    if (skip('<!--', '-->') || skip('{{', '}}')) continue;
    if (text.startsWith('</', i)) {
      const m = match(closing);
      if (!m) { fail(at, 'broken closing tag'); i += 2; continue; }
      const last = open.pop();
      if (!last) fail(at, `</${m[1]}> closes no tag`);
      else if (last.name !== m[1]) fail(at, `</${m[1]}> closes <${last.name}> of line ${lineAt(text, last.at)}`);
      continue;
    }
    const m = match(tag);
    if (!m) { i += 1; continue; }
    while (match(attribute));
    const close = match(end);
    if (!close) { fail(at, `<${m[1]}> is not closed by > (an unfinished attribute?)`); continue; }
    if (close[1]) continue;
    // The content of <wxs> is JavaScript.
    if (m[1] === 'wxs') {
      const next = past(text, '</wxs>', i);
      if (next < 0) fail(at, '<wxs> has no </wxs>');
      i = next < 0 ? text.length : next;
      continue;
    }
    open.push({ name: m[1], at });
  }
  for (const last of open) fail(last.at, `<${last.name}> has no </${last.name}>`);
  return problems;
}

export function wxssProblems(text) {
  const problems = [];
  const open = [];
  const fail = (index, message) => problems.push({ line: lineAt(text, index), message });
  let segment = '';
  let segmentAt = 0;
  const declaration = () => {
    const value = segment.trim();
    if (open.length && value && !value.includes(':')) fail(segmentAt, `declaration without ':': ${value}`);
    segment = '';
  };
  for (let i = 0; i < text.length; i += 1) {
    const c = text[i];
    if (text.startsWith('/*', i)) {
      const next = past(text, '*/', i + 2);
      if (next < 0) { fail(i, '/* has no */'); break; }
      i = next - 1;
    } else if (c === '"' || c === "'") {
      const next = past(text, c, i + 1);
      if (next < 0) { fail(i, `${c} has no closing quote`); break; }
      segment += text.slice(i, next);
      i = next - 1;
    } else if (c === '{') {
      open.push(i);
      segment = '';
    } else if (c === '}') {
      declaration();
      if (open.pop() === undefined) fail(i, '} closes no {');
    } else if (c === ';') {
      declaration();
    } else {
      if (!segment.trim()) segmentAt = i;
      segment += c;
    }
  }
  for (const at of open) fail(at, '{ has no }');
  return problems;
}
