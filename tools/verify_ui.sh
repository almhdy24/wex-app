#!/usr/bin/env bash
# UI rule checker (bash + ripgrep). Prints file:line for every violation, exits non-zero if any.
# Usage: tools/verify_ui.sh [APP_DIR] [WEB_DIR]
#   APP_DIR defaults to this repo (lib/). WEB_DIR (optional) = web/admin source (src/) for CSS/TSX rules.
# Allowlist: tools/verify_allowlist.txt, lines "path-substring|rule|reason".
set -u
ROOT="$(cd "${1:-$(dirname "$0")/..}" && pwd)"
WEB="${2:-}"
API="${3:-}"
ALLOW="$ROOT/tools/verify_allowlist.txt"
FAIL=0
# Old brands: Nile Night (teal/ink/sun) + the earlier indigo set. Hex and rgb() equivalents.
OLD_HEX='0B1F2A|123242|0A7B83|14A0A8|076268|C9E7E9|E4F3F4|F7F6F2|EFEDE6|E6E3DA|5B6670|FFB020|E89A00|9A5B00|FFE3A8|FFF3DB|0F3A44|A7AEB4|3E4EE8|3340D4|6A5CF0|5A54E6|2E3BC4|111833'
OLD_RGB='11, ?31, ?42|10, ?123, ?131|20, ?160, ?168|7, ?98, ?104|51, ?64, ?212|90, ?84, ?230|106, ?92, ?240|62, ?78, ?232'
VIOLET="$OLD_HEX|rgba?\\(($OLD_RGB)"

allowed() { # $1=file $2=rule
  [ -f "$ALLOW" ] || return 1
  while IFS='|' read -r p r _; do
    [ -z "${p// }" ] && continue
    case "$p" in \#*) continue;; esac
    if [[ "$1" == *"$p"* && "$2" == "$r" ]]; then return 0; fi
  done < "$ALLOW"
  return 1
}

# report RULE MESSAGE  (reads "file:line:text" lines from stdin)
report() {
  local rule="$1" msg="$2" n=0
  while IFS= read -r line; do
    f="${line%%:*}"
    if allowed "$f" "$rule"; then continue; fi
    echo "VIOLATION [$rule] $msg -> $line"
    n=$((n+1))
  done
  [ "$n" -gt 0 ] && FAIL=1
  return 0
}

DART_DIRS=("$ROOT/lib")
[ -d "$ROOT/lib" ] || { echo "no lib/ under $ROOT"; exit 2; }
GEN="colors.g.dart"

# a) violet palette (case-insensitive, also 0xFF forms) in app (+web)
report violet "old violet hex" < <(rg -n -i --no-heading -g '!*.g.dart' -g '!*.png' -g '!*.ttf' -e "($VIOLET)" "$ROOT/lib" "$ROOT/tokens" 2>/dev/null)
[ -n "$WEB" ] && report violet "old brand color (web)" < <(rg -n -i --no-heading -g '*.{css,js,jsx,ts,tsx,html,json,svg,webmanifest}' -e "($VIOLET)" "$WEB" "$WEB/../index.html" "$WEB/../public" 2>/dev/null)
[ -n "$API" ] && report violet "old brand color (backend)" < <(rg -n -i --no-heading -g '*.{php,css,html,svg,json}' -e "($VIOLET)" "$API/app" "$API/public" 2>/dev/null)

