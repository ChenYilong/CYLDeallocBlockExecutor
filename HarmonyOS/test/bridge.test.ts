// The ArkUI bridge with a fake window (F9 and F10 of docs/instructions/learn-codebase). UNVERIFIED on a device by this test:
// it checks the order of the calls the bridge makes, not what ArkUI calls.
import assert from 'node:assert/strict';
import { test } from 'node:test';

// A computed URL, so that `tsc` does not try to resolve the `.ets` file.
const url = new URL('../cyldeallocblockexecutor/src/main/ets/CYLLifecycleBridge.ets', import.meta.url).href;
const { CYLLifecycleBridge } = await import(url);

function fakeWindow() {
  const listeners: string[] = [];
  return {
    listeners,
    on: (name: string) => listeners.push(name),
    off: (name: string) => {
      const i = listeners.indexOf(name);
      assert.notEqual(i, -1, `off('${name}') without a matching on()`);
      listeners.splice(i, 1);
    },
  };
}

test('F9: a component removed while shown disappears before it leaves the window', () => {
  const bridge = new CYLLifecycleBridge({});
  const win = fakeWindow();
  const log: string[] = [];
  for (const e of ['viewWillDisappear', 'viewDidDisappear', 'didLeaveScreen', 'didMoveToWindow', 'didMoveToParent']) {
    bridge.controller.registry.addLifecycleCallback(e, () => log.push(e));
  }
  bridge.aboutToAppear();
  bridge.attachWindow(win);
  bridge.onPageShow();
  bridge.controller.registry.addDeallocCallback(() => log.push('dealloc'));
  log.length = 0;
  bridge.aboutToDisappear(); // no onPageHide first
  assert.deepEqual(log, ['viewWillDisappear', 'viewDidDisappear', 'didLeaveScreen', 'didMoveToWindow', 'didMoveToParent', 'dealloc']);
  assert.deepEqual(win.listeners, []);
});

test('F10: one rotation fires viewWillTransition once, from the root component only', () => {
  const bridge = new CYLLifecycleBridge({});
  const win = fakeWindow();
  let transitions = 0;
  bridge.controller.registry.addLifecycleCallback('viewWillTransition', () => transitions++);
  bridge.onAreaChange({ width: 0, height: 0 }, { width: 376, height: 742 });
  bridge.attachWindow(win);
  assert.deepEqual(win.listeners, ['avoidAreaChange']);
  transitions = 0;
  bridge.onAreaChange({ width: 376, height: 742 }, { width: 809, height: 348 });
  assert.equal(transitions, 1);
});
