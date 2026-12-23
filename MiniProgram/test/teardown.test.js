const assert = require('node:assert/strict');
const { afterEach, beforeEach, test } = require('node:test');
const v8 = require('node:v8');
const vm = require('node:vm');
const { LifecycleCenter } = require('../center');
const { LifecycleRegistry } = require('../registry');
const { WebPageController } = require('../webpage');

v8.setFlagsFromString('--expose-gc');
const gc = vm.runInNewContext('gc');
async function collect() {
  for (let i = 0; i < 3; i++) {
    await new Promise((resolve) => setImmediate(resolve));
    gc();
  }
}

const RealWeakRef = globalThis.WeakRef;
beforeEach(() => LifecycleCenter.reset());
afterEach(() => { globalThis.WeakRef = RealWeakRef; LifecycleCenter.reset(); });

for (const [engine, ref] of [['with WeakRef', RealWeakRef], ['without WeakRef', undefined]]) {
  test(`${engine}: a torn-down forward target hears nothing`, () => {
    globalThis.WeakRef = ref;
    const source = LifecycleRegistry.of({});
    const target = LifecycleRegistry.of({});
    const log = [];
    target.addLifecycleCallback('didEnterScreen', () => log.push('event'));
    target.addCustomCallback('test.moment', () => log.push('custom'));
    source.forwardLifecycleEvents(target);
    target.runDealloc();
    source.fireAutomatic('didEnterScreen', 'afterSuper');
    source.postLifecycleEvent('test.moment');
    assert.deepEqual(log, []);
  });

  test(`${engine}: a host torn down before destroy() still hears the last webPageDidLeave`, () => {
    globalThis.WeakRef = ref;
    const host = {};
    const pages = new WebPageController(host);
    const log = [];
    pages.registry.addLifecycleCallback('webPageDidLeave', () => log.push('leave'));
    pages.pageStarted('https://a.example/');
    pages.registry.runDealloc();
    pages.destroy();
    assert.deepEqual(log, ['leave']);
  });
}

test('without WeakRef, an unloaded forward target is released at its teardown', async () => {
  globalThis.WeakRef = undefined;
  const source = LifecycleRegistry.of({});
  const probe = (() => {
    const screen = {};
    const target = LifecycleRegistry.of(screen);
    source.forwardLifecycleEvents(target);
    target.runDealloc();
    return new RealWeakRef(screen);
  })();
  await collect();
  assert.equal(probe.deref(), undefined);
});
