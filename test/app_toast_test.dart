import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/design/theme.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/l10n/tr.dart';
import 'package:wex_app/ui/app_toast.dart';

/// A screen with a bottom bar and a field, so overlap with them can be asserted.
class _Host extends StatelessWidget {
  final void Function(BuildContext) onReady;
  const _Host(this.onReady);
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Builder(builder: (c) {
          WidgetsBinding.instance.addPostFrameCallback((_) => onReady(c));
          return const Center(child: TextField(key: Key('field')));
        }),
        bottomNavigationBar: const SizedBox(key: Key('bar'), height: 64),
      );
}

late BuildContext _ctx;

/// Builds the overlay entry, then lets the 200 ms entrance / 120 ms exit finish.
Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

Future<void> _pump(WidgetTester t,
    {bool reduce = false, double topInset = 24}) async {
  AppToast.reset();
  t.view.physicalSize = const Size(400, 800);
  t.view.devicePixelRatio = 1;
  t.view.padding = FakeViewPadding(top: topInset);
  t.view.viewPadding = FakeViewPadding(top: topInset);
  if (reduce) {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  }
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearAllTestValues();
    AppToast.dismiss();
  });
  await t.pumpWidget(MaterialApp(
    theme: buildWexTheme(),
    home: _Host((c) => _ctx = c),
  ));
  await t.pump();
}

