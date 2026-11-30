#!/usr/bin/env bash
# Proves each Round C rule of tools/verify_ui.sh by injecting a violation, expecting the rule
# to fire (non-zero exit + its id), then removing the file. Usage: tools/prove_verify_ui.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$ROOT/lib/features/product"
inject() { # $1=rule $2=file $3=content
  printf '%s\n' "$3" > "$2"
  out="$(bash "$ROOT/tools/verify_ui.sh" 2>&1)"; code=$?
  rm -f "$2"
  if [ "$code" -ne 0 ] && echo "$out" | rg -q "\[$1\]"; then echo "PROVEN  $1 (fails with the injected violation)"; else echo "NOT PROVEN  $1"; FAILED=1; fi
}
FAILED=0
inject money-ellipsis "$ROOT/lib/zz_money_ellipsis.dart" "import 'package:flutter/material.dart';
Widget w(int priceSdg) => Text(formatMoney(priceSdg), maxLines: 1, overflow: TextOverflow.ellipsis);"
inject price-expanded "$ROOT/lib/zz_price_expanded.dart" "import 'package:flutter/material.dart';
Widget w(Widget priceBlock, Widget add) => Row(children: [Expanded(child: priceBlock), add]);"
inject bottom-positioned "$ROOT/lib/zz_bottom_positioned.dart" "import 'package:flutter/material.dart';
Widget w() => Stack(children: [PositionedDirectional(bottom: 16, end: 16, child: Container())]);"
inject gallery-contain "$DIR/zz_gallery_contain.dart" "import 'package:flutter/widgets.dart';
const f = BoxFit.contain;"
inject gallery-photo-fit "$DIR/zz_gallery_fit.dart" "Widget w() => ProductPhoto(
  url: 'x',
  padding: 0,
);"
inject hex8 "$ROOT/lib/zz_hex8.dart" "const c = 0x80123456;"
inject arabic-literal-in-widget "$ROOT/lib/features/home/zz_literal.dart" "import 'package:flutter/material.dart';
Widget w() => const Text('مرحبًا بك');"
# the clean tree must pass again
bash "$ROOT/tools/verify_ui.sh" >/dev/null 2>&1 && echo "CLEAN  tree passes after restore" || { echo "DIRTY  tree fails after restore"; FAILED=1; }
exit $FAILED
