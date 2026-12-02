import 'dart:io' show Platform;
import 'dart:math';

import 'package:dio/dio.dart';

import '../../app/env.dart';

const kRequestIdHeader = 'X-Request-Id';
const kAppVersionHeader = 'X-App-Version';
const kPlatformHeader = 'X-Platform';

final Random _secure = Random.secure();

/// The ONE source of request references: 32 lowercase hex (16 random bytes), new per call.
String newRequestId([Random? random]) {
  final r = random ?? _secure;
  final b = StringBuffer();
  for (var i = 0; i < 16; i++) {
    b.write(r.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return b.toString();
}

/// `1.3.0+59` when the build number is known, otherwise the plain version; at most 20 chars.
String appVersionHeader(
    {String version = Env.appVersion, String build = Env.appBuild}) {
  final v = build.isEmpty ? version : '$version+$build';
  return v.length > 20 ? v.substring(0, 20) : v;
}

String platformHeader({bool? ios}) =>
    (ios ?? Platform.isIOS) ? 'ios' : 'android';

/// The id the request carried (null when it never went through [RequestMetaInterceptor]).
String? sentRequestId(RequestOptions o) {
  final v = o.headers[kRequestIdHeader];
  return v is String && v.isNotEmpty ? v : null;
}

/// Stamps every attempt (retries included) with a fresh X-Request-Id plus version and platform.
class RequestMetaInterceptor extends Interceptor {
  const RequestMetaInterceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers[kRequestIdHeader] = newRequestId();
    options.headers[kAppVersionHeader] = appVersionHeader();
    options.headers[kPlatformHeader] = platformHeader();
    handler.next(options);
  }
}
