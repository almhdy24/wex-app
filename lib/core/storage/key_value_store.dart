import 'package:shared_preferences/shared_preferences.dart';

/// Small string store behind every local list (wishlist, recent searches, recently viewed...).
/// Reads never throw: a corrupt or unavailable store behaves like an empty one.
abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

class PrefsKeyValueStore implements KeyValueStore {
  const PrefsKeyValueStore();

  @override
  Future<String?> read(String key) async {
    try {
      return (await SharedPreferences.getInstance()).getString(key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await (await SharedPreferences.getInstance()).setString(key, value);
    } catch (_) {}
  }

  @override
  Future<void> remove(String key) async {
    try {
      await (await SharedPreferences.getInstance()).remove(key);
    } catch (_) {}
  }
}

/// In-memory store for tests and previews.
class MemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> data;
  MemoryKeyValueStore([Map<String, String>? seed]) : data = {...?seed};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> remove(String key) async => data.remove(key);
}

/// Every key that holds account-related data on the device. Sign-out removes
/// [accountKeys]; account deletion additionally removes [deletionExtraKeys].
abstract final class LocalKeys {
  static const wishlistGuest = 'wex_wishlist_guest';
  static const recentSearches = 'wex_recent_searches';
  static const recentlyViewed = 'wex_recently_viewed';
  static const compare = 'wex_compare_ids';
  static const reviewPrompt = 'wex_review_prompt';
  static const cart = 'wex_cart_items';
  static const bannerDismissals = 'wex_banner_dismissals';

  /// Device setting: in-app update snooze and the version already offered.
  static const updatePrompt = 'wex_update_prompt';

  /// Device setting, not account data: it survives sign-out.
  static const dataSaver = 'wex_data_saver';

  static const accountKeys = [
    wishlistGuest,
    recentSearches,
    recentlyViewed,
    compare,
  ];
  static const deletionExtraKeys = [cart, reviewPrompt];
}

Future<void> clearLocalData(KeyValueStore store,
    {bool deletion = false}) async {
  for (final k in [
    ...LocalKeys.accountKeys,
    if (deletion) ...LocalKeys.deletionExtraKeys
  ]) {
    await store.remove(k);
  }
}