report teal-token "old teal token name (renamed navy)" < <(rg -n -i --no-heading -g '!*.g.dart' -g '*.{dart,css,js,jsx,ts,tsx,html,json,py,php,md}' -e '(^|[^a-z])teal[-_]?[0-9]{2,3}|--v2-teal|--wex-teal|TagKind\.teal|PromoTheme\.teal' "$ROOT/lib" "$ROOT/tokens" "$ROOT/scripts" ${WEB:+"$WEB"} 2>/dev/null | rg -v 'check_contrast')
# b) Flutter rules
report childaspect "childAspectRatio on a grid (use content-driven heights)" < <(rg -n --no-heading -g '*.dart' 'childAspectRatio' "$ROOT/lib")
report flutter-colors "Colors.* other than Colors.transparent" < <(rg -n -P --no-heading -g '*.dart' '(?<![A-Za-z])Colors\.(?!transparent\b)\w+' "$ROOT/lib")
report flutter-color-literal "Color literal outside $GEN" < <(rg -n -P --no-heading -g '*.dart' -g "!$GEN" '\bColor\(0x|Color\.fromRGBO|Color\.fromARGB' "$ROOT/lib")
report flutter-hex "hex literal outside $GEN" < <(rg -n -P --no-heading -g '*.dart' -g "!$GEN" '(?<![A-Za-z0-9_])#[0-9A-Fa-f]{6}\b|0xFF[0-9A-Fa-f]{6}\b' "$ROOT/lib")
report blur "BackdropFilter / ImageFilter.blur" < <(rg -n --no-heading -g '*.dart' -e 'BackdropFilter|ImageFilter\.blur' "$ROOT/lib")
report nav "Material NavigationBar" < <(rg -n -P --no-heading -g '*.dart' '\bNavigationBar\(' "$ROOT/lib")
report gradient "gradient outside lib/ui/gradients.dart" < <(rg -n -P --no-heading -g '*.dart' -g '!gradients.dart' '(Linear|Radial|Sweep)Gradient' "$ROOT/lib")
report shadow "BoxShadow outside lib/ui/elevation.dart" < <(rg -n -P --no-heading -g '*.dart' -g '!elevation.dart' '\bBoxShadow\(' "$ROOT/lib")
report font "hardcoded fontFamily outside the theme" < <(rg -n -P --no-heading -g '*.dart' -g '!theme.dart' "fontFamily\s*:|'Tajawal'|\"Tajawal\"" "$ROOT/lib")
report raw-order-no "raw order number Text (use OrderNo from lib/ui/date_text.dart)" < <(rg -n -P --no-heading -g '*.dart' -g '!date_text.dart' 'Text\(\s*[\w.!]*\.(orderNumber|orderNo)\b' "$ROOT/lib")
report raw-price "interpolated price string (use MoneyText / formatMoney)" < <(rg -n -P --no-heading -g '*.dart' -g '!money.dart' -g '!formatters.dart' -g '!money_text.dart' '\$\{?[\w.()]+\}?\s*ج\.س|ج\.س\s*\$\{?[\w.()]+\}?' "$ROOT/lib")
report emoji "emoji character" < <(rg -n -P --no-heading -g '*.{dart,tsx,jsx,css,js}' '[\x{1F300}-\x{1FAFF}\x{2600}-\x{27BF}\x{1F000}-\x{1F2FF}]' "$ROOT/lib" ${WEB:+"$WEB"} 2>/dev/null)

