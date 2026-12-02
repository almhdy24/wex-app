import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/data/models/cart_quote.dart';
import 'package:wex_app/data/models/order.dart';
import 'package:wex_app/data/models/promotion.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/features/orders/domain/order_timeline.dart';
import 'package:wex_app/features/policies/domain/policy_document.dart';

import 'contract_helper.dart';

/// Cross-surface contract tests (app side) against wex-api/docs/contracts/*.json.
/// Skipped when the sibling repo is missing. Prove a failure with a scratch copy:
///   CONTRACT_DIR=/path/to/changed/contracts flutter test test/contract

/// The part of [path] between two markers (the parser only, not the rest of the file).
String _slice(String path, String from, String to) {
  final s = readSource(path);
  final a = s.indexOf(from);
  final b = s.indexOf(to, a);
  if (a < 0) throw StateError('marker $from not found in $path');
  return s.substring(a, b < 0 ? s.length : b);
}

Map<String, dynamic> _def(Map<String, dynamic> c, String name) =>
    (c['definitions'] as Map<String, dynamic>)[name] as Map<String, dynamic>;

void main() {
  group('promotion', () {
    final src = haveContracts
        ? _slice('lib/data/models/promotion.dart', 'factory Promotion.fromJson',
            '\n}\n')
        : '';

    test('every schema field is read, no read key is missing from the schema',
        () {
      final c = loadContract('promotion');
      final p = checkContract(
          fields: schemaFields(_def(c, 'promotion')),
          source: src,
          allowUnread: const {
            'status':
                'the API only lists active banners; the app does not filter on it',
          });
      expect(p.ok, isTrue, reason: '$p');
    }, skip: contractSkip);

    test('a sample built from the schema parses; enums are all known', () {
      final c = loadContract('promotion');
      final def = _def(c, 'promotion');
      final j = sampleFor(def, c) as Map<String, dynamic>;
      final promo = Promotion.fromJson(j);
      expect(promo.title, j['title']);
      expect(promo.id, j['id']);
      List<String> enumOf(String k) =>
          ((def['properties'] as Map)[k]['enum'] as List).cast<String>();
      expect(enumOf('action_type').toSet(),
          PromoAction.values.map((e) => e.name).toSet());
      expect(enumOf('layout').toSet(),
          PromoLayout.values.map((e) => e.name).toSet());
      expect(enumOf('theme').toSet(),
          PromoTheme.values.map((e) => e.name).toSet());
      for (final a in enumOf('action_type')) {
        expect(Promotion.fromJson({...j, 'action_type': a}).actionType.name, a);
      }
    }, skip: contractSkip);
  });

  group('trust points', () {
    final src = haveContracts
        ? _slice('lib/core/network/app_config.dart',
            'static List<TrustPoint> _trust', 'static String _ver')
        : '';

    test('every schema field is read, no read key is missing', () {
      final c = loadContract('trust-point');
      final p = checkContract(
          fields: schemaFields(_def(c, 'trustPoint')), source: src);
      expect(p.ok, isTrue, reason: '$p');
    }, skip: contractSkip);

    test('a sample parses; an inactive point and an empty list give nothing',
        () {
      final c = loadContract('trust-point');
      final j = sampleFor(_def(c, 'trustPoint'), c) as Map<String, dynamic>;
      final cfg = AppConfig.fromJson({
        'trust_points': [j]
      });
      expect(cfg.trustPoints.single.title, j['title']);
      expect(cfg.trustPoints.single.body, j['sub']);
      expect(cfg.trustPoints.single.target, j['target']);
      expect(
          AppConfig.fromJson({
            'trust_points': [
              {...j, 'active': false}
            ]
          }).trustPoints,
          isEmpty);
      expect(AppConfig.fromJson({'trust_points': []}).trustPoints, isEmpty);
    }, skip: contractSkip);
  });

  group('shop', () {
    final src = haveContracts
        ? _slice('lib/data/models/shop.dart', 'factory Shop.fromJson', '\n}\n')
        : '';
    const notShown = 'served by the API, not shown by the app';

    test('every schema field is read or allowlisted with a reason', () {
      final c = loadContract('shop');
      final p = checkContract(
          fields: schemaFields(c),
          source: src,
          allowUnread: const {
            'footer_text': notShown,
            'social_facebook': notShown,
            'social_instagram': notShown,
            'delivery_notes': notShown,
            'policy_inspection_title': 'policy text comes from /pages',
            'policy_inspection': 'policy text comes from /pages',
            'policy_pickup': 'policy text comes from /pages',
            'policy_return': 'policy text comes from /pages',
            'returns_note': 'policy text comes from /pages',
            'extra_delivery_note': 'policy text comes from /pages',
            'inspection_note': 'policy text comes from /pages',
            'recent_purchases_enabled':
                'the app has no recent-purchases ticker (ticker_enabled alias is read)',
          });
      expect(p.ok, isTrue, reason: '$p');
    }, skip: contractSkip);

    test('a sample built from the schema parses', () {
      final c = loadContract('shop');
      final j = sampleFor(c, c) as Map<String, dynamic>;
      final s = Shop.fromJson({
        ...j,
        'store_hours': {
          '1': {'open': '09:00', 'close': '21:00'}
        }
      });
      expect(s.name, j['name']);
      expect(s.lockHours, j['lock_hours']);
      expect(s.ordersEnabled, true);
      expect(s.tickerEnabled, true);
      expect(s.pricesUpdatedAt, isNotNull);
      expect(s.storeHours, isNotNull);
    }, skip: contractSkip);
  });

  group('pages', () {
    final src = haveContracts
        ? _slice('lib/features/policies/domain/policy_document.dart',
            'factory PolicyDocument.fromJson', 'factory PolicyDocument.decode')
        : '';

    test('every schema field of the page is read, no extra key is read', () {
      final c = loadContract('page');
      final p =
          checkContract(fields: schemaFields(_def(c, 'page')), source: src);
      expect(p.ok, isTrue, reason: '$p');
    }, skip: contractSkip);

    test('a sample parses and round-trips; the list endpoint is not used', () {
      final c = loadContract('page');
      final j = sampleFor(_def(c, 'page'), c) as Map<String, dynamic>;
      final d = PolicyDocument.fromJson(j);
      expect(d.slug, j['slug']);
      expect(d.etag, j['etag']);
      expect(d.lang, j['lang']);
      expect(PolicyDocument.decode(d.encode()).body, j['body']);
      // listItem (GET /pages): the app reads /pages/{slug} and /pages/overrides only.
      final repo =
          readSource('lib/features/policies/data/policy_repository.dart');
      expect(RegExp(r"get\('/pages'").hasMatch(repo), isFalse);
    }, skip: contractSkip);
  });

  group('recent purchases', () {
    test('the app does not consume the ticker; the schema stays anonymous', () {
      final c = loadContract('recent-purchase');
      final fields = schemaFields(_def(c, 'recentPurchase'));
      for (final pii in ['name', 'phone', 'email', 'address', 'order_number']) {
        expect(fields.contains(pii), isFalse, reason: 'PII field $pii');
      }
      final j = sampleFor(_def(c, 'recentPurchase'), c) as Map<String, dynamic>;
      expect(RegExp(r'^عميل( من .+)?$').hasMatch('${j['label']}'), isTrue);
      // Allowlisted: no lib code reads the endpoint, so no field can be unhandled.
      final hits = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) =>
              f.path.endsWith('.dart') &&
              f.readAsStringSync().contains('recent-purchases'))
          .map((f) => f.path)
          .toList();
      expect(hits, isEmpty,
          reason:
              'the app started reading /recent-purchases: add a parser test');
    }, skip: contractSkip);
  });

  group('coupon quote', () {
    final src = haveContracts
        ? _slice('lib/data/models/cart_quote.dart', 'class CouponResult',
            '/// Query key')
        : '';
    const localPriced =
        'cart lines are priced from the local cart; the server totals are used';

    test('every schema field is read or allowlisted, no read key is missing',
        () {
      final c = loadContract('coupon-quote');
      final fields = {
        ...schemaFields(c),
        ...schemaFields(_def(c, 'line')),
        ...schemaFields(_def(c, 'couponValid')),
        ...schemaFields(_def(c, 'couponRejected')),
      };
      final p = checkContract(fields: fields, source: src, allowUnread: const {
        'quantity': localPriced,
        'unit_price_sdg': localPriced,
        'line_total_sdg': localPriced,
        'discount_percent': 'the app shows discount_sdg, not the percent',
        'reason': 'the app shows the Arabic message, not the reason code',
      });
      expect(p.ok, isTrue, reason: '$p');
    }, skip: contractSkip);

    test('samples of every coupon variant parse', () {
      final c = loadContract('coupon-quote');
      final base = sampleFor(c, c) as Map<String, dynamic>;
      final valid = CartQuote.fromJson(base);
      expect(valid.subtotal, base['subtotal_sdg']);
      expect(valid.total, base['total_sdg']);
      expect(valid.deliveryFee, base['delivery_fee_sdg']);
      expect(valid.couponDiscount, base['coupon_discount_sdg']);
      expect(valid.coupon!.valid, isTrue);
      expect(valid.coupon!.discountSdg, greaterThan(0));
      final rej = sampleFor(_def(c, 'couponRejected'), c);
      final r = CartQuote.fromJson({...base, 'coupon': rej});
      expect(r.coupon!.valid, isFalse);
      expect(r.coupon!.message, (rej as Map)['message']);
      expect(CartQuote.fromJson({...base, 'coupon': null}).coupon, isNull);
      final items = base['items'] as List;
      final off = CartQuote.fromJson({
        ...base,
        'items': [
          {...(items.first as Map<String, dynamic>), 'available': false}
        ]
      });
      expect(off.unavailableProductIds, {(items.first as Map)['product_id']});
    }, skip: contractSkip);
  });

  group('order statuses', () {
    test('the app status list equals the contract and no status is unknown',
        () {
      final c = loadContract('order-statuses');
      final statuses = ((_def(c, 'status')['enum']) as List).cast<String>();
      final known = OrderStatus.values.where((s) => s != OrderStatus.unknown);
      expect(known.length, statuses.length,
          reason: 'app enum vs contract status list');
      for (final s in statuses) {
        expect(orderStatusFrom(s), isNot(OrderStatus.unknown), reason: s);
      }
    }, skip: contractSkip);

    test('the single fallback table equals the pinned labels', () {
      final c = loadContract('order-statuses');
      final labels = (c['x-labels'] as Map).cast<String, String>();
      expect(labels.keys.toSet(),
          ((_def(c, 'status')['enum']) as List).cast<String>().toSet());
      for (final e in labels.entries) {
        expect(orderStatusLabel(orderStatusFrom(e.key)), e.value,
            reason: 'fallback for ${e.key}');
        expect(resolveStatusLabel(null, orderStatusFrom(e.key)), e.value);
        expect(resolveStatusLabel('  ', orderStatusFrom(e.key)), e.value);
      }
    }, skip: contractSkip);

    test('the API status_label wins when present; the model keeps it', () {
      final c = loadContract('order-statuses');
      final def = _def(c, 'orderStatus');
      final j = sampleFor(def, c) as Map<String, dynamic>;
      expect(resolveStatusLabel('نص من الخادم', OrderStatus.completed),
          'نص من الخادم');
      expect(schemaFields(def).toSet(), {'status', 'status_label'});
      final src = readSource('lib/data/models/order.dart');
      expect("'status_label'".allMatches(src).length, greaterThanOrEqualTo(2));
      expect(j['status'], isA<String>());
    }, skip: contractSkip);
  });
}
