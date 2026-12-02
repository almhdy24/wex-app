import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/user.dart';
import 'package:wex_app/features/account/presentation/developer_credit.dart';
import 'package:wex_app/features/policies/data/policy_repository.dart';
import 'package:wex_app/features/policies/domain/policy_document.dart';
import 'package:wex_app/features/policies/presentation/policy_screen.dart';

import '../../support/harness.dart';

const _body = '''## القسم الأول
فقرة أولى سطر أول
سطر ثانٍ

- بند أول
- بند ثانٍ

### سؤال؟
جواب السؤال

{{delete_account_form}}''';

Map<String, Object?> _data(
        {String body = _body,
        String title = 'الشروط',
        String etag = '"e1"',
        String lang = 'ar'}) =>
    {
      'slug': 'terms',
      'title': title,
      'body': body,
      'effective_date': '2026-11-01',
      'updated_at': '2026-11-29 10:00:00',
      'etag': etag,
      'lang': lang,
    };

ResponseBody _ok(Map<String, Object?> d) =>
    ScriptedAdapter.json(200, {'success': true, 'message': '', 'data': d});

ResponseBody _offline(RequestOptions o) => throw DioException(
    requestOptions: o, type: DioExceptionType.connectionError);

ResponseBody _notFound() =>
    ScriptedAdapter.json(404, {'success': false, 'message': 'x'});

ApiClient _client(ScriptedAdapter a) => ApiClient(
    dio: Dio(BaseOptions(
        baseUrl: 'https://example.test/api/v1', validateStatus: (_) => true))
      ..httpClientAdapter = a,
    retryBackoff: const []);

const _user = User(
    id: 1,
    name: 'منى',
    email: 'm@example.com',
    role: 'customer',
    googleLinked: false);

List<Override> _overrides(ScriptedAdapter a,
        {MemoryKeyValueStore? store,
        bool signedIn = false,
        List<String>? opened}) =>
    [
      serverTimeApiProvider.overrideWithValue(_client(a)),
      keyValueStoreProvider.overrideWithValue(store ?? MemoryKeyValueStore()),
      externalLinkOpenerProvider.overrideWithValue((u) async => opened?.add(u)),
      authControllerProvider.overrideWith((ref) => FakeAuth(
          AuthState(bootstrapped: true, user: signedIn ? _user : null))),
    ];

Future<void> _pump(WidgetTester t, ScriptedAdapter a,
    {MemoryKeyValueStore? store,
    bool signedIn = false,
    List<String>? opened,
    String slug = 'terms',
    List<RouteBase> routes = const []}) async {
  await pumpScreen(t, PolicyScreen(slug: slug),
      overrides:
          _overrides(a, store: store, signedIn: signedIn, opened: opened),
      routes: routes);
  await t.pumpAndSettle();
}

String _key(String lang) => PolicyRepository.cacheKey('terms', lang);

