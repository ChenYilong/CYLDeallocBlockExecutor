import 'package:cyl_dealloc_block_executor/cyl_dealloc_block_executor.dart';
import 'package:flutter_test/flutter_test.dart';

class Thing {}

void main() {
  test('a container gives its object and keeps its own identity', () {
    final a = Thing();
    final box = WeakObjectContainer<Thing>(a);
    expect(box.target, same(a));
    expect(box.isAlive, isTrue);
    expect(box.refersTo(a), isTrue);
    expect(box.refersTo(Thing()), isFalse);
    expect(box.refersTo(null), isFalse);
    expect(box == WeakObjectContainer<Thing>(a), isFalse);
    expect({box}.contains(box), isTrue);
  });

  test('a container of a torn-down owner reports no object, and stays in its set', () {
    final owner = Thing();
    final box = WeakObjectContainer<Thing>(owner);
    final set = {box};
    final r = LifecycleRegistry.of(owner);
    expect(r.isTornDown, isFalse);
    Object? seen;
    r.addDeallocCallback<Thing>((o, id, info) => seen = box.target);
    r.runDealloc();
    expect(seen, same(owner), reason: 'still there while the teardown blocks run');
    expect(r.isTornDown, isTrue);
    expect(box.target, isNull);
    expect(box.isAlive, isFalse);
    expect(box.refersTo(owner), isFalse);
    expect(set.contains(box), isTrue);
  });

  test('an object without a registry is never torn down', () {
    final a = Thing();
    expect(WeakObjectContainer<Thing>(a).target, same(a));
  });

  test('weak objects by key: set, get, replace, remove, wrong type', () {
    final r = LifecycleRegistry.of(Thing());
    final a = Thing();
    final b = Thing();
    expect(r.weakObject<Thing>('delegate'), isNull);
    r.setWeakObject('delegate', a);
    expect(r.weakObject<Thing>('delegate'), same(a));
    expect(r.weakObject<StringBuffer>('delegate'), isNull);
    r.setWeakObject('delegate', b);
    expect(r.weakObject<Thing>('delegate'), same(b));
    r.setWeakObject('delegate', null);
    expect(r.weakObject<Thing>('delegate'), isNull);
  });

  test('a weak object that was torn down is gone for its holder', () {
    final holder = LifecycleRegistry.of(Thing());
    final delegate = Thing();
    holder.setWeakObject('delegate', delegate);
    LifecycleRegistry.of(delegate).runDealloc();
    expect(holder.weakObject<Thing>('delegate'), isNull);
  });

  test('the holder forgets its weak objects at its own teardown, after the teardown blocks', () {
    final r = LifecycleRegistry.of(Thing());
    final delegate = Thing();
    r.setWeakObject('delegate', delegate);
    Object? seen;
    r.addDeallocCallback<Thing>((o, id, info) => seen = r.weakObject<Thing>('delegate'));
    r.runDealloc();
    expect(seen, same(delegate));
    expect(r.weakObject<Thing>('delegate'), isNull);
  });
}
