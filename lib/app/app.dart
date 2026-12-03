import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/design/theme.dart';
import '../core/network/data_saver.dart';
import '../core/strings.dart';
import '../features/app_gate/app_gate.dart';
import '../features/app_gate/net_line.dart';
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
    AppToast.supportNumber =
        () => ref.read(appConfigProvider).config.whatsappNumber;
    final mode = ref.watch(themeModeProvider);
    // Instantiate the network monitor so API calls report to it (it never polls while healthy).
    ref.watch(connectivityProvider);
    // Load the saved data-saver choice (it switches the image variant the models hand out).
    ref.watch(dataSaverProvider);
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
          // Edge-to-edge (enforced from Android 15): transparent bars, icons follow the theme;
          // screens pad themselves with SafeArea / AppScaffold.listPadding.
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: dark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarDividerColor: Colors.transparent,
            systemNavigationBarIconBrightness:
                dark ? Brightness.light : Brightness.dark,
            systemNavigationBarContrastEnforced: false,
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SplashOverlay(
              child: AppGate(
                child: SessionGate(
                    child:
                        NetLineHost(child: child ?? const SizedBox.shrink())),
              ),
            ),
          ),
        );
      },
    );
  }
}
