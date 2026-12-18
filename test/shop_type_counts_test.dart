import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/data/models/shop.dart';

void main() {
  test('home uses the configured shop counts without any product calls',
      () async {
    const counts = {'laptop': 0, 'phone': 7, 'accessory': 2};
    final shop =
        Shop.fromJson({'type_counts': counts}).withConfig(lockHours: 3);
    var reads = 0;
    final container = ProviderContainer(overrides: [
      shopProvider.overrideWith((ref) async => shop),
      productRepositoryProvider.overrideWith((ref) {
        reads++;
        throw StateError('unexpected product lookup');
      }),
    ]);
    addTearDown(container.dispose);
    expect(await container.read(categoryCountsProvider.future), counts);
    expect(reads, 0);
  });

  test('older and malformed shop snapshots allow legacy tile lookup', () {
    expect(Shop.fromJson({}).typeCounts, isNull);
    expect(
        Shop.fromJson({
          'type_counts': {'phone': 7}
        }).typeCounts,
        isNull);
    expect(
        Shop.fromJson({
          'type_counts': {'phone': -1, 'accessory': 0, 'laptop': 2}
        }).typeCounts,
        isNull);
  });
}
