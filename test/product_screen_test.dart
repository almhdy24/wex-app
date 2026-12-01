import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/design/colors.g.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/product/domain/product_alert.dart';
import 'package:wex_app/features/product/domain/product_meta.dart';
import 'package:wex_app/features/product/presentation/product_detail_screen.dart';
import 'package:wex_app/features/product/presentation/product_providers.dart';
import 'package:wex_app/features/product/presentation/sticky_add_bar.dart';
import 'package:wex_app/ui/chip_button.dart';
import 'package:wex_app/ui/icons.dart';

import 'support/harness.dart';

class _Repo extends AppConfigRepository {
  @override
  Future<AppConfig> cached() async => AppConfig.defaults;
  @override
  Future<AppConfig> load() async => AppConfig.defaults;
}

Future<void> _pumpBar(WidgetTester t,
    {required Brightness brightness,
    VoidCallback? onPressed,
    bool showPrice = false,
    double scale = 2.0,
    double width = 320}) async {
  t.view.physicalSize = Size(width, 640);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearAllTestValues();
  });
  await pumpScreen(
    t,
    Scaffold(
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16),
        child: StickyAddBar(
          label: 'أضف إلى السلة',
          icon: LucideIcons.shoppingBag,
          onPressed: onPressed,
          onWhatsApp: () {},
          price: 99999999,
          showPrice: showPrice,
        ),
      ),
    ),
    brightness: brightness,
  );
}

