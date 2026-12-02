import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/env.dart';

void main() {
  const o = 'https://wex-technology.com';
  test('an empty API_BASE_URL (unset CI variable) falls back to production',
      () {
    expect(Env.resolveApiBase('', o), 'https://wex-technology.com/api/v1');
    expect(Env.resolveApiBase('  ', o), 'https://wex-technology.com/api/v1');
  });
  test('malformed values fall back too', () {
    for (final bad in [
      'null',
      r'${{ vars.API_BASE_URL }}',
      '/api/v1',
      'ftp://x'
    ]) {
      expect(Env.resolveApiBase(bad, o), 'https://wex-technology.com/api/v1',
          reason: bad);
    }
  });
  test('a valid override wins, trailing slash trimmed', () {
    expect(Env.resolveApiBase('https://s.test/api/v1/', o),
        'https://s.test/api/v1');
  });
  test('a build with no define uses the production API', () {
    expect(Env.apiBase, 'https://wex-technology.com/api/v1');
  });
}
