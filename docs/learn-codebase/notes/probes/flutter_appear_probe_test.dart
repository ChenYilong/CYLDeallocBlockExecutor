// Temporary probe for M1 and M2. Copy into Flutter/test/ of a scratch copy, then: flutter test test/flutter_appear_probe_test.dart
import 'package:cyl_dealloc_block_executor/cyl_dealloc_block_executor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final observer = RouteObserver<ModalRoute<dynamic>>();
final List<String> seen = [];

class Page extends StatefulWidget {
  const Page({super.key});
  @override
  State<Page> createState() => PageState();
}

class PageState extends State<Page> with CYLLifecycleMixin<Page> {
  @override
  RouteObserver<ModalRoute<dynamic>>? get lifecycleRouteObserver => observer;
  @override
  void initState() {
    for (final e in [LifecycleEvent.viewWillAppear, LifecycleEvent.viewDidAppear, LifecycleEvent.viewWillDisappear,
        LifecycleEvent.viewDidDisappear, LifecycleEvent.didEnterScreen, LifecycleEvent.didLeaveScreen]) {
      lifecycle.addLifecycleCallback<PageState>(e, (o, id, i) => seen.add(e.name));
    }
    super.initState();
  }
  @override
  void didChangeDependencies() {
    // ignore: avoid_print
    print('PROBE   at subscribe: offstage=${ModalRoute.of(context)!.offstage} status=${ModalRoute.of(context)!.animation!.status.name}');
    super.didChangeDependencies();
  }
  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('page'));
}

String anim(WidgetTester t) {
  final el = find.byType(Page, skipOffstage: false);
  if (el.evaluate().isEmpty) return 'gone';
  final r = ModalRoute.of(t.element(el))!;
  return 'offstage=${r.offstage} proxy=${r.animation!.value.toStringAsFixed(2)}';
}

void main() {
  for (final material in [true, false]) {
    for (final popAfter in [50, 1000]) {
      testWidgets('probe material=$material popAfter=$popAfter', (tester) async {
        seen.clear();
        final nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(material
            ? MaterialApp(navigatorKey: nav, navigatorObservers: [observer], home: const Text('home'))
            : Directionality(textDirection: TextDirection.ltr, child: MediaQuery(data: const MediaQueryData(),
                child: Navigator(key: nav, observers: [observer], onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, __, ___) => const Text('home'))))));
        nav.currentState!.push(PageRouteBuilder<void>(
            transitionDuration: const Duration(milliseconds: 300), reverseTransitionDuration: const Duration(milliseconds: 300),
            pageBuilder: (_, __, ___) => const Page()));
        await tester.pump();
        // ignore: avoid_print
        print('PROBE material=$material popAfter=$popAfter first frame: ${anim(tester)} | ${seen.join(', ')}');
        await tester.pump(Duration(milliseconds: popAfter));
        print('PROBE   before pop: ${anim(tester)} | ${seen.join(', ')}');
        seen.add('<pop>');
        nav.currentState!.pop();
        await tester.pumpAndSettle();
        print('PROBE   end: ${seen.join(', ')}');
      });
    }
  }
}
