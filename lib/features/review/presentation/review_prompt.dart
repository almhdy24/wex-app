import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/env.dart';
import '../../../app/providers.dart';
import '../../../core/design/typography.dart';
import '../../../core/storage/storage_providers.dart';
import '../../../core/strings.dart';
import '../../../core/utils/launchers.dart';
import '../../../ui/app_sheet.dart';
import '../../../ui/buttons.dart';
import '../domain/review_prompt.dart';

final reviewPromptStoreProvider = Provider<ReviewPromptStore>(
    (ref) => ReviewPromptStore(ref.read(keyValueStoreProvider)));

/// Call when a delivered order is on screen. Shows the rating sheet at most once per 90 days.
/// No `in_app_review` package is installed: the sheet sends the customer to the store page
/// (`store_url` from /app-config, or the STORE_URL build define). Without a link nothing is shown.
Future<void> maybeAskForReview(BuildContext context, WidgetRef ref,
    {DateTime Function()? now}) async {
  final store = ref.read(reviewPromptStoreProvider);
  final link = reviewLink(
      configUrl: ref.read(appConfigProvider).config.storeUrl,
      buildUrl: Env.storeUrl);
  final clock = (now ?? DateTime.now)();
  final ok = shouldAskForReview(
    orderDelivered: true,
    hasStoreLink: link != null,
    now: clock,
    lastPromptedAt: await store.lastPromptedAt(),
  );
  if (!ok || link == null || !context.mounted) return;
  // Recorded when shown: dismissing it also counts, so it never nags.
  await store.markPrompted(clock);
  if (!context.mounted) return;
  await showAppSheet<void>(
    context,
    title: Ar.reviewTitle,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text(Ar.reviewBody, style: WexText.body),
        const SizedBox(height: 16),
        PrimaryButton(Ar.reviewRate, onPressed: () {
          Navigator.of(ctx).pop();
          unawaited(openUrl(link));
        }),
        const SizedBox(height: 8),
        SecondaryButton(Ar.notNow, onPressed: () => Navigator.of(ctx).pop()),
      ]),
    ),
  );
}
