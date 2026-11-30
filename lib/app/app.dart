import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/design/theme.dart';
import '../core/strings.dart';
import '../features/app_gate/app_gate.dart';
import '../features/app_gate/session_gate.dart';
import '../features/wishlist/presentation/wishlist_controller.dart';
import '../ui/app_toast.dart';
import '../ui/splash_overlay.dart';
import 'providers.dart';
import 'router.dart';

class WexApp extends ConsumerWidget {
  WexApp({super.key});
  final _router = appRouter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    AppToast.navigatorKey = rootNavigatorKey;
    final mode = ref.watch(themeModeProvider);
    // Instantiate reachability so API outcomes feed the offline banner from the first call.
    ref.watch(reachabilityProvider);
    // Keep the wishlist alive so the guest list is merged right after sign-in, wherever it happens.
    ref.listen(wishlistProvider, (_, __) {});
    return MaterialApp.router(
      title: Ar.appName,
      debugShowCheckedModeBanner: false,
      theme: buildWexTheme(),
      darkTheme: buildWexTheme(brightness: Brightness.dark),
      themeMode: mode,
      routerConfig: _router,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SplashOverlay(
              child: AppGate(
                child: SessionGate(child: child ?? const SizedBox.shrink()),
              ),
            ),
          ),
        );
      },
    );
  }
}
