import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/auth/auth_repository.dart';
import 'package:wex_app/core/network/api_client.dart';

import '../support/harness.dart';

void main() {
  Future<Map<String, Object?>> logoutBody(
      {String? refresh, String? push}) async {
    final a = ScriptedAdapter((o, n) async => ScriptedAdapter.json(
        200, {'success': true, 'message': '', 'data': {}}));
    final dio = Dio(BaseOptions(
        baseUrl: 'https://example.test/api/v1', validateStatus: (_) => true))
      ..httpClientAdapter = a;
    await AuthRepository(ApiClient(dio: dio)).logout(refresh, pushToken: push);
    final r = a.requests.single;
    expect(r.path, '/auth/logout');
    return Map<String, Object?>.from(jsonDecode(jsonEncode(r.data)) as Map);
  }

  test('logout sends this device push token', () async {
    expect(await logoutBody(refresh: 'rt', push: 'fcm-1'),
        {'refresh_token': 'rt', 'push_token': 'fcm-1'});
  });

  test('no token known: the field is left out', () async {
    expect(await logoutBody(refresh: 'rt'), {'refresh_token': 'rt'});
    expect(await logoutBody(refresh: 'rt', push: ''), {'refresh_token': 'rt'});
  });
}
