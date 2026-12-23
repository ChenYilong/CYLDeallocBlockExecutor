import assert from 'node:assert/strict';
import { test } from 'node:test';
import { LifecycleCenter, LifecycleRegistry, WeakObjectContainer } from '../src/index.ts';

test('a container gives its object and keeps its own identity', () => {
  const object = { name: 'a' };
  const box = new WeakObjectContainer(object);
  assert.equal(box.target, object);
  assert.equal(box.isAlive, true);
  assert.equal(box.refersTo(object), true);
  assert.equal(box.refersTo({ name: 'a' }), false);
  const set = new Set([box]);
  assert.equal(set.has(box), true);
});

test('a container forwards nothing to its object', () => {
  const box = new WeakObjectContainer({ name: 'a' }) as unknown as Record<string, unknown>;
  assert.equal(box.name, undefined);
});

test('a container of a torn-down owner reports no object, and stays a member of its set', () => {
  const owner = {};
  const box = new WeakObjectContainer(owner);
  const set = new Set([box]);
  const r = LifecycleRegistry.of(owner);
  assert.equal(r.isTornDown, false);
  let seen: object | undefined;
  r.addDeallocCallback(() => { seen = box.target; });
  r.runDealloc();
  assert.equal(seen, owner, 'still there while the teardown blocks run');
  assert.equal(r.isTornDown, true);
  assert.equal(box.target, undefined);
  assert.equal(box.isAlive, false);
  assert.equal(box.refersTo(owner), false);
  assert.equal(set.has(box), true);
});

test('an object without a registry is never torn down', () => {
  const object = {};
  const box = new WeakObjectContainer(object);
  assert.equal(box.target, object);
});

test('weak objects by key: set, get, replace, remove', () => {
  const r = LifecycleRegistry.of({});
  const a = {};
  const b = {};
  assert.equal(r.weakObject('delegate'), undefined);
  r.setWeakObject('delegate', a);
  assert.equal(r.weakObject('delegate'), a);
  r.setWeakObject('delegate', b);
  assert.equal(r.weakObject('delegate'), b);
  r.setWeakObject('delegate', undefined);
  assert.equal(r.weakObject('delegate'), undefined);
});

test('a weak object that was torn down is gone for its holder', () => {
  const holder = LifecycleRegistry.of({});
  const delegate = {};
  holder.setWeakObject('delegate', delegate);
  LifecycleRegistry.of(delegate).runDealloc();
  assert.equal(holder.weakObject('delegate'), undefined);
});

test('the holder forgets its weak objects at its own teardown, after the teardown blocks', () => {
  const r = LifecycleRegistry.of({});
  const delegate = {};
  r.setWeakObject('delegate', delegate);
  let seen: object | undefined;
  r.addDeallocCallback(() => { seen = r.weakObject('delegate'); });
  r.runDealloc();
  assert.equal(seen, delegate);
  assert.equal(r.weakObject('delegate'), undefined);
});

test('markMounted makes a torn-down owner alive again', () => {
  const owner = {};
  const box = new WeakObjectContainer(owner);
  const r = LifecycleRegistry.of(owner);
  r.runDealloc();
  assert.equal(box.target, undefined);
  r.markMounted();
  assert.equal(r.isTornDown, false);
  assert.equal(box.target, owner);
});

// Written for a JavaScript engine without WeakRef (2026-12-21); not verified on RNOH.
test('without WeakRef the registry, forwards and containers still work', () => {
  const original = globalThis.WeakRef;
  (globalThis as { WeakRef?: unknown }).WeakRef = undefined;
  try {
    const owner = {};
    const target = {};
    const r = LifecycleRegistry.of(owner);
    const log: string[] = [];
    const targetRegistry = LifecycleRegistry.of(target);
    targetRegistry.addCustomCallback('test.moment', () => log.push('forwarded'));
    r.forwardLifecycleEvents(targetRegistry);
    r.postLifecycleEvent('test.moment');
    assert.deepEqual(log, ['forwarded']);
    // The scrolling path of the center keeps the owner between the two events.
    LifecycleCenter.addCallback('scrollDidEndScrolling', () => log.push('ended'));
    r.fireAutomatic('scrollWillBeginDragging', 'afterSuper');
    assert.equal(LifecycleCenter.isUserScrolling, true);
    r.fireAutomatic('scrollDidEndScrolling', 'afterSuper');
    assert.equal(LifecycleCenter.isUserScrolling, false);
    assert.deepEqual(log, ['forwarded', 'ended']);
    const box = new WeakObjectContainer(owner);
    assert.equal(box.target, owner);
    r.runDealloc();
    assert.equal(box.target, undefined);
    assert.equal((box as unknown as { ref: { deref(): unknown } }).ref.deref(), undefined, 'the box lets go of a torn-down object');
    r.markMounted();
    assert.equal(box.target, owner, 'and has it again after a remount');
  } finally {
    LifecycleCenter.reset();
    globalThis.WeakRef = original;
  }
});
