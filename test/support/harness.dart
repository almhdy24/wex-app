import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/design/theme.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_exception.dart';

/// Phone-sized viewport with the keyboard up and large text: the worst case for forms.
void useSmallPhoneWithKeyboard(WidgetTester t,
    {double keyboard = 300, double textScale = 1.3}) {
  t.view.physicalSize = const Size(320, 568);
  t.view.devicePixelRatio = 1;
  t.view.viewInsets = FakeViewPadding(bottom: keyboard);
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearAllTestValues();
  });
}

/// Pumps [screen] in an RTL Arabic MaterialApp.router with the Wex theme.
Future<void> pumpScreen(
  WidgetTester t,
  Widget screen, {
  List<Override> overrides = const [],
  Brightness brightness = Brightness.light,
  Map<String, Object> prefs = const {},
  List<RouteBase> routes = const [],
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final router = GoRouter(routes: [
    ...routes,
    GoRoute(path: '/', builder: (c, s) => screen),
    GoRoute(
        path: '/login', builder: (c, s) => const Scaffold(body: Text('login'))),
  ]);
  await t.pumpWidget(ProviderScope(
    overrides: overrides,
    child: MaterialApp.router(
      routerConfig: router,
      theme: buildWexTheme(brightness: brightness),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
    ),
  ));
  await t.pump(const Duration(milliseconds: 50));
}

/// Auth stand-in: no secure storage, scripted OTP results.
class FakeAuth extends StateNotifier<AuthState> implements AuthController {
  FakeAuth([AuthState? s]) : super(s ?? const AuthState(bootstrapped: true));

  /// Thrown by [requestEmailOtp] / [verifyEmailOtp] when set.
  Failure? requestFailure;
  Failure? verifyFailure;
  int requests = 0;
  final verifies = <({String email, String code, String? name})>[];

  @override
  Future<void> requestEmailOtp(String email) async {
    requests++;
    if (requestFailure != null) throw ApiException(requestFailure!);
  }

  @override
  Future<void> verifyEmailOtp(
      {required String email, required String code, String? name}) async {
    verifies.add((email: email, code: code, name: name));
    if (verifyFailure != null) throw ApiException(verifyFailure!);
  }

  /// What [signInWithGoogle] ends with (and [lastGoogleFailure] for [GoogleOutcome.apiFailed]).
  GoogleOutcome googleOutcome = GoogleOutcome.cancelled;

  @override
  Future<GoogleOutcome> signInWithGoogle() async => googleOutcome;

  @override
  Failure? lastGoogleFailure;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Dio adapter that answers from a script and records every request.
class ScriptedAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions o, int n) handler;
  final requests = <RequestOptions>[];
  ScriptedAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    requests.add(options);
    return handler(options, requests.length);
  }

  @override
  void close({bool force = false}) {}

  static ResponseBody json(int status, Object body,
          {Map<String, List<String>> headers = const {}}) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: ['application/json'],
        ...headers,
      });
}
