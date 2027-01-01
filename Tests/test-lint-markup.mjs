// The WXML and WXSS structure checks of lint-markup.mjs: what is reported, and on which line.
import assert from 'node:assert/strict';
import test from 'node:test';
import { wxmlProblems, wxssProblems } from './lint-markup.mjs';

const at = (line, message) => ({ line, message });
const cases = (check, table) => {
  for (const [name, text, expected] of table) test(name, () => assert.deepEqual(check(text), expected));
};

cases(wxmlProblems, [
  ['wxml: nested, self-closing and comment', '<!-- <a> -->\n<view>\n  <image src="/a.png" />\n  <text>a < b</text>\n</view>\n', []],
  ['wxml: ">" in a quoted attribute and in braces', '<view wx:if="{{a > 1}}" hidden>{{b < c}}</view>\n', []],
  ['wxml: content of wxs is not read', '<wxs module="m">var a = "<b>";</wxs>\n', []],
  ['wxml: unclosed tag', '<view>\n  <text>a</text>\n', [at(1, '<view> has no </view>')]],
  ['wxml: unclosed tags, outer first', '<view>\n<text>\n', [at(1, '<view> has no </view>'), at(2, '<text> has no </text>')]],
  ['wxml: wrong closing tag', '<view>\n</text>\n', [at(2, '</text> closes <view> of line 1')]],
  ['wxml: stray closing tag', '\n</view>\n', [at(2, '</view> closes no tag')]],
  ['wxml: broken closing tag', '</ view>\n', [at(1, 'broken closing tag')]],
  ['wxml: unfinished quote', '<view a="1></view>\n', [at(1, '<view> is not closed by > (an unfinished attribute?)'), at(1, '</view> closes no tag')]],
  ['wxml: unclosed comment', '\n<!-- a\n', [at(2, '<!-- has no -->')]],
  ['wxml: unclosed braces', '<text>{{a</text>\n', [at(1, '{{ has no }}'), at(1, '<text> has no </text>')]],
  ['wxml: unclosed wxs', '<wxs module="m">\n', [at(1, '<wxs> has no </wxs>')]],
]);

cases(wxssProblems, [
  ['wxss: rules, at-rules, comments and strings', '/* } */\n@import "a.wxss";\n@media (a) { .b::after { content: "}"; color: @c } }\n', []],
  ['wxss: missing }', '.a {\n  color: red;\n', [at(1, '{ has no }')]],
  ['wxss: extra }', '.a { color: red; }\n}\n', [at(2, '} closes no {')]],
  ['wxss: declaration without ":"', '.a {\n  padding 1rpx;\n}\n', [at(2, "declaration without ':': padding 1rpx")]],
  ['wxss: last declaration without ":"', '.a { padding }', [at(1, "declaration without ':': padding")]],
  ['wxss: unclosed comment', '.a {}\n/* b\n', [at(2, '/* has no */')]],
  ['wxss: unclosed string', '.a { content: "b; }\n', [at(1, '" has no closing quote'), at(1, '{ has no }')]],
]);
