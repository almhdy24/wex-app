import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/ui/app_toast.dart';

void main() {
  test('short messages are unchanged', () {
    const s = 'تعذّر إكمال العملية. أعد المحاولة بعد قليل.';
    expect(s.length, lessThanOrEqualTo(kToastMaxChars));
    expect(shortenToast(s), s);
  });

  test('a long server message becomes at most 70 chars ending in a period', () {
    const long =
        'تعذّر إكمال العملية الآن بسبب ضغط مؤقت على الخادم. حاول مرة أخرى بعد دقائق قليلة، وإذا استمرت المشكلة تواصل معنا عبر واتساب مع ذكر رقم الطلب.';
    final out = shortenToast(long);
    expect(long.length, greaterThan(kToastMaxChars));
    expect(out.length, lessThanOrEqualTo(kToastMaxChars));
    expect(out, endsWith('.'));
    // Whole first sentence kept.
    expect(out, 'تعذّر إكمال العملية الآن بسبب ضغط مؤقت على الخادم.');
  });

  test('without a sentence end it cuts at a word and adds a period', () {
    final long = List.filled(30, 'كلمة').join(' ');
    final out = shortenToast(long);
    expect(out.length, lessThanOrEqualTo(kToastMaxChars));
    expect(out, endsWith('.'));
    expect(out.contains('كلم.'), isFalse);
  });
}
