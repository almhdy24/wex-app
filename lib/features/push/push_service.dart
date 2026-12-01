import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/logging/app_log.dart';
import '../../core/strings.dart';
import '../../data/repositories/push_repository.dart';
import '../../firebase_options.dart';
import '../notifications/notification_router.dart';

/// Background/terminated message handler (must be a top-level function).
@pragma('vm:entry-point')
Future<void> firebaseBgHandler(RemoteMessage message) async {
  // No-op: the system tray shows the notification; tap handling is in the app.
}

/// Native push: Firebase init, token registration, 3 Android channels,
/// foreground display, and deep-link routing via [onOpen].
class PushService {
  final PushRepository repo;
  final void Function(Map<String, dynamic> data)? onOpen;
  final bool Function() isSignedIn;

  /// Told about this device's FCM token (sent with /auth/logout).
  final void Function(String? token)? onToken;
  PushService(this.repo, {this.onOpen, this.isSignedIn = _never, this.onToken});
  static bool _never() => false;

  final _local = FlutterLocalNotificationsPlugin();
  String? _token;

  static const _channels = {
    'payments': Ar.chPayments,
    'orders': Ar.chOrders,
    'offers': Ar.chOffers,
  };

  Future<void> init() async {
    try {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
    } catch (e) {
      AppLog.w('Firebase init skipped', e);
      return;
    }
    FirebaseMessaging.onBackgroundMessage(firebaseBgHandler);

    // Android 13+ runtime permission is NOT requested here: it is asked after the
    // first order or from the notification settings (see requestPermission).

    // Local notification channels (match the backend FcmProvider routing).
    const androidInit = AndroidInitializationSettings('@drawable/ic_stat_wex');
    await _local.initialize(
      const InitializationSettings(android: androidInit),
      onDidReceiveNotificationResponse: (resp) {
        final data = NotificationRouter.decodePayload(resp.payload);
        if (data != null) onOpen?.call(data);
      },
    );
    final androidImpl = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    for (final entry in _channels.entries) {
      await androidImpl?.createNotificationChannel(
        AndroidNotificationChannel(entry.key, entry.value,
            importance: Importance.high),
      );
    }

    // Foreground messages → show a local notification.
    FirebaseMessaging.onMessage.listen(_showForeground);
    // App opened from a notification tap.
    FirebaseMessaging.onMessageOpenedApp
        .listen((m) => onOpen?.call(_stringMap(m.data)));
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) onOpen?.call(_stringMap(initial.data));

    // Register the device token.
    _token = await FirebaseMessaging.instance.getToken();
    onToken?.call(_token);
    if (_token != null && isSignedIn()) {
      try {
        await repo.registerFcmToken(_token!, deviceLabel: 'Android');
      } catch (_) {}
    }
    FirebaseMessaging.instance.onTokenRefresh.listen((t) async {
      _token = t;
      onToken?.call(t);
      if (!isSignedIn()) return;
      try {
        await repo.registerFcmToken(t, deviceLabel: 'Android');
      } catch (_) {}
    });
  }

  Future<void> _showForeground(RemoteMessage m) async {
    final n = m.notification;
    final channel = (m.data['type']?.toString() ?? '');
    final channelId = channel.contains('payment')
        ? 'payments'
        : channel.contains('offer') || channel.contains('announcement')
            ? 'offers'
            : 'orders';
    await _local.show(
      m.hashCode,
      n?.title ?? m.data['title']?.toString() ?? Ar.appName,
      n?.body ?? m.data['body']?.toString() ?? '',
      NotificationDetails(
        android: AndroidNotificationDetails(channelId, _channels[channelId]!,
            importance: Importance.high, priority: Priority.high),
      ),
      payload: NotificationRouter.encodePayload(m.data),
    );
  }

  Map<String, dynamic> _stringMap(Map<String, dynamic> d) =>
      d.map((k, v) => MapEntry(k, v?.toString() ?? ''));

  /// Re-register the current token (call after the user signs in).
  Future<void> registerCurrent() async {
    final t = _token;
    if (t == null) return;
    try {
      await repo.registerFcmToken(t, deviceLabel: 'Android');
    } catch (_) {}
  }

  static const _askedKey = 'wex_push_asked';

  /// True once the system permission dialog has been shown (or the user declined our explanation).
  Future<bool> alreadyAsked() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_askedKey) ??
          false;
    } catch (_) {
      return true;
    }
  }

  Future<void> markAsked() async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_askedKey, true);
    } catch (_) {}
  }

  /// True when the system permission is already granted (nothing to ask).
  Future<bool> permissionGranted() async {
    try {
      final s = await FirebaseMessaging.instance.getNotificationSettings();
      return s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  /// Shows the system permission dialog. Call only after our own explanation.
  Future<bool> requestPermission() async {
    await markAsked();
    try {
      final s = await FirebaseMessaging.instance.requestPermission();
      return s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  Future<void> disable() async {
    if (_token != null) {
      try {
        await repo.unregister(_token!);
      } catch (_) {}
    }
  }
}
