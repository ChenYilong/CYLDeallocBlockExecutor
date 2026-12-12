import 'package:cyl_dealloc_block_executor/cyl_dealloc_block_executor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

final List<String> log = [];

class Probe extends StatefulWidget {
  const Probe({super.key});
  @override
  State<Probe> createState() => ProbeState();
}

class ProbeState extends State<Probe> with CYLLifecycleMixin<Probe> {
  @override
  void initState() {
    super.initState();
    for (final event in [LifecycleEvent.appDidBecomeActiveOnScreen, LifecycleEvent.didTouchOutside]) {
      lifecycle.addLifecycleCallback(event, (owner, id, info) => log.add(event.name));
    }
  }

  @override
  // The full-screen color is what a real page has: a touch on empty space reaches the TapRegionSurface.
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: Align(
          alignment: Alignment.topLeft,
          child: touchOutsideLifecycle(child: const SizedBox(width: 50, height: 50)),
        ),
      );
}

void main() {
  setUp(log.clear);

  testWidgets('appDidBecomeActiveOnScreen: once per activation, only on screen', (tester) async {
    await tester.pumpWidget(const Directionality(textDirection: TextDirection.ltr, child: Probe()));
    void cycle() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }

    cycle();
    expect(log, isEmpty);
    tester.state<ProbeState>(find.byType(Probe)).setScreenVisible(true);
    cycle();
    expect(log, ['appDidBecomeActiveOnScreen']);
  });

  testWidgets('appDidBecomeActiveOnScreen: not for the first resumed of a cold start', (tester) async {
    void to(AppLifecycleState state) => tester.binding.handleAppLifecycleStateChanged(state);
    to(AppLifecycleState.inactive);
    await tester.pumpWidget(const Directionality(textDirection: TextDirection.ltr, child: Probe()));
    tester.state<ProbeState>(find.byType(Probe)).setScreenVisible(true);
    to(AppLifecycleState.resumed);
    expect(log, isEmpty);
    to(AppLifecycleState.inactive);
    to(AppLifecycleState.resumed);
    expect(log, ['appDidBecomeActiveOnScreen']);
  });

  testWidgets('didTouchOutside: a pointer down outside the wrapped child', (tester) async {
    await tester.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr, child: TapRegionSurface(child: Probe())));
    await tester.tapAt(const Offset(10, 10));
    expect(log, isEmpty);
    await tester.tapAt(const Offset(300, 300));
    expect(log, ['didTouchOutside']);
  });
}
