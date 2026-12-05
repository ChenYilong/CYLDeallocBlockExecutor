const assert = require('node:assert/strict');
const { test } = require('node:test');
const { LifecycleController, applicationDidBecomeActive, dispatchTouchStart } = require('../index.js');

test('appDidBecomeActiveOnScreen: once per activation, only for an owner on screen', () => {
  const c = new LifecycleController({});
  let n = 0;
  c.registry.addLifecycleCallback('appDidBecomeActiveOnScreen', () => n++);
  c.onShow();
  c.onReady();
  applicationDidBecomeActive();
  assert.equal(n, 1);
  c.onHide();
  applicationDidBecomeActive();
  assert.equal(n, 1);
  c.onShow();
  assert.equal(n, 2);
  c.onUnload();
  applicationDidBecomeActive();
  assert.equal(n, 2);
});

test('didTouchOutside: a touch the owner did not see', () => {
  const c = new LifecycleController({});
  let n = 0;
  c.registry.addLifecycleCallback('didTouchOutside', () => n++);
  c.ownerTouchStart({ timeStamp: 1 });
  dispatchTouchStart({ timeStamp: 1 });
  assert.equal(n, 0);
  dispatchTouchStart({ timeStamp: 2 });
  assert.equal(n, 1);
  c.onUnload();
  dispatchTouchStart({ timeStamp: 3 });
  assert.equal(n, 1);
});
