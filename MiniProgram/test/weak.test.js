const assert = require('node:assert/strict');
const { test } = require('node:test');
const { LifecycleRegistry, WeakObjectContainer } = require('../index.js');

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
  const box = new WeakObjectContainer({ name: 'a' });
  assert.equal(box.name, undefined);
});

test('a container of a torn-down owner reports no object, and stays a member of its set', () => {
  const owner = {};
  const box = new WeakObjectContainer(owner);
  const set = new Set([box]);
  const r = LifecycleRegistry.of(owner);
  assert.equal(r.isTornDown, false);
  let seen;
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
  let seen;
  r.addDeallocCallback(() => { seen = r.weakObject('delegate'); });
  r.runDealloc();
  assert.equal(seen, delegate);
  assert.equal(r.weakObject('delegate'), undefined);
});

test('without WeakRef the container holds strongly and lets go at the teardown', () => {
  const saved = globalThis.WeakRef;
  globalThis.WeakRef = undefined;
  try {
    const owner = {};
    const box = new WeakObjectContainer(owner);
    assert.equal(box.target, owner);
    LifecycleRegistry.of(owner).runDealloc();
    assert.equal(box.target, undefined);
    assert.equal(box.ref, undefined, 'the strong reference is dropped');
  } finally {
    globalThis.WeakRef = saved;
  }
});