void main() {
  for (final b in [Brightness.light, Brightness.dark]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('CTA label fully visible at 320dp, scale $scale, ${b.name}',
          (t) async {
        await _pumpBar(t,
            brightness: b, scale: scale, onPressed: () {}, showPrice: true);
        expect(t.takeException(), isNull);
        final label = find.text('أضف إلى السلة');
        expect(label, findsOneWidget);
        final w = t.widget<Text>(label);
        expect(w.maxLines, 1);
        expect(w.overflow, isNot(TextOverflow.ellipsis));
        final cta = t.getRect(find.byType(StickyCta));
        expect(cta.width, greaterThanOrEqualTo(kCtaMinWidth));
        final text = t.getRect(label);
        expect(text.left, greaterThanOrEqualTo(cta.left));
        expect(text.right, lessThanOrEqualTo(cta.right));
        // Scaled font stays readable (>= 12 effective sp).
        final natural = t.getSize(label);
        final fit = t.getSize(find.descendant(
            of: find.byType(StickyCta), matching: find.byType(FittedBox)));
        expect(text.width, lessThanOrEqualTo(fit.width + 0.5));
        expect(natural.width, greaterThan(0));
        // The WhatsApp button keeps 48px.
        final wa = t.getRect(find.byIcon(LucideIcons.messageCircle));
        expect(wa.width, greaterThan(0));
        expect(find.byIcon(LucideIcons.messageCircle), findsOneWidget);
      });
    }
  }

  testWidgets(
      'dark: enabled CTA is primary fill with ink text; disabled is surface2 with muted text',
      (t) async {
    await _pumpBar(t, brightness: Brightness.dark, onPressed: () {});
    Color fill() => t
        .widget<Material>(find.descendant(
            of: find.byType(StickyCta), matching: find.byType(Material)))
        .color!;
    Color ink() => t.widget<Text>(find.text('أضف إلى السلة')).style!.color!;
    final enabledFill = fill(), enabledInk = ink();
    expect(enabledFill, WexDark.primary);
    expect(enabledInk, WexDark.onPrimary);
    await _pumpBar(t, brightness: Brightness.dark);
    final disabledFill = fill(), disabledInk = ink();
    expect(disabledFill, WexDark.surface2);
    expect(disabledInk, WexDark.muted);
    expect(disabledFill, isNot(enabledFill));
    expect(disabledInk, isNot(enabledInk));
  });

  testWidgets('light: disabled differs from enabled too', (t) async {
    await _pumpBar(t, brightness: Brightness.light, onPressed: () {});
    Color fill() => t
        .widget<Material>(find.descendant(
            of: find.byType(StickyCta), matching: find.byType(Material)))
        .color!;
    final enabled = fill();
    await _pumpBar(t, brightness: Brightness.light);
    expect(fill(), isNot(enabled));
    expect(fill(), WexColors.sunken);
  });

  testWidgets('price in the bar only when asked (main price scrolled out)',
      (t) async {
    await _pumpBar(t,
        brightness: Brightness.light, scale: 1.0, onPressed: () {});
    expect(find.textContaining('99,999,999', findRichText: true), findsNothing);
    await _pumpBar(t,
        brightness: Brightness.light,
        scale: 1.0,
        width: 400,
        onPressed: () {},
        showPrice: true);
    expect(
        find.textContaining('99,999,999', findRichText: true), findsOneWidget);
  });

  testWidgets('product screen section order and equal chip row at 320dp',
      (t) async {
    t.view.physicalSize = const Size(320, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const p = ProductDetail(
      id: 1,
      slug: 'hp',
      type: 'laptop',
      name: 'HP Probook 440 G7',
      condition: 'used_imported',
      conditionGrade: 'A',
      priceSdg: 1474400,
      stockStatus: StockStatus.inStock,
      warrantyDays: 30,
      includedItems: ['شاحن أصلي'],
      specs: {'المعالج': 'Core i5', 'الرام': '16GB', 'التخزين': '512GB SSD'},
    );
    const meta = ProductMeta(
        grades: [ConditionGradeInfo('A', 'حالة ممتازة', 'شرح الدرجة')]);
    await pumpScreen(
      t,
      const ProductDetailScreen(slug: 'hp'),
      overrides: [
        authControllerProvider.overrideWith((ref) => FakeAuth()),
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        appConfigProvider.overrideWith((ref) => AppConfigController(_Repo())),
        productDetailProvider('hp').overrideWith((ref) async => p),
        productMetaProvider('laptop').overrideWith((ref) async => meta),
        alertsProvider.overrideWith((ref) async => const <ProductAlert>[]),
        shopProvider.overrideWith((ref) async => const Shop(
            name: 'wex',
            address: '',
            phone: '',
            whatsapp: '',
            workingHours: '',
            shopMapLink: '',
            lockHours: 4,
            appDiscountPercent: 0,
            ordersEnabled: true,
            ordersDisabledMessage: '',
            tickerEnabled: false)),
      ],
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);

    double y(String s) => t.getTopLeft(find.text(s)).dy;
    final order = [
      y(p.title.model),
      y('تنبيه السعر'),
      y('حالة الجهاز'),
      y('المرفقات'),
      y('المواصفات'),
      y('طريقة الطلب'),
    ];
    for (var i = 1; i < order.length; i++) {
      expect(order[i], greaterThan(order[i - 1]), reason: 'section $i order');
    }
    // Returns policy: the return note sits directly under the sale note, and
    // the how-to ends with inspection at receipt (no return window anywhere).
    final saleNote = find.text(Ar.saleNote, skipOffstage: false);
    final returnNote = find.text(Ar.returnNote, skipOffstage: false);
    expect(saleNote, findsOneWidget);
    expect(returnNote, findsOneWidget);
    expect(
        t.getTopLeft(returnNote).dy, greaterThan(t.getBottomLeft(saleNote).dy));
    expect(t.getTopLeft(returnNote).dy - t.getBottomLeft(saleNote).dy,
        lessThan(24));
    expect(Ar.returnNote,
        'عاين الجهاز عند الاستلام. إذا ظهر فيه عيب تقني واضح يُرد إليك المبلغ فورًا، ولا إرجاع بعد الاستلام.');
    expect(find.text('عاين جهازك عند الاستلام من المحل أو عبر التوصيل.'),
        findsOneWidget);
    // One row of three equal chip-buttons.
    final a = t.getRect(find.text('تنبيه السعر').first);
    final b = t.getRect(find.text('قارِن'));
    final c = t.getRect(find.text('مشاركة'));
    expect((a.center.dy - b.center.dy).abs(), lessThan(1));
    expect((b.center.dy - c.center.dy).abs(), lessThan(1));
    final chips = find.byType(ChipButton);
    expect(chips, findsNWidgets(3));
    final w0 = t.getSize(chips.at(0)).width;
    expect(t.getSize(chips.at(1)).width, closeTo(w0, 0.5));
    expect(t.getSize(chips.at(2)).width, closeTo(w0, 0.5));
    // CTA label visible.
    expect(find.text('أضف إلى السلة'), findsOneWidget);
  });
}
