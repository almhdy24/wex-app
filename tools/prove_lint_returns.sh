#!/usr/bin/env bash
# Proves the returns-policy rules of tools/lint_copy.py: each planted contradiction must FAIL (exit 1 and its
# rule id), the approved policy texts must pass, and the real tree must be green. Plants live in a temp dir.
# Usage: tools/prove_lint_returns.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
FAILED=0
plant() { # $1=rule $2=Arabic/English text
  mkdir -p "$TMP/p"; printf "const s = '%s';\n" "$2" > "$TMP/p/zz_plant.dart"
  out="$(python3 "$ROOT/tools/lint_copy.py" --root "$TMP/p" 2>&1)"; code=$?
  rm -rf "$TMP/p"
  if [ "$code" -ne 0 ] && echo "$out" | rg -q "\[$1\]"; then echo "PROVEN  $1  <- $2"; echo "$out" | rg "\[$1\]" | head -1 | sed 's/^/        /'; else echo "NOT PROVEN  $1  <- $2"; FAILED=1; fi
}
passes() {
  mkdir -p "$TMP/ok"; printf "const s = '%s';\n" "$1" > "$TMP/ok/zz_ok.dart"
  python3 "$ROOT/tools/lint_copy.py" --root "$TMP/ok" >/dev/null 2>&1 && echo "PASSES  approved text: ${1:0:50}" || { echo "WRONGLY FAILS  $1"; FAILED=1; }
  rm -rf "$TMP/ok"
}
plant returns-period "يمكنك إرجاع الجهاز خلال 7 أيام من الاستلام."
plant returns-period "استرداد المبلغ خلال 14 يومًا."
plant returns-period "Return within 30 days."
plant returns-after-receipt "نقبل الاستبدال بعد الاستلام."
plant returns-after-receipt "يُرد المبلغ بعد الاستلام عند الطلب."
plant returns-promise "يمكنك الاستبدال متى شئت."
plant returns-promise "ضمان الاسترجاع على كل الأجهزة."
passes "عاين الجهاز عند الاستلام. إذا ظهر فيه عيب تقني واضح يُرد إليك المبلغ فورًا، ولا إرجاع بعد الاستلام."
passes "لا يوجد إرجاع بعد الاستلام. يعاين العميل الجهاز عند الاستلام، فإذا ظهر فيه عيب تقني واضح يمنع الاستخدام العادي ولم يُذكر في صفحة الجهاز، يُرد إليه المبلغ المدفوع فورًا. وفي غير هذه الحالة لا يُقبل الإرجاع ولا الاسترداد بعد الاستلام."
passes "يُرد المبلغ المدفوع كاملًا، بالتحويل إلى الحساب الذي حوّل منه العميل."
python3 "$ROOT/tools/lint_copy.py" --root "$ROOT/lib" >/dev/null 2>&1 && echo "CLEAN  lib passes" || { echo "DIRTY  lib fails"; FAILED=1; }
exit $FAILED