# b3) Round C rules (brief 7.2)
# Money is never ellipsised: a Text( ... ) that mentions money and uses TextOverflow.ellipsis.
# (MoneyText scales down instead.) awk walks each file: from the last "Text(" line to the ellipsis line.
report money-ellipsis "TextOverflow.ellipsis on money (use MoneyText: scale down, never cut)" < <(
  for f in $(rg -l -g '*.dart' -g '!money_text.dart' 'TextOverflow\.ellipsis' "$ROOT/lib"); do
    awk -v F="$f" '
      /(^|[^A-Za-z])Text(\.rich)?\(/ { start = NR; buf = "" }
      { buf = buf "\n" $0 }
      /TextOverflow\.ellipsis/ { if (start > 0 && NR - start <= 12 && buf ~ /(formatMoney|formatAmount|priceSdg|totalSdg|lineTotal|MoneyText|ج\.س)/) print F ":" NR ":" $0 }
    ' "$f"
  done)
# A price must not sit in an Expanded next to a button: it gets squeezed. Use MoneyText(flex: true).
report price-expanded "price inside Expanded (use MoneyText(flex: true) so it scales down beside a button)" < <(rg -n -U -P --no-heading -g '*.dart' 'Expanded\(\s*child:\s*(?:priceBlock|MoneyText|Text\((?:(?!\bText\().){0,80}?(?:priceSdg|formatMoney|totalSdg|lineTotal)|Align\([^;]{0,120}?MoneyText)' "$ROOT/lib")
# Bottom-anchored widgets belong to the AppShell (nav + banner slot): no Positioned(bottom: n) / FAB elsewhere.
report bottom-positioned "bottom-anchored Positioned / FloatingActionButton outside the AppShell (use AppScaffold.bottomBar/bottomBanner or the shell slot)" < <(rg -n -U -P --no-heading -g '*.dart' -g '!wex_scaffold_shell.dart' '\bPositioned(?:Directional)?\((?:(?!\bchild:)[^;])*?\bbottom:\s*(?!0\b)[\d.]+|FloatingActionButton|floatingActionButton\s*:' "$ROOT/lib")
# Product gallery / card images are cover crops, never contain; ProductPhoto there must set fit: explicitly.
report gallery-contain "BoxFit.contain in the product gallery/card (use BoxFit.cover, 4:3)" < <(rg -n --no-heading -g '*.dart' 'BoxFit\.contain' "$ROOT/lib/features/product" "$ROOT/lib/ui/product_card.dart")
report gallery-photo-fit "ProductPhoto without fit: in product screen/card (the default is contain)" < <(
  for f in $(rg -l -g '*.dart' 'ProductPhoto\(' "$ROOT/lib/features/product" "$ROOT/lib/ui/product_card.dart"); do
    awk -v F="$f" '
      { line[NR] = $0 }
      END { for (i = 1; i <= NR; i++) if (line[i] ~ /ProductPhoto\(/ && line[i] !~ /class|const ProductPhoto\(\{/) {
              ok = 0; for (j = i; j <= i + 9 && j <= NR; j++) if (line[j] ~ /fit:/) ok = 1
              if (!ok) print F ":" i ":" line[i] } }
    ' "$f"
  done)
# Any 8-digit hex colour (with alpha) outside the generated tokens, e.g. 0x80FFFFFF.
report hex8 "8-digit hex colour literal outside colors.g.dart" < <(rg -n -P --no-heading -g '*.dart' -g "!$GEN" '0x[0-9A-Fa-f]{8}\b' "$ROOT/lib")

# b4) Copy lives in lib/core/strings.dart (Ar) and the generated lib/l10n table (tr('key')).
# New Arabic string literals in widgets are rejected; files still being migrated are listed with a
# reason in tools/verify_allowlist.txt (rule arabic-literal-in-widget). Comment lines are ignored.
report arabic-literal-in-widget "Arabic string literal in a widget file (use Ar.* or tr('key'); see docs/copy/strings.ar.json)" < <(rg -n -P --no-heading -g '*.dart' "['\"][^'\"\n]*[\x{0600}-\x{06FF}][^'\"\n]*['\"]" "$ROOT/lib/features" "$ROOT/lib/ui" | rg -v '^[^:]+:[0-9]+:\s*//')

# c) web / admin CSS
if [ -n "$WEB" ]; then
  report css-gradient "gradient outside --hero-gradient" < <(rg -n -P --no-heading -g '*.css' -g '!tokens*.css' 'linear-gradient|radial-gradient|conic-gradient' "$WEB" | grep -v 'var(--hero-gradient)')
  report css-blur "backdrop-filter" < <(rg -n -P --no-heading -g '*.css' 'backdrop-filter' "$WEB")
  report css-shadow "box-shadow other than the shadow token" < <(rg -n -P --no-heading -g '*.css' -g '!tokens*.css' 'box-shadow\s*:(?!\s*(none|var\(--shadow))' "$WEB")
  report css-physical "physical left/right property (use logical)" < <(rg -n -P --no-heading -g '*.css' '(^|[;{\s])(margin-left|margin-right|padding-left|padding-right|border-left|border-right)\s*:|(^|[;{\s])(left|right)\s*:\s*[-\d.]' "$WEB")
fi

# b2) feedback + code-quality bans
report currency-icon "icon with a currency glyph (receipt/dollar/banknote): use a neutral icon such as LucideIcons.package" < <(rg -n --no-heading -g '*.dart' -e 'LucideIcons\.(receipt|dollarSign|circleDollarSign|badgeDollarSign|banknote|coins|wallet)\b|Icons\.(attach_money|monetization_on|receipt|request_quote)' "$ROOT/lib")
report snackbar "SnackBar / ScaffoldMessenger (use AppToast from lib/ui/app_toast.dart)" < <(rg -n --no-heading -g '*.dart' -e 'ScaffoldMessenger|SnackBar' "$ROOT/lib" | rg -v 'app_toast.dart')
report print "print()/debugPrint (use AppLog from lib/core/logging/app_log.dart)" < <(rg -n -P --no-heading -g '*.dart' '(?<![\w.])(print|debugPrint)\(' "$ROOT/lib")
report dynamic "dynamic type (use Object? / typed models)" < <(rg -n -P --no-heading -g '*.dart' '\bdynamic\b' "$ROOT/lib/core/errors" "$ROOT/lib/core/logging" "$ROOT/lib/ui/app_toast.dart" "$ROOT/lib/ui/form_kit.dart" "$ROOT/lib/features/app_gate" "$ROOT/lib/features/auth" "$ROOT/lib/core/network/app_config.dart" "$ROOT/lib/core/network/reachability.dart" "$ROOT/lib/core/design/palette.dart" 2>/dev/null)
# Theme-sensitive colours must come from the palette (context.wex.*) so dark mode works.
report palette "theme-sensitive WexColors.* outside lib/core/design (use context.wex.*; allowlist brand-fixed art)" < <(rg -n -P --no-heading -g '*.dart' '\bWexColors\.(surface|ink900|ink|paper|background|muted|line|sunken|navy600|navy50|danger|dangerBg|dangerText|success|successBg|successText|disabled|textPrimary|textSecondary|border|primary|card|white)\b' "$ROOT/lib" | rg -v '/core/design/')
report text-muted "WexText.bodyS / label without the palette (use context.wex.bodyS / label)" < <(rg -n -P --no-heading -g '*.dart' '\bWexText\.(bodyS|label)\b(?!\.copyWith)' "$ROOT/lib" | rg -v '/core/design/')
report keyboard "TextField without scrollPadding (use fieldScrollPadding(context))" < <(for f in $(rg -l -P '\bTextField\(' "$ROOT/lib/features" "$ROOT/lib/ui"); do rg -c -P 'TextField\(' "$f" >/dev/null; n=$(rg -c -P '\bTextField\(' "$f"); m=$(rg -c 'scrollPadding:' "$f"); [ "$n" != "$m" ] && echo "$f:1:$n TextField(s) but $m scrollPadding"; done)

# d) fixed heights directly wrapping Text (review each hit; allowlist when intentional)
report fixed-height-text "fixed height wrapping Text (use minHeight/padding)" < <(rg -n -U -P --no-heading -g '*.dart' 'SizedBox\(\s*(width:\s*[^,]+,\s*)?height:\s*\d+(\.\d+)?,\s*child:\s*Text\(' "$ROOT/lib")

# e) every scroll view in features/ must be inside an AppScaffold screen (file imports it)
for f in $(rg -l --no-heading -P '\b(ListView|CustomScrollView|SingleChildScrollView)\b' "$ROOT/lib/features" 2>/dev/null); do
  if ! rg -q "ui/app_scaffold.dart" "$f"; then
    if ! allowed "$f" scroll-inset; then echo "VIOLATION [scroll-inset] scroll view without AppScaffold inset -> $f"; FAIL=1; fi
  fi
done

if [ "$FAIL" -eq 0 ]; then echo "verify_ui: OK (no violations)"; fi
exit "$FAIL"
