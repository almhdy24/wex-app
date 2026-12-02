import '../../../app/env.dart';
import '../../../core/network/app_config.dart';
import 'in_app_update_service.dart';

/// What the app should do about updates right now.
enum UpdateKind {
  none,

  /// Installed version is below min_supported_version: full-screen gate, no dismiss.
  force,

  /// A newer release exists: bottom sheet, dismissible.
  optional,

  /// Play reports a stale (>= 14 days) or high-priority (>= 4) update: same sheet with stronger
  /// wording, shown again for the same version, still dismissible.
  strong,
}

/// How an update is carried out.
enum UpdateRoute { immediate, flexible, store }

class UpdateDecision {
  final UpdateKind kind;
  final UpdateRoute route;

  /// Identifies the offered release (Play version code or the config's latest_version).
  final String targetKey;
  const UpdateDecision(this.kind, this.route, [this.targetKey = '']);
  static const none = UpdateDecision(UpdateKind.none, UpdateRoute.store);
}

/// What was persisted about earlier prompts.
class UpdateMemory {
  final DateTime? snoozedUntil;
  final String? promptedKey;
  const UpdateMemory({this.snoozedUntil, this.promptedKey});
}

const updateSnooze = Duration(days: 3);
const updateStaleDays = 14;
const updateHighPriority = 4;

/// The single update decision. Pure: every input is a parameter.
///  - force: [installed] < [minSupported]. Always wins, ignores snooze, session and [blocked].
///    Immediate flow when Play allows it, otherwise the store.
///  - optional: [latest] > [installed] or Play reports an update. Offered once per release,
///    skipped while snoozed, at most one prompt per app start ([promptedThisSession]) and
///    never while [blocked] (checkout, payment upload).
///  - strong: Play staleness >= 14 days or priority >= 4: offered again for the same release,
///    but the snooze and the one-per-start rule still apply.
UpdateDecision decideUpdate({
  required String installed,
  required String minSupported,
  required String latest,
  required PlayUpdateInfo play,
  required UpdateMemory memory,
  required DateTime now,
  bool promptedThisSession = false,
  bool blocked = false,
}) {
  final playOffers = play.supported && play.available;
  final cfgOffers = compareVersions(installed, latest) < 0;
  final key = playOffers ? 'code-${play.versionCode}' : latest;

  if (compareVersions(installed, minSupported) < 0) {
    final immediate = playOffers && play.immediateAllowed;
    return UpdateDecision(UpdateKind.force,
        immediate ? UpdateRoute.immediate : UpdateRoute.store, key);
  }
  if (!playOffers && !cfgOffers) return UpdateDecision.none;
  if (blocked || promptedThisSession) return UpdateDecision.none;
  final until = memory.snoozedUntil;
  if (until != null && now.isBefore(until)) return UpdateDecision.none;

  final strong = playOffers &&
      (play.stalenessDays >= updateStaleDays ||
          play.priority >= updateHighPriority);
  if (!strong && memory.promptedKey == key) return UpdateDecision.none;

  final flexible = playOffers && play.flexibleAllowed;
  return UpdateDecision(strong ? UpdateKind.strong : UpdateKind.optional,
      flexible ? UpdateRoute.flexible : UpdateRoute.store, key);
}

/// Where the store page is: the server's `store_url`, then the build's `STORE_URL` define,
/// then the Play listing. (The rating prompt does not use the last one.)
String resolveUpdateStoreUrl(String configUrl, String buildUrl) {
  if (configUrl.trim().isNotEmpty) return configUrl.trim();
  if (buildUrl.trim().isNotEmpty) return buildUrl.trim();
  return Env.playListingUrl;
}

/// The prompt is only shown on the home screen: never over checkout, an order page (payment
/// proof upload), login or any pushed screen.
bool updatePromptAllowedAt(String location) => location == '/';
