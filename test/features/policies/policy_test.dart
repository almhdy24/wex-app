import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/features/policies/data/policy_repository.dart';
import 'package:wex_app/features/policies/domain/policy_document.dart';
import 'package:wex_app/features/policies/presentation/policy_screen.dart';

import '../../support/harness.dart';

String _json({String body = 'نص الشروط'}) => jsonEncode({
      'schema': 1,
      'version': 'v1',
      'slug': 'terms',
      'title': {'ar': 'شروط الاستخدام', 'en': 'Terms'},
      'intro': {'ar': 'مقدمة', 'en': 'Intro'},
      'sections': [
        {
          'id': 'a',
          'heading': {'ar': 'القسم الأول', 'en': 'One'},
          'blocks': [
            {
              'type': 'p',
              'text': {'ar': body, 'en': 'x'}
            },
            {
              'type': 'p',
              'text': {'ar': 'بلد الخوادم: {{hosting_country}}.', 'en': 'x'}
            },
            {
              'type': 'list',
              'items': [
                {'ar': 'بند أول', 'en': 'x'}
              ]
            },
          ]
        }
      ],
    });

void main() {
  group('policySlugFor', () {
    const o = 'https://wex.example';
    test('paths and own-origin links map to an export slug', () {
      expect(policySlugFor('/terms', origin: o), 'terms');
      expect(policySlugFor('/privacy-policy', origin: o), 'privacy');
      expect(policySlugFor('/returns', origin: o), 'returns');
      expect(
          policySlugFor('https://wex.example/privacy', origin: o), 'privacy');
    });
    test('anything else stays a browser link', () {
      expect(policySlugFor('https://evil.example/terms', origin: o), isNull);
      expect(policySlugFor('//evil.example/terms', origin: o), isNull);
      expect(policySlugFor('/unknown', origin: o), isNull);
      expect(policySlugFor('', origin: o), isNull);
    });
  });

  group('PolicyRepository offline copy', () {
    test('a page opened once opens again with no network', () async {
      final store = MemoryKeyValueStore();
      final urls = <String>[];
      final online = PolicyRepository((u) async {
        urls.add(u);
        return _json();
      }, store, origin: 'https://wex.example');
      expect((await online.load('terms')).title, 'شروط الاستخدام');
      expect(urls, ['https://wex.example/policies/terms.json']);

      final offline = PolicyRepository(
          (u) async => throw Exception('offline'), store,
          origin: 'https://wex.example');
      expect((await offline.load('terms')).title, 'شروط الاستخدام');
    });

    test('never opened and offline: a real failure, no fake page', () async {
      final repo = PolicyRepository(
          (u) async => throw Exception('offline'), MemoryKeyValueStore());
      await expectLater(repo.load('terms'), throwsException);
    });

    test('a corrupt cache is dropped and refetched', () async {
      final store =
          MemoryKeyValueStore({PolicyRepository.cacheKey('terms'): '{oops'});
      final repo = PolicyRepository((u) async => _json(), store);
      expect((await repo.load('terms')).title, 'شروط الاستخدام');
    });

    test('a broken export is rejected and does not overwrite the cache',
        () async {
      final store = MemoryKeyValueStore();
      await PolicyRepository((u) async => _json(), store).load('terms');
      final bad = PolicyRepository((u) async => '{"x":1}', store);
      await expectLater(bad.refresh('terms'), throwsFormatException);
      expect(store.data[PolicyRepository.cacheKey('terms')], _json());
    });
  });

  group('PolicyScreen', () {
    testWidgets('shows the cached copy offline; unresolved tokens are dropped',
        (t) async {
      final store = MemoryKeyValueStore(
          {PolicyRepository.cacheKey('terms'): _json(body: 'نص محفوظ')});
      await pumpScreen(t, const PolicyScreen(slug: 'terms'), overrides: [
        keyValueStoreProvider.overrideWithValue(store),
        policyFetcherProvider
            .overrideWithValue((u) async => throw Exception('offline')),
        shopProvider.overrideWith((ref) => Future<Shop>.error('no shop')),
      ]);
      await t.pumpAndSettle();
      expect(find.text('شروط الاستخدام'), findsOneWidget);
      expect(find.text('نص محفوظ'), findsOneWidget);
      expect(find.text('بند أول'), findsOneWidget);
      expect(find.textContaining('{{'), findsNothing);
      expect(find.textContaining('بلد الخوادم'), findsNothing);
    });

    testWidgets('no copy and offline: error with retry', (t) async {
      await pumpScreen(t, const PolicyScreen(slug: 'terms'), overrides: [
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        policyFetcherProvider
            .overrideWithValue((u) async => throw Exception('offline')),
        shopProvider.overrideWith((ref) => Future<Shop>.error('no shop')),
      ]);
      await t.pumpAndSettle();
      expect(find.textContaining('تعذّر تحميل الصفحة'), findsOneWidget);
      expect(find.byKey(const ValueKey('policy-body')), findsNothing);
    });
  });
}
