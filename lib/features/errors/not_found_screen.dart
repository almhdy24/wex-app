import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/design/palette.dart';
import '../../core/logging/app_log.dart';
import '../../core/strings.dart';
import '../../ui/icons.dart';
import '../../ui/states.dart';

/// The router's error page. The user sees a title, one line and a way home; the exception
/// itself goes to the log and the crash reporting hook only, never to the screen.
class NotFoundScreen extends ConsumerStatefulWidget {
  /// Whatever the router raised (a `GoException`, for instance). Never rendered.
  final Object? error;
  const NotFoundScreen({super.key, this.error});

  @override
  ConsumerState<NotFoundScreen> createState() => _NotFoundScreenState();
}

class _NotFoundScreenState extends ConsumerState<NotFoundScreen> {
  @override
  void initState() {
    super.initState();
    final e = widget.error;
    if (e != null) {
      AppLog.w('Router error page', e);
      ref.read(crashReporterProvider).recordError(e, null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.wex.bg,
        body: SafeArea(
          child: EmptyState(
            icon: LucideIcons.compass,
            title: Ar.notFoundPageTitle,
            body: Ar.notFoundPageBody,
            actionLabel: Ar.notFoundPageCta,
            onAction: () => context.go('/'),
          ),
        ),
      );
}
