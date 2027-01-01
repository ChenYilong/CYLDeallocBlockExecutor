import 'package:cyl_dealloc_block_executor/cyl_dealloc_block_executor.dart';
import 'package:flutter_test/flutter_test.dart';

class Owner {}

LifecycleInfo info(LifecycleEvent e, LifecycleTiming t) =>
    LifecycleInfo(event: e, timing: t);

void main() {
  const e = LifecycleEvent.viewDidLayoutSubviews;
  const end = LifecycleTiming.end;
  late Owner owner;
  late LifecycleRegistry r;
  late List<String> log;

  setUp(() {
    owner = Owner();
    r = LifecycleRegistry.of(owner);
    log = [];
  });

  void fire([LifecycleTiming t = LifecycleTiming.end]) {
    r.setManualLifecycleDispatch(true, {e});
    r.invokeLifecycleCallbacks(e, t, info(e, t));
  }

  test('one registry per owner', () {
    expect(LifecycleRegistry.of(owner), same(r));
  });

  test('order by identifier, owner and identifier in every block', () {
    final a = r.addLifecycleCallback<Owner>(e, (o, id, i) {
      expect(o, same(owner));
      log.add('a$id');
    }, timing: end);
    final b = r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('b$id'),
        timing: end);
    expect(b, greaterThan(a));
    fire();
    expect(log, ['a$a', 'b$b']);
  });

  test('typed owner', () {
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add(o.runtimeType.toString()),
        timing: end);
    fire();
    expect(log, ['Owner']);
  });

  test('cancel one by identifier and by key; unknown identifier is false', () {
    final a = r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('a'), timing: end);
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('b'), timing: end, key: 'k');
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('c'), timing: end);
    expect(r.cancelLifecycleCallback(identifier: a), isTrue);
    expect(r.cancelLifecycleCallback(identifier: a), isFalse);
    expect(r.cancelLifecycleCallback(key: 'k'), isTrue);
    fire();
    expect(log, ['c']);
  });

  test('cancel all by event and timing', () {
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('end'), timing: end);
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('after'));
    r.cancelAllLifecycleCallbacks(e, timing: end);
    fire();
    fire(LifecycleTiming.afterSuper);
    expect(log, ['after']);
  });

  test('invoke once, re-arm runs it again', () {
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('once'),
        timing: end, invokeOnce: true);
    fire();
    fire();
    expect(log, ['once']);
    r.rearmLifecycleCallbacks(e);
    fire();
    expect(log, ['once', 'once']);
  });

  test('replace by key starts unfired and keeps one block', () {
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('old'),
        timing: end, invokeOnce: true, key: 'test.sample.layoutBlock');
    fire();
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('new'),
        timing: end, invokeOnce: true, key: 'test.sample.layoutBlock');
    fire();
    fire();
    expect(log, ['old', 'new']);
    expect(r.blockCount, 1);
  });

  test('isolation: cancel-all and re-arm by event skip keyed blocks', () {
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('core'),
        timing: end, invokeOnce: true, key: 'test.sample.x');
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('app'),
        timing: end, invokeOnce: true);
    fire();
    r.rearmLifecycleCallbacks(e); // re-arms only the app block
    fire();
    expect(log, ['core', 'app', 'app']);
    r.cancelAllLifecycleCallbacks(e); // keeps the core block
    expect(r.blockCount, 1);
    r.rearmLifecycleCallback(key: 'test.sample.x');
    fire();
    expect(log.last, 'core');
  });

  test('add and cancel from inside a block', () {
    late int second;
    r.addLifecycleCallback<Owner>(e, (o, id, i) {
      log.add('first');
      r.cancelLifecycleCallback(identifier: second);
      r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('added'), timing: end);
    }, timing: end);
    second = r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('second'),
        timing: end);
    fire();
    expect(log, ['first']);
    fire();
    expect(log, ['first', 'first', 'added']);
  });

  test('timing carried in info', () {
    r.addLifecycleCallback<Owner>(e, (o, id, i) {
      log.add('${i.event!.name}/${i.timing.name}');
    }, timing: end);
    fire();
    expect(log, ['viewDidLayoutSubviews/end']);
  });

  test('performLifecycle without a hook: all timings, once at the outermost', () {
    for (final t in LifecycleTiming.values) {
      r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add(t.name), timing: t);
    }
    r.performLifecycle(e, info(e, end), callSuper: () {
      log.add('super');
      r.performLifecycle(e, info(e, end),
          callSuper: () => log.add('inner super'), body: () => log.add('inner body'));
    }, body: () => log.add('body'));
    expect(log, [
      'beforeSuper', 'super', 'inner super', 'inner body', 'afterSuper', 'body', 'end'
    ]);
  });

  test('performLifecycle with a hook adds only end', () {
    r.hookInstalled = true;
    for (final t in LifecycleTiming.values) {
      r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add(t.name), timing: t);
    }
    r.performLifecycle(e, info(e, end),
        callSuper: () => log.add('super'), body: () => log.add('body'));
    expect(log, ['super', 'body', 'end']);
  });

  test('manual per timing: the hook skips only the declared timing', () {
    r.hookInstalled = true;
    r.setManualLifecycleDispatch(true, {e}, timings: {end});
    expect(r.isAutomatic(e, LifecycleTiming.afterSuper), isTrue);
    expect(r.isAutomatic(e, end), isFalse);
    r.addLifecycleCallback<Owner>(e, (o, id, i) => log.add('end'), timing: end);
    r.performLifecycle(e, info(e, end), callSuper: () {}, body: () {});
    expect(log, isEmpty, reason: 'declared manual: perform does not fire it');
    r.invokeLifecycleCallbacks(e, end, info(e, end));
    expect(log, ['end']);
  });

  test('raw invoke needs the event declared manual', () {
    expect(() => r.invokeLifecycleCallbacks(e, end, info(e, end)),
        throwsAssertionError);
  });

  test('dealloc: order, once, shared identifiers, keyed replacement', () {
    final a = r.addDeallocCallback<Owner>((o, id, i) {
      expect(i.isDealloc, isTrue);
      log.add('a$id');
    });
    final l = r.addLifecycleCallback<Owner>(e, (o, id, i) {}, timing: end);
    r.addDeallocCallback<Owner>((o, id, i) => log.add('old'), key: 'k');
    final c = r.addDeallocCallback<Owner>((o, id, i) => log.add('new'), key: 'k');
    expect(l, a + 1, reason: 'one counter');
    r.runDealloc();
    r.runDealloc();
    expect(log, ['a$a', 'new']);
    expect(c, greaterThan(l));
  });

  test('dealloc isolation: cancel-all keeps keyed, cancel by key removes it', () {
    r.addDeallocCallback<Owner>((o, id, i) => log.add('app'));
    r.addDeallocCallback<Owner>((o, id, i) => log.add('core'), key: 'test.sample.kvo');
    r.cancelAllDeallocCallbacks();
    r.runDealloc();
    expect(log, ['core']);
    log.clear();
    r.addDeallocCallback<Owner>((o, id, i) => log.add('core2'), key: 'test.sample.kvo');
    expect(r.cancelDeallocCallback(key: 'test.sample.kvo'), isTrue);
    r.runDealloc();
    expect(log, isEmpty);
  });

  test('a torn-down forward target hears nothing, and hears again after a remount', () {
    final from = Object(), to = Object();
    final source = LifecycleRegistry.of(from), target = LifecycleRegistry.of(to);
    final log = <String>[];
    source.forwardLifecycleEvents(target);
    target.addLifecycleCallback<Object>(LifecycleEvent.didEnterScreen, (o, id, i) => log.add('event'));
    target.runDealloc();
    source.fireAutomatic(LifecycleEvent.didEnterScreen, LifecycleTiming.afterSuper,
        const LifecycleInfo(event: LifecycleEvent.didEnterScreen, timing: LifecycleTiming.afterSuper));
    expect(log, isEmpty);
    target.markMounted();
    source.fireAutomatic(LifecycleEvent.didEnterScreen, LifecycleTiming.afterSuper,
        const LifecycleInfo(event: LifecycleEvent.didEnterScreen, timing: LifecycleTiming.afterSuper));
    expect(log, ['event']);
  });

  test('a cycle of forwards ends, one delivery passes through a registry once', () {
    final first = Object(), second = Object();
    final a = LifecycleRegistry.of(first), b = LifecycleRegistry.of(second);
    final log = <String>[];
    a.addLifecycleCallback<Object>(LifecycleEvent.didEnterScreen, (o, id, i) => log.add('a'));
    b.addLifecycleCallback<Object>(LifecycleEvent.didEnterScreen, (o, id, i) => log.add('b'));
    a.addCustomCallback<Object>('x', (o, id, i) => log.add('a x'));
    b.addCustomCallback<Object>('x', (o, id, i) => log.add('b x'));
    a.forwardLifecycleEvents(b);
    b.forwardLifecycleEvents(a);
    a.forwardLifecycleEvents(a); // and to itself
    a.fireAutomatic(LifecycleEvent.didEnterScreen, LifecycleTiming.afterSuper,
        const LifecycleInfo(event: LifecycleEvent.didEnterScreen, timing: LifecycleTiming.afterSuper));
    a.postLifecycleEvent('x');
    expect(log, ['a', 'b', 'a x', 'b x']);
  });
}
