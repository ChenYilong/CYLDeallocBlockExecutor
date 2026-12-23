import assert from 'node:assert/strict';
import { afterEach, beforeEach, test } from 'node:test';
import v8 from 'node:v8';
import vm from 'node:vm';
import {
  LifecycleCenter, LifecycleRegistry, WeakObjectContainer, WebPageController, mountLifecycle,
} from '../src/index.ts';

// A collection on demand, without a command line flag: these tests ask whether something still holds an object.
v8.setFlagsFromString('--expose-gc');
const gc = vm.runInNewContext('gc') as () => void;
async function collect(): Promise<void> {
  // A WeakRef keeps its object until the current job ends, so the collection runs in later ones.
  for (let i = 0; i < 3; i++) {
    await new Promise((resolve) => setImmediate(resolve));
    gc();
  }
}

const RealWeakRef = globalThis.WeakRef;
const hideWeakRef = () => { (globalThis as { WeakRef?: unknown }).WeakRef = undefined; };
beforeEach(() => LifecycleCenter.reset());
afterEach(() => { globalThis.WeakRef = RealWeakRef; LifecycleCenter.reset(); });

const engines: [string, () => void][] = [['with WeakRef', () => {}], ['without WeakRef', hideWeakRef]];

for (const [engine, set] of engines) {
  test(`${engine}: a torn-down forward target hears nothing, and hears again after a remount`, () => {
    set();
    const source = LifecycleRegistry.of({});
    const target = LifecycleRegistry.of({});
    const log: string[] = [];
    target.addLifecycleCallback('didEnterScreen', () => log.push('event'));
    target.addCustomCallback('test.moment', () => log.push('custom'));
    source.forwardLifecycleEvents(target);
    target.runDealloc();
    source.fireAutomatic('didEnterScreen', 'afterSuper');
    source.postLifecycleEvent('test.moment');
    assert.deepEqual(log, []);
    target.markMounted();
    source.fireAutomatic('didEnterScreen', 'afterSuper');
    source.postLifecycleEvent('test.moment');
    assert.deepEqual(log, ['event', 'custom']);
  });

  test(`${engine}: forwarding again to a torn-down target keeps one forward`, () => {
    set();
    const source = LifecycleRegistry.of({});
    const first = LifecycleRegistry.of({});
    const second = LifecycleRegistry.of({});
    const log: string[] = [];
    first.addCustomCallback('test.moment', () => log.push('first'));
    second.addCustomCallback('test.moment', () => log.push('second'));
    source.forwardLifecycleEvents(first);
    first.runDealloc();
    source.forwardLifecycleEvents(second);
    source.forwardLifecycleEvents(first);
    first.markMounted();
    source.postLifecycleEvent('test.moment');
    assert.deepEqual(log, ['second', 'first']);
  });

  test(`${engine}: a host torn down before destroy() still hears the last webPageDidLeave`, () => {
    set();
    const host = {};
    const pages = new WebPageController(host);
    const log: string[] = [];
    pages.registry.addLifecycleCallback('webPageDidLeave', () => log.push('leave'));
    pages.pageStarted('https://a.example/');
    pages.registry.runDealloc();
    pages.destroy();
    assert.deepEqual(log, ['leave']);
  });
}

test('without WeakRef, an unmounted forward target is released at its teardown', async () => {
  hideWeakRef();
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

test('without WeakRef, containers nobody reads let go at the teardown', async () => {
  hideWeakRef();
  const boxes = new Set<WeakObjectContainer>();
  const holder = LifecycleRegistry.of({});
  const probes = (() => {
    const inSet = {};
    const byKey = {};
    boxes.add(new WeakObjectContainer(inSet));
    holder.setWeakObject('delegate', byKey);
    LifecycleRegistry.of(inSet).runDealloc();
    LifecycleRegistry.of(byKey).runDealloc();
    return [new RealWeakRef(inSet), new RealWeakRef(byKey)];
  })();
  await collect();
  assert.deepEqual(probes.map((p) => p.deref()), [undefined, undefined]);
  assert.equal(boxes.size, 1);
});

test('without WeakRef, every container of an owner has it again after a remount', () => {
  hideWeakRef();
  const owner = {};
  const boxes = [new WeakObjectContainer(owner), new WeakObjectContainer(owner)];
  const r = LifecycleRegistry.of(owner);
  r.runDealloc();
  const late = new WeakObjectContainer(owner);
  assert.deepEqual([...boxes, late].map((b) => b.target), [undefined, undefined, undefined]);
  r.markMounted();
  assert.deepEqual([...boxes, late].map((b) => b.target === owner), [true, true, true]);
});

test('a registry does not keep its owner', async () => {
  // The registry is held here: otherwise the registry map alone would hold it, and the owner would be collected anyway.
  const kept = (() => {
    const owner = {};
    return { registry: LifecycleRegistry.of(owner), probe: new RealWeakRef(owner) };
  })();
  await collect();
  assert.equal(kept.probe.deref(), undefined);
  assert.equal(kept.registry.blockCount, 0);
});

test('a container is alive again after mount, unmount, mount of the controller', () => {
  const owner = {};
  const box = new WeakObjectContainer(owner);
  mountLifecycle(owner).unmount();
  assert.equal(box.target, undefined);
  mountLifecycle(owner);
  assert.equal(box.target, owner);
});
