const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');

// The example requires a copy of the library that `example/sync.sh` makes; a file missing from it fails only in DevTools.
test('the synced example has every module that index.js needs', () => {
  const root = path.join(__dirname, '..');
  const work = fs.mkdtempSync(path.join(os.tmpdir(), 'cyl-sync-'));
  try {
    for (const name of fs.readdirSync(root)) {
      if (name.endsWith('.js') && !name.startsWith('._')) fs.copyFileSync(path.join(root, name), path.join(work, name));
    }
    fs.mkdirSync(path.join(work, 'example'));
    fs.copyFileSync(path.join(root, 'example', 'sync.sh'), path.join(work, 'example', 'sync.sh'));
    execFileSync('bash', [path.join(work, 'example', 'sync.sh')], { stdio: 'pipe' });
    const synced = require(path.join(work, 'example', 'miniprogram', 'cyl', 'index.js'));
    assert.deepEqual(Object.keys(synced).sort(), Object.keys(require('../index')).sort());
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
});