void main() {
  testWidgets('shows under the status bar, never over the bottom bar',
      (t) async {
    await _pump(t, topInset: 24);
    AppToast.success(_ctx, 'تم الحفظ');
    await _settle(t);
    final r = t.getRect(find.text('تم الحفظ'));
    expect(r.top, greaterThanOrEqualTo(24 + 8), reason: 'below the status bar');
    expect(r.bottom, lessThan(200), reason: 'anchored to the top');
    final bar = t.getRect(find.byKey(const Key('bar')));
    expect(r.overlaps(bar), isFalse);
  });

  testWidgets('keyboard up does not move it (top anchored)', (t) async {
    await _pump(t);
    AppToast.info(_ctx, 'معلومة');
    await _settle(t);
    final before = t.getRect(find.text('معلومة'));
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pump();
    expect(t.getRect(find.text('معلومة')).top, before.top);
  });

  testWidgets('success auto-dismisses after 3 s, error after 5 s', (t) async {
    await _pump(t);
    AppToast.success(_ctx, 'نجاح');
    await _settle(t);
    expect(find.text('نجاح'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('نجاح'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await _settle(t);
    expect(find.text('نجاح'), findsNothing);

    AppToast.error(_ctx, 'خطأ');
    await _settle(t);
    await t.pump(const Duration(seconds: 4));
    expect(find.text('خطأ'), findsOneWidget, reason: 'errors stay 5 s');
    await t.pump(const Duration(seconds: 1));
    await _settle(t);
    expect(find.text('خطأ'), findsNothing);
  });

  testWidgets('error has a visible close button and an optional action',
      (t) async {
    await _pump(t);
    var retried = 0;
    AppToast.error(_ctx, 'تعذّر الاتصال',
        action: ToastAction(tr('err.retry'), () => retried++));
    await _settle(t);
    expect(find.byTooltip('إغلاق التنبيه'), findsOneWidget);
    await t.tap(find.text(tr('err.retry')));
    await _settle(t);
    expect(retried, 1);
    expect(find.text('تعذّر الاتصال'), findsNothing);

    AppToast.error(_ctx, 'آخر');
    await _settle(t);
    await t.tap(find.byTooltip('إغلاق التنبيه'));
    await _settle(t);
    expect(find.text('آخر'), findsNothing);
  });

  testWidgets('tap, swipe up and sideways swipe dismiss', (t) async {
    await _pump(t);
    AppToast.info(_ctx, 'اضغط');
    await _settle(t);
    await t.tap(find.text('اضغط'));
    await _settle(t);
    expect(find.text('اضغط'), findsNothing);

    AppToast.info(_ctx, 'اسحب لأعلى');
    await _settle(t);
    await t.fling(find.text('اسحب لأعلى'), const Offset(0, -80), 800);
    await _settle(t);
    expect(find.text('اسحب لأعلى'), findsNothing);

    AppToast.info(_ctx, 'اسحب جانبًا');
    await _settle(t);
    await t.fling(find.text('اسحب جانبًا'), const Offset(200, 0), 900);
    await _settle(t);
    expect(find.text('اسحب جانبًا'), findsNothing);
  });

  testWidgets('one at a time: a new toast replaces the old one', (t) async {
    await _pump(t);
    AppToast.info(_ctx, 'الأول');
    await _settle(t);
    AppToast.info(_ctx, 'الثاني');
    await _settle(t);
    expect(find.text('الأول'), findsNothing);
    expect(find.text('الثاني'), findsOneWidget);
  });

  testWidgets('identical messages are deduplicated and restart the timer',
      (t) async {
    await _pump(t);
    AppToast.info(_ctx, 'مكرر');
    await _settle(t);
    await t.pump(const Duration(seconds: 2));
    AppToast.info(_ctx, 'مكرر'); // restarts the 3 s countdown
    await t.pump(const Duration(seconds: 2));
    expect(find.text('مكرر'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await _settle(t);
    expect(find.text('مكرر'), findsNothing);
  });

  testWidgets('haptic on error only', (t) async {
    await _pump(t);
    final calls = <String>[];
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        calls.add(call.arguments.toString());
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    AppToast.success(_ctx, 'ناجح');
    await _settle(t);
    expect(calls, isEmpty);
    AppToast.error(_ctx, 'فاشل');
    await _settle(t);
    expect(calls, hasLength(1));
  });

  testWidgets('announced as a live region', (t) async {
    await _pump(t);
    final handle = t.ensureSemantics();
    AppToast.warning(_ctx, 'تنبيه هام');
    await _settle(t);
    final live = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.liveRegion == true);
    expect(live, findsOneWidget);
    expect(find.descendant(of: live, matching: find.text('تنبيه هام')),
        findsOneWidget);
    handle.dispose();
  });

  testWidgets('honours disableAnimations: fully visible on the first frame',
      (t) async {
    await _pump(t, reduce: true);
    AppToast.info(_ctx, 'بلا حركة');
    await t.pump();
    final op = t.widget<Opacity>(find
        .ancestor(of: find.text('بلا حركة'), matching: find.byType(Opacity))
        .first);
    expect(op.opacity, 1.0);
  });

  testWidgets('undo toast lasts 8 s, pauses while touched, reports the reason',
      (t) async {
    await _pump(t);
    final reasons = <ToastClose>[];
    var undone = 0;
    AppToast.undo(_ctx, 'تم الحذف',
        onUndo: () => undone++, onClosed: reasons.add);
    await _settle(t);
    await t.pump(const Duration(seconds: 7));
    expect(find.text('تم الحذف'), findsOneWidget, reason: 'still there at 7 s');

    // Touch and hold: the countdown pauses well past the 8 s mark.
    final g = await t.startGesture(t.getCenter(find.text('تم الحذف')));
    await t.pump(const Duration(seconds: 10));
    expect(find.text('تم الحذف'), findsOneWidget, reason: 'paused while held');
    await g.cancel();
    await t.pump(const Duration(seconds: 2));
    await _settle(t); // exit animation starts on the next frame
    expect(find.text('تم الحذف'), findsNothing);
    expect(reasons, [ToastClose.timeout]);
    expect(undone, 0);

    AppToast.undo(_ctx, 'حذف آخر',
        onUndo: () => undone++, onClosed: reasons.add);
    await _settle(t);
    await t.tap(find.text('تراجع'));
    await _settle(t);
    expect(undone, 1);
    expect(reasons.last, ToastClose.action);
  });

  testWidgets('a replaced undo toast still reports so the caller can commit',
      (t) async {
    await _pump(t);
    final reasons = <ToastClose>[];
    AppToast.undo(_ctx, 'أول', onUndo: () {}, onClosed: reasons.add);
    await _settle(t);
    AppToast.info(_ctx, 'بديل');
    await _settle(t);
    expect(reasons, [ToastClose.replaced]);
  });

  testWidgets('failure toast: retry for a network failure, copy for unknown',
      (t) async {
    await _pump(t);
    var retried = 0;
    AppToast.failure(_ctx, const NetworkFailure(), onRetry: () => retried++);
    await _settle(t);
    expect(find.text(tr('err.retry')), findsOneWidget);
    await t.tap(find.text(tr('err.retry')));
    await _settle(t);
    expect(retried, 1);

    AppToast.failure(_ctx, const UnknownFailure('AB12CD'));
    await _settle(t);
    // Round C 4.5 (S1): the toast is one short sentence; the request id is never in it.
    expect(find.textContaining('AB12CD'), findsNothing);
    expect(find.text(tr('err.details')), findsOneWidget);
  });

  testWidgets(
      'retryable failure with an id: Retry AND details, details opens the sheet',
      (t) async {
    await _pump(t);
    t.view.physicalSize = const Size(320, 800);
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    var retried = 0;
    AppToast.failure(
        _ctx, const NetworkFailure('', 'feedfacefeedfacefeedfacefeedface'),
        onRetry: () => retried++);
    await _settle(t);
    expect(t.takeException(), isNull, reason: 'no overflow at 320 dp / 1.3x');
    expect(find.text(tr('err.retry')), findsOneWidget);
    expect(find.text(tr('err.details')), findsOneWidget);
    for (final l in [tr('err.retry'), tr('err.details')]) {
      final r = t.getRect(
          find.ancestor(of: find.text(l), matching: find.byType(TextButton)));
      expect(r.height, greaterThanOrEqualTo(44));
      expect(r.width, greaterThanOrEqualTo(48));
      expect(r.right, lessThanOrEqualTo(320));
    }
    // Same direction as the text: Retry (primary) comes first, details after it, no overlap.
    final ra = t.getRect(find.widgetWithText(TextButton, tr('err.retry')));
    final rb = t.getRect(find.widgetWithText(TextButton, tr('err.details')));
    expect(ra.overlaps(rb), isFalse);
    expect(ra.left,
        lessThan(rb.left)); // test app is LTR; in RTL the order mirrors
    await t.tap(find.text(tr('err.details')));
    await t.pumpAndSettle();
    expect(retried, 0);
    expect(find.text('feedfacefeedfacefeedfacefeedface'), findsOneWidget);
  });

  testWidgets(
      'details sheet shows the id, copies it, no WhatsApp without a number',
      (t) async {
    await _pump(t);
    AppToast.supportNumber = null;
    AppToast.failure(_ctx, const UnknownFailure('AB12CD34EF'));
    await _settle(t);
    await t.tap(find.text(tr('err.details')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('error-reference')), findsOneWidget);
    expect(find.text('AB12CD34EF'), findsOneWidget);
    expect(find.text('انسخ الرقم'), findsOneWidget);
    expect(find.text('أرسل إلى الدعم'), findsNothing);
  });

  testWidgets('details sheet offers WhatsApp when the support number is known',
      (t) async {
    await _pump(t);
    AppToast.supportNumber = () => '249912345678';
    addTearDown(() => AppToast.supportNumber = null);
    AppToast.failure(_ctx, const UnknownFailure('ZZ99'));
    await _settle(t);
    await t.tap(find.text(tr('err.details')));
    await t.pumpAndSettle();
    expect(find.text('أرسل إلى الدعم'), findsOneWidget);
  });

  test('joinFinalPeriod keeps the last word and the full stop together', () {
    const wj = '\u2060';
    expect(joinFinalPeriod('تعذّر إكمال العملية. أعد المحاولة بعد قليل.'),
        'تعذّر إكمال العملية. أعد المحاولة بعد قليل$wj.');
    expect(joinFinalPeriod('تم الحفظ'), 'تم الحفظ');
    expect(joinFinalPeriod('.'), '.');
    final once = joinFinalPeriod('جملة.');
    expect(joinFinalPeriod(once), once, reason: 'idempotent');
  });

  testWidgets('the toast text carries the word joiner before the final period',
      (t) async {
    await _pump(t);
    AppToast.error(_ctx, 'حدثت مشكلة في الخادم. أعد المحاولة بعد قليل.');
    await _settle(t);
    expect(find.text('حدثت مشكلة في الخادم. أعد المحاولة بعد قليل\u2060.'),
        findsOneWidget);
  });
}
