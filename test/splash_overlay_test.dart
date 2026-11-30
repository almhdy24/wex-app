import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/design/theme.dart';
import 'package:wex_app/ui/splash_overlay.dart';

const _overlay = Key('splash-overlay');
const _tagline = Key('splash-tagline');

/// Advances the fake clock in 20 ms frames (tickers only move when frames are pumped).
Future<void> _advance(WidgetTester t, int ms) async {
  for (var i = 0; i < ms; i += 20) {
    await t.pump(const Duration(milliseconds: 20));
  }
}

class _Host extends StatefulWidget {
  final ValueNotifier<bool> ready;
  final Brightness brightness;
  const _Host(this.ready, {this.brightness = Brightness.light});
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: buildWexTheme(brightness: widget.brightness),
        locale: const Locale('ar'),
        home: ValueListenableBuilder<bool>(
          valueListenable: widget.ready,
          builder: (_, ready, __) => Directionality(
            textDirection: TextDirection.rtl,
            child: SplashStage(
              ready: ready,
              child: const Scaffold(body: Center(child: Text('home'))),
            ),
          ),
        ),
      );
}

double _tagOpacity(WidgetTester t) =>
    t.widget<FadeTransition>(find.byKey(_tagline)).opacity.value;

void main() {
  setUp(() => TestWidgetsFlutterBinding.ensureInitialized());

  testWidgets('data ready: holds the 0.9 s minimum, then hands off by 1.4 s',
      (t) async {
    final ready = ValueNotifier(true);
    await t.pumpWidget(_Host(ready));
    expect(find.byKey(_overlay), findsOneWidget);
    expect(_tagOpacity(t), 0);

    await _advance(t, 880);
    expect(find.byKey(_overlay), findsOneWidget, reason: 'min hold 0.9 s');
    expect(_tagOpacity(t), greaterThan(0.9), reason: 'tagline has faded in');

    await _advance(t, 520); // 1.40 s
    expect(find.byKey(_overlay), findsNothing,
        reason: 'total splash <= 1.4 s when data is ready');
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('not ready: held until the 2.0 s cap, never longer', (t) async {
    final ready = ValueNotifier(false);
    await t.pumpWidget(_Host(ready));
    await _advance(t, 1960);
    expect(find.byKey(_overlay), findsOneWidget);
    await _advance(t, 420); // 2.0 s cap + 320 ms hand-off
    expect(find.byKey(_overlay), findsNothing);
  });

  testWidgets('becoming ready after the minimum leaves immediately', (t) async {
    final ready = ValueNotifier(false);
    await t.pumpWidget(_Host(ready));
    await _advance(t, 1200);
    expect(find.byKey(_overlay), findsOneWidget);
    ready.value = true;
    await _advance(t, 460);
    expect(find.byKey(_overlay), findsNothing);
  });

  testWidgets('taps are swallowed while the logo plays', (t) async {
    var taps = 0;
    final ready = ValueNotifier(false);
    await t.pumpWidget(MaterialApp(
      home: SplashStage(
        ready: ready.value,
        child: Scaffold(
          body: Center(
            child: ElevatedButton(
                onPressed: () => taps++, child: const Text('go')),
          ),
        ),
      ),
    ));
    await t.tap(find.text('go'), warnIfMissed: false);
    expect(taps, 0);
    await t.pumpWidget(const SizedBox()); // dispose: cancels the hold timers
  });

  testWidgets('reduce motion: static logo at once, short hold, 120 ms fade',
      (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final ready = ValueNotifier(true);
    await t.pumpWidget(_Host(ready));
    expect(find.byKey(_overlay), findsOneWidget);
    expect(_tagOpacity(t), 1, reason: 'finished logo from the first frame');
    await _advance(t, 280);
    expect(find.byKey(_overlay), findsOneWidget);
    await _advance(t, 200); // 0.3 s hold + 0.12 s fade
    expect(find.byKey(_overlay), findsNothing);
  });

  testWidgets('dark variant builds and finishes', (t) async {
    final ready = ValueNotifier(true);
    await t.pumpWidget(_Host(ready, brightness: Brightness.dark));
    expect(find.byKey(const Key('splash-symbol')), findsOneWidget);
    await _advance(t, 1400);
    expect(find.byKey(_overlay), findsNothing);
  });
}
