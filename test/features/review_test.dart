import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/features/review/domain/review_prompt.dart';

void main() {
  final now = DateTime.utc(2026, 12, 1);

  group('review prompt policy', () {
    test('only after a delivered order', () {
      expect(
          shouldAskForReview(
              orderDelivered: false, hasStoreLink: true, now: now),
          isFalse);
      expect(
          shouldAskForReview(
              orderDelivered: true, hasStoreLink: true, now: now),
          isTrue);
    });

    test('never without a store link to send the customer to', () {
      expect(
          shouldAskForReview(
              orderDelivered: true, hasStoreLink: false, now: now),
          isFalse);
    });

    test('once per 90 days', () {
      bool ask(int daysAgo) => shouldAskForReview(
          orderDelivered: true,
          hasStoreLink: true,
          now: now,
          lastPromptedAt: now.subtract(Duration(days: daysAgo)));
      expect(ask(1), isFalse);
      expect(ask(89), isFalse);
      expect(ask(90), isTrue);
      expect(ask(400), isTrue);
    });
  });

  test('prompt time is remembered on the device', () async {
    final store = ReviewPromptStore(MemoryKeyValueStore());
    expect(await store.lastPromptedAt(), isNull);
    await store.markPrompted(now);
    expect(await store.lastPromptedAt(), now);
  });

  test('a corrupt record counts as never prompted', () async {
    final kv = MemoryKeyValueStore({LocalKeys.reviewPrompt: 'not json'});
    expect(await ReviewPromptStore(kv).lastPromptedAt(), isNull);
  });

  test('review link: https or market only, config first', () {
    expect(reviewLink(configUrl: '', buildUrl: ''), isNull);
    expect(reviewLink(configUrl: 'javascript:x', buildUrl: ''), isNull);
    expect(
        reviewLink(
            configUrl: 'https://play.google.com/store/apps/details?id=a',
            buildUrl: 'https://other.example'),
        'https://play.google.com/store/apps/details?id=a');
    expect(reviewLink(configUrl: '', buildUrl: 'market://details?id=a'),
        'market://details?id=a');
  });
}
