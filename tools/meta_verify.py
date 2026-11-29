"""Meta-verification: proves each checker can fail.
Usage: copy app/web/api trees into DIR/{app,web,api} (api needs vendor/), then python3 tools/meta_verify.py DIR
Injects one violation per rule, expects a non-zero exit, restores the file, then expects exit 0 on the clean copy."""
import subprocess, shutil, pathlib, sys, os
S = pathlib.Path(sys.argv[1])
APP, WEB, API = S/'app', S/'web', S/'api'
def run(cmd, cwd):
    r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, shell=True)
    return r.returncode, (r.stdout + r.stderr)
VERIFY = f'bash tools/verify_ui.sh . ../web/src ../api'
LINT = 'python3 tools/lint_copy.py'
CONTRAST = 'python3 scripts/check_contrast.py'
ORDER = f'php {API}/tests/order_logic_check.php'
def append(path, text):
    old = path.read_text()
    path.write_text(old + text)
    return lambda: path.write_text(old)
def replace(path, a, b):
    old = path.read_text()
    assert a in old, (path, a)
    path.write_text(old.replace(a, b, 1))
    return lambda: path.write_text(old)

dart = next((APP/'lib/features/cart').glob('cart_screen.dart'))
css = WEB/'src/pages/store/OffersPage.module.css'
ar_js = WEB/'src/content/ar.js'
cases = [
 ('old teal hex in web CSS',            VERIFY, APP, lambda: append(css, '\n.x{color:#0A7B83}\n')),
 ('teal token name in web CSS',         VERIFY, APP, lambda: append(css, '\n.x{color:var(--v2-teal500)}\n')),
 ('BackdropFilter in Dart',             VERIFY, APP, lambda: append(dart, '\nfinal _b = BackdropFilter;\n')),
 ('LinearGradient outside gradients.dart', VERIFY, APP, lambda: append(dart, '\nconst _g = LinearGradient(colors: []);\n')),
 ('Colors.red in Dart',                 VERIFY, APP, lambda: append(dart, '\nconst _c = Colors.red;\n')),
 ('Material NavigationBar(',            VERIFY, APP, lambda: append(dart, '\nfinal _n = NavigationBar(destinations: []);\n')),
 ('childAspectRatio',                   VERIFY, APP, lambda: append(dart, '\nconst _a = SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 0.7);\n')),
 ('physical margin-left in web CSS',    VERIFY, APP, lambda: append(css, '\n.x{margin-left:8px}\n')),
 ('web CSS box-shadow',                 VERIFY, APP, lambda: append(css, '\n.x{box-shadow:0 2px 8px #000}\n')),
 ('emoji in a Dart string',             VERIFY, APP, lambda: append(dart, "\nconst _e = 'تم ✅';\n")),
 ('raw price Text',                     VERIFY, APP, lambda: append(dart, "\nfinal _t = Text('${1} ج.س');\n")),
 ('raw order number Text', VERIFY, APP, lambda: append(dart, '\nfinal _o = Text(order.orderNumber);\n')),
 ('space before ؟',                     LINT, APP, lambda: append(dart, "\nconst _q = 'هل تريد المتابعة ؟';\n")),
 ('dialect word',                       LINT, APP, lambda: append(dart, "\nconst _d = 'عايز تكمل';\n")),
 ('glossary: حجز السعر',                LINT, APP, lambda: append(dart, "\nconst _g2 = 'مدة حجز السعر';\n")),
 ('exclamation mark',                   LINT, APP, lambda: append(dart, "\nconst _x = 'تم الطلب!';\n")),
 ('Arabic-Indic digits',                LINT, APP, lambda: append(dart, "\nconst _n = 'لديك ٣ طلبات';\n")),
 ('contrast: primary too light',        CONTRAST, APP, lambda: replace(APP/'tokens/tokens.json', '"navy600": "#17356F"', '"navy600": "#7EA0E6"')),
 ('illegal order transition',           ORDER, APP, lambda: replace(API/'app/Services/OrderStateMachine.php', 'Wex::ORDER_STATUS_COMPLETED => [], // Terminal state', 'Wex::ORDER_STATUS_COMPLETED => [Wex::ORDER_STATUS_PENDING_PAYMENT],')),
]
bad = 0
for name, cmd, cwd, inject in cases:
    undo = inject()
    code, out = run(cmd, cwd)
    undo()
    ok = code != 0
    print(('FAILS AS EXPECTED  ' if ok else 'NOT CAUGHT !!!     ') + name)
    if not ok: bad += 1
code, out = run(VERIFY, APP); print('clean verify_ui exit', code)
code, out = run(LINT, APP); print('clean lint_copy exit', code)
code, out = run(CONTRAST, APP); print('clean contrast exit', code)
code, out = run(ORDER, APP); print('clean order logic exit', code)
print('UNCAUGHT:', bad)
