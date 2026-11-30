import 'money.dart';

/// One-line spec summary such as "Core i7 · 16GB · 512GB". Every chip is a bidi isolate, so
/// Latin tokens and digits keep their order inside an RTL paragraph; the dots stay between them.
String specSummary(Iterable<String> chips, {int max = 4}) => chips
    .map((c) => c.trim())
    .where((c) => c.isNotEmpty)
    .take(max)
    .map(isolate)
    .join(' · ');
