import assert from 'node:assert/strict';
import { test } from 'node:test';
import { LifecycleController, applicationDidBecomeActive, dispatchTouchStart } from '../cyldeallocblockexecutor/src/main/ets/index';

test('appDidBecomeActiveOnScreen: once per activation, only for an owner on screen', () => {
  const c = new LifecycleController({});
  let n = 0;
  c.registry.addLifecycleCallback('appDidBecomeActiveOnScreen', () => n++);
  c.onPageShow();
  applicationDidBecomeActive();
  assert.equal(n, 1);
  c.onPageHide();
  applicationDidBecomeActive();
  assert.equal(n, 1);
  c.onPageShow();
  assert.equal(n, 2);
  c.aboutToDisappear();
  applicationDidBecomeActive();
  assert.equal(n, 2);
});

test('didTouchOutside: a touch the owner did not see', () => {
  const c = new LifecycleController({});
  let n = 0;
  c.registry.addLifecycleCallback('didTouchOutside', () => n++);
  c.ownerTouchStart({ timestamp: 1 });
  dispatchTouchStart({ timestamp: 1 });
  assert.equal(n, 0);
  dispatchTouchStart({ timestamp: 2 });
  assert.equal(n, 1);
  c.aboutToDisappear();
  dispatchTouchStart({ timestamp: 3 });
  assert.equal(n, 1);
});
