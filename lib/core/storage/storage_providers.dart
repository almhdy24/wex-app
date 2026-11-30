import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'key_value_store.dart';

/// The device store behind wishlist, compare, recent searches, recently viewed.
final keyValueStoreProvider =
    Provider<KeyValueStore>((ref) => const PrefsKeyValueStore());
