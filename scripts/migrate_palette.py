#!/usr/bin/env python3
"""One-off: rewrite theme-sensitive WexColors.* (and WexText.bodyS/label) to context.wex.* in the given files."""
import re, sys, pathlib
MAP = {
 'surface':'surface','white':'surface','card':'surface',
 'ink900':'text','ink':'text','textPrimary':'text',
 'muted':'muted','textSecondary':'muted',
 'line':'line','border':'line',
 'paper':'bg','background':'bg','ice':'bg',
 'sunken':'surface2','iceLight':'surface2',
 'navy600':'primary','primary':'primary',
 'navy50':'primarySoft','primarySoft':'primarySoft','primaryTint':'primarySoft',
 'danger':'danger','dangerBg':'dangerBg','dangerText':'dangerText',
 'success':'success','successBg':'successBg','successText':'successText',
 'sun50':'accentSoft','accentSoft':'accentSoft','sun700':'accentInk','accentInk':'accentInk','warning':'accentInk','warningBg':'accentSoft',
 'disabled':'disabled',
}
for f in sys.argv[1:]:
    p = pathlib.Path(f); s = p.read_text()
    def rep(m):
        n = m.group(1)
        return f'context.wex.{MAP[n]}' if n in MAP else m.group(0)
    s2 = re.sub(r'WexColors\.(\w+)\b', rep, s)
    s2 = re.sub(r'\bWexText\.(bodyS|label)\b(?!\.copyWith)', r'context.wex.\1', s2)
    if s2 != s: p.write_text(s2); print('migrated', f)
