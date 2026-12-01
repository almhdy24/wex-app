import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wex_app/app/router.dart';
import 'package:wex_app/features/notifications/go_router_nav.dart';
import 'package:wex_app/features/notifications/notification_navigator.dart';

class _FakeNav implements NotificationNav {
  @override
  String location = '/';
  final pushed = <String>[];
  final _listeners = <VoidCallback>[];

  @override
  void push(String l) {
    pushed.add(l);
    location = l;
    _notify();
  }

  /// A page was popped (login closed).
  void popTo(String l) {
    location = l;
    _notify();
  }

  void _notify() {
    for (final f in [..._listeners]) {
      f();
    }
  }

  @override
  VoidCallback addLocationListener(VoidCallback listener) {
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  int get listeners => _listeners.length;
}

class _Auth {
  bool bootstrapped = true;
  bool signedIn = true;
  AuthSnapshot call() => (bootstrapped: bootstrapped, signedIn: signedIn);
}

const _order = {'type': 'order_created', 'order_number': 'WEX-251201-AB12C'};

void main() {
  late _FakeNav nav;
  late _Auth auth;
  late NotificationNavigator n;
  setUp(() {
    nav = _FakeNav();
    auth = _Auth();
    n = NotificationNavigator(nav: nav, auth: auth.call);
  });

  test('signed in: the order opens', () {
    n.open(_order);
    expect(nav.pushed, ['/orders/WEX-251201-AB12C']);
  });

  test('an admin type, a null payload and an injected route navigate nowhere',
      () {
    n.open({'type': 'admin_new_order', 'order_number': 'WEX-251201-AB12C'});
    n.open(null);
    expect(nav.pushed, isEmpty);
    n.open({'type': 'announcement', 'route': '/admin/orders/X'});
    expect(nav.pushed, ['/notifications']);
  });

  test('cold start: waits for the session, then opens the order (not login)',
      () {
    auth.bootstrapped = false;
    auth.signedIn = false;
    n.open(_order);
    expect(nav.pushed, isEmpty);
    auth.bootstrapped = true;
    auth.signedIn = true; // the stored session was restored
    n.onAuthChanged();
    expect(nav.pushed, ['/orders/WEX-251201-AB12C']);
  });

  test('signed out: login first, the order after sign-in', () {
    auth.signedIn = false;
    n.open(_order);
    expect(nav.pushed, ['/login']);

    // Signing in: the session appears, then the login screens close.
    auth.signedIn = true;
    n.onAuthChanged();
    expect(nav.pushed, ['/login'], reason: 'login is still on screen');
    nav.popTo('/');
    expect(nav.pushed, ['/login', '/orders/WEX-251201-AB12C']);
    expect(nav.listeners, 0, reason: 'no listener is left behind');
  });

  test('signed out: login through the code screen still ends on the order', () {
    auth.signedIn = false;
    n.open(_order);
    nav.push('/verify?email=a%40b.co');
    auth.signedIn = true;
    n.onAuthChanged();
    nav.popTo('/login');
    expect(nav.pushed.last, '/verify?email=a%40b.co');
    nav.popTo('/');
    expect(nav.pushed.last, '/orders/WEX-251201-AB12C');
  });

  test('closing login without signing in drops the destination', () {
    auth.signedIn = false;
    n.open(_order);
    nav.popTo('/');
    expect(nav.listeners, 0);
    // A later, ordinary sign-in must not jump to the old order.
    auth.signedIn = true;
    n.onAuthChanged();
    expect(nav.pushed, ['/login']);
  });

  test('a second tap replaces the first while login is up', () {
    auth.signedIn = false;
    n.open(_order);
    n.open({'type': 'announcement'});
    expect(nav.pushed, ['/login'], reason: 'one login screen only');
    auth.signedIn = true;
    n.onAuthChanged();
    nav.popTo('/');
    expect(nav.pushed.last, '/notifications');
  });

  test('tapping while already on that screen does not stack it again', () {
    nav.location = '/orders/WEX-251201-AB12C';
    n.open(_order);
    expect(nav.pushed, isEmpty);
  });

  testWidgets('real router: logged-out tap shows login, then the order',
      (t) async {
    var signedIn = false;
    final router = buildAppRouter(routes: [
      GoRoute(
          path: '/',
          builder: (c, s) => Scaffold(
                  body: Column(children: [
                const Text('HOME'),
                TextButton(
                    onPressed: () => signedIn = true, child: const Text('ok'))
              ]))),
      GoRoute(
          path: '/login',
          builder: (c, s) => Scaffold(
              body: TextButton(
                  onPressed: () {
                    signedIn = true;
                    c.pop();
                  },
                  child: const Text('LOGIN')))),
      GoRoute(
          path: '/orders/:n',
          builder: (c, s) => Text('ORDER ${s.pathParameters['n']}')),
      GoRoute(path: '/notifications', builder: (c, s) => const Text('LIST')),
    ]);
    await t.pumpWidget(MaterialApp.router(routerConfig: router));
    final nav = NotificationNavigator(
        nav: GoRouterNotificationNav(router),
        auth: () => (bootstrapped: true, signedIn: signedIn));

    nav.open(_order);
    await t.pumpAndSettle();
    expect(find.text('LOGIN'), findsOneWidget);

    await t.tap(find.text('LOGIN')); // signs in, closes the login screen
    nav.onAuthChanged();
    await t.pumpAndSettle();
    expect(find.text('ORDER WEX-251201-AB12C'), findsOneWidget);

    // The admin route can never be reached from a tap.
    nav.open({'type': 'order_created', 'url': '/admin/orders/X'});
    await t.pumpAndSettle();
    // No order number: the list, never the injected /admin path.
    expect(find.text('LIST'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/notifications');
  });
}
