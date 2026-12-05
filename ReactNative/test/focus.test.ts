// Screen-focus events. Adapter tests with fake sources; no device run.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { LifecycleController, dispatchTouchStart } from '../src/index.ts';

test('appDidBecomeActiveOnScreen: once per activation, only while on screen', () => {
  let change: (s?: string) => void = () => {};
  const c = new LifecycleController({}, {
    appState: { currentState: 'active', addEventListener: (_t, l) => { change = l; return () => {}; } },
  });
  let n = 0;
  c.registry.addLifecycleCallback('appDidBecomeActiveOnScreen', () => n++);
  c.attach();
  change('background');
  change('active');
  assert.equal(n, 0);
  c.setScreenVisible(true);
  change('background');
  change('active');
  change('active');
  assert.equal(n, 1);
  c.detach();
});

test('appDidBecomeActiveOnScreen: not for the first active of a cold start', () => {
  let change: (s?: string) => void = () => {};
  const c = new LifecycleController({}, {
    appState: { currentState: 'unknown', addEventListener: (_t, l) => { change = l; return () => {}; } },
  });
  let n = 0;
  c.registry.addLifecycleCallback('appDidBecomeActiveOnScreen', () => n++);
  c.attach();
  c.setScreenVisible(true);
  change('active');
  assert.equal(n, 0);
  change('background');
  change('active');
  assert.equal(n, 1);
  c.detach();
});

test('didTouchOutside: a touch the owner did not see', () => {
  const c = new LifecycleController({});
  let n = 0;
  c.registry.addLifecycleCallback('didTouchOutside', () => n++);
  c.attach();
  const inside = { nativeEvent: { timestamp: 1, identifier: 0 } };
  c.onTouchStart(inside);
  dispatchTouchStart(inside);
  assert.equal(n, 0);
  dispatchTouchStart({ nativeEvent: { timestamp: 2, identifier: 0 } });
  assert.equal(n, 1);
  c.detach();
  dispatchTouchStart({ nativeEvent: { timestamp: 3, identifier: 0 } });
  assert.equal(n, 1);
});
