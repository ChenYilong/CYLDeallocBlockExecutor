import assert from 'node:assert/strict';
import { afterEach, beforeEach, test } from 'node:test';
import { LifecycleCenter, LifecycleRegistry, WebPageController } from '../cyldeallocblockexecutor/src/main/ets/index';

beforeEach(() => LifecycleCenter.reset());
afterEach(() => LifecycleCenter.reset());

test('a torn-down forward target hears nothing, and hears again once it is mounted again', () => {
  const source = LifecycleRegistry.of({});
  const owner = {};
  const target = LifecycleRegistry.of(owner);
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

test('a host torn down before destroy() still hears the last webPageDidLeave', () => {
  const host = {};
  const pages = new WebPageController(host);
  const log: string[] = [];
  pages.registry.addLifecycleCallback('webPageDidLeave', () => log.push('leave'));
  pages.pageStarted('https://a.example/');
  pages.registry.runDealloc();
  pages.destroy();
  assert.deepEqual(log, ['leave']);
});