void main() {
  group('body parser', () {
    test('headings, sub-headings, lists, paragraphs, line breaks', () {
      final b = parsePolicyBody(_body);
      expect((b[0] as PolicyHeading).text, 'القسم الأول');
      expect(
          (b[1] as PolicyParagraph).lines, ['فقرة أولى سطر أول', 'سطر ثانٍ']);
      expect((b[1] as PolicyParagraph).text, 'فقرة أولى سطر أول\nسطر ثانٍ');
      expect((b[2] as PolicyList).items, ['بند أول', 'بند ثانٍ']);
      expect((b[3] as PolicySubheading).text, 'سؤال؟');
      expect((b[4] as PolicyParagraph).text, 'جواب السؤال');
      expect(b[5], isA<PolicyDeleteForm>());
      expect(b.length, 6);
    });

    test('blank lines split paragraphs; a token inside a sentence is text', () {
      final b = parsePolicyBody('أ\n\nب\r\n\r\nنص {{delete_account_form}} نص');
      expect(b.map((e) => e.runtimeType),
          [PolicyParagraph, PolicyParagraph, PolicyParagraph]);
      expect(
          (b[2] as PolicyParagraph).text, contains('{{delete_account_form}}'));
    });

    test('a list right after a paragraph line, and back, without a blank', () {
      final b = parsePolicyBody('مقدمة\n- أ\n- ب\nخاتمة');
      expect(b.map((e) => e.runtimeType),
          [PolicyParagraph, PolicyList, PolicyParagraph]);
    });
  });

  group('repository', () {
    test('200 is cached with its etag; the next request sends If-None-Match',
        () async {
      final store = MemoryKeyValueStore();
      final a = ScriptedAdapter((o, i) async =>
          i == 1 ? _ok(_data()) : ResponseBody.fromString('', 304));
      final repo = PolicyRepository(_client(a), store);
      expect(await repo.fetch('terms', 'ar'), isA<PolicyFresh>());
      expect(a.requests.first.queryParameters['lang'], 'ar');
      expect(a.requests.first.headers.containsKey('If-None-Match'), isFalse);
      final have = await repo.cached('terms', 'ar');
      expect(have?.etag, '"e1"');
      expect(
          await repo.fetch('terms', 'ar', have: have), isA<PolicyUnchanged>());
      expect(a.requests.last.headers['If-None-Match'], '"e1"');
      expect((await repo.cached('terms', 'ar'))?.title, 'الشروط');
    });

    test('404 is gone and forgets the cache of both languages', () async {
      final store = MemoryKeyValueStore({
        _key('ar'): PolicyDocument.fromJson(_data()).encode(),
        _key('en'): PolicyDocument.fromJson(_data(lang: 'en')).encode(),
      });
      final a = ScriptedAdapter((o, i) async => _notFound());
      final r = await PolicyRepository(_client(a), store).fetch('terms', 'ar');
      expect(r, isA<PolicyGone>());
      expect(store.data, isEmpty);
    });

    test('overrides: slugs, or null when the list cannot be read', () async {
      final ok = ScriptedAdapter((o, i) async => ScriptedAdapter.json(200, {
            'success': true,
            'message': '',
            'data': [
              {'slug': 'terms', 'title': 'x', 'updated_at': 'y'},
              {'slug': 'faq', 'title': 'x', 'updated_at': 'y'},
            ]
          }));
      expect(
          await PolicyRepository(_client(ok), MemoryKeyValueStore())
              .activeSlugs(),
          {'terms', 'faq'});
      expect(ok.requests.single.path, '/pages/overrides');
      final down = ScriptedAdapter((o, i) async => _offline(o));
      expect(
          await PolicyRepository(_client(down), MemoryKeyValueStore())
              .activeSlugs(),
          isNull);
    });
  });

  group('screen', () {
    testWidgets('200: renders the page, dates, and keeps a copy', (t) async {
      final store = MemoryKeyValueStore();
      final a = ScriptedAdapter((o, i) async => _ok(_data()));
      await _pump(t, a, store: store);
      expect(find.text('الشروط'), findsOneWidget);
      expect(find.text('القسم الأول'), findsOneWidget);
      expect(find.text('فقرة أولى سطر أول\nسطر ثانٍ'), findsOneWidget);
      expect(find.text('بند أول'), findsOneWidget);
      expect(find.textContaining('آخر تحديث'), findsOneWidget);
      expect(find.textContaining('ساري من'), findsOneWidget);
      expect(find.byKey(const ValueKey('page-cached')), findsNothing);
      expect(store.data.containsKey(_key('ar')), isTrue);
      expect(find.byType(SelectionArea), findsOneWidget);
    });

    testWidgets('a saved copy shows at once and is revalidated (304: no note)',
        (t) async {
      final store = MemoryKeyValueStore({
        _key('ar'): PolicyDocument.fromJson(_data(title: 'نسخة قديمة')).encode()
      });
      final a =
          ScriptedAdapter((o, i) async => ResponseBody.fromString('', 304));
      await _pump(t, a, store: store);
      expect(find.text('نسخة قديمة'), findsOneWidget);
      expect(a.requests.first.headers['If-None-Match'], '"e1"');
      expect(find.byKey(const ValueKey('page-cached')), findsNothing);
    });

    testWidgets('network down: the saved copy with the "saved copy" note',
        (t) async {
      final store = MemoryKeyValueStore(
          {_key('ar'): PolicyDocument.fromJson(_data()).encode()});
      final a = ScriptedAdapter((o, i) async => _offline(o));
      await _pump(t, a, store: store);
      expect(find.text('القسم الأول'), findsOneWidget);
      expect(find.text('نسخة محفوظة'), findsOneWidget);
    });

    testWidgets('404: only the unavailable message and back; cache forgotten',
        (t) async {
      final store = MemoryKeyValueStore(
          {_key('ar'): PolicyDocument.fromJson(_data()).encode()});
      final a = ScriptedAdapter((o, i) async => _notFound());
      await _pump(t, a, store: store);
      expect(find.text('الصفحة غير متاحة حاليًا'), findsOneWidget);
      expect(find.text('رجوع'), findsWidgets);
      expect(find.text('القسم الأول'), findsNothing);
      expect(find.text('نسخة محفوظة'), findsNothing);
      expect(find.text('أعد المحاولة'), findsNothing);
      expect(store.data, isEmpty);
    });

    testWidgets('no copy and offline: generic error; retry loads the page',
        (t) async {
      var online = false;
      final a =
          ScriptedAdapter((o, i) async => online ? _ok(_data()) : _offline(o));
      await _pump(t, a);
      expect(find.text('أعد المحاولة'), findsOneWidget);
      expect(find.byKey(const ValueKey('policy-body')), findsNothing);
      online = true;
      await t.tap(find.text('أعد المحاولة'));
      await t.pumpAndSettle();
      expect(find.text('القسم الأول'), findsOneWidget);
    });

    testWidgets('the language toggle shows only when English comes back as en',
        (t) async {
      final a = ScriptedAdapter((o, i) async =>
          o.queryParameters['lang'] == 'en'
              ? _ok(_data(title: 'Terms', body: '## One\nText', lang: 'en'))
              : _ok(_data()));
      await _pump(t, a);
      expect(find.text('English'), findsOneWidget);
      await t.tap(find.text('English'));
      await t.pumpAndSettle();
      expect(find.text('One'), findsOneWidget);
      expect(find.text('Terms'), findsOneWidget);
      await t.tap(find.text('العربية'));
      await t.pumpAndSettle();
      expect(find.text('القسم الأول'), findsOneWidget);
    });

    testWidgets('English request served as Arabic: no toggle', (t) async {
      final a = ScriptedAdapter((o, i) async => _ok(_data(lang: 'ar')));
      await _pump(t, a);
      expect(find.text('القسم الأول'), findsOneWidget);
      expect(find.text('English'), findsNothing);
      expect(a.requests.any((r) => r.queryParameters['lang'] == 'en'), isTrue);
    });

    testWidgets('guest: the delete button opens the web request page',
        (t) async {
      final opened = <String>[];
      final a = ScriptedAdapter((o, i) async => _ok(_data()));
      await _pump(t, a, opened: opened);
      await t.ensureVisible(find.text('حذف حسابي'));
      await t.tap(find.text('حذف حسابي'));
      await t.pump();
      expect(opened, ['https://wex-technology.com/delete-account/request']);
    });

    testWidgets('signed in: the delete button opens /account/delete',
        (t) async {
      final opened = <String>[];
      final a = ScriptedAdapter((o, i) async => _ok(_data()));
      await _pump(t, a, signedIn: true, opened: opened, routes: [
        GoRoute(
            path: '/account/delete',
            builder: (c, s) => const Scaffold(body: Text('route:delete')))
      ]);
      await t.ensureVisible(find.text('حذف حسابي'));
      await t.tap(find.text('حذف حسابي'));
      await t.pumpAndSettle();
      expect(find.text('route:delete'), findsOneWidget);
      expect(opened, isEmpty);
    });

    testWidgets('faq: ### questions are expandable tiles', (t) async {
      final a = ScriptedAdapter((o, i) async => _ok(
          _data(body: '### كيف أطلب؟\nمن التطبيق\n\n### متى يصل؟\nخلال أيام')));
      await _pump(t, a, slug: 'faq');
      expect(find.byType(ExpansionTile), findsNWidgets(2));
      expect(find.text('من التطبيق'), findsNothing);
      await t.tap(find.text('كيف أطلب؟'));
      await t.pumpAndSettle();
      expect(find.text('من التطبيق'), findsOneWidget);
    });
  });
}
