#!/usr/bin/env python3
"""Fail when the built app asks for permissions beyond the allowed list.

  python3 tools/check_manifest.py --apk build/app/outputs/flutter-apk/app-release.apk   (aapt2 dump permissions)
  python3 tools/check_manifest.py --manifest path/to/AndroidManifest.xml                (plain-text merged/source manifest)

Allowed = what the shop needs plus what firebase_messaging / flutter_local_notifications require
(see the comment at the top of android/app/src/main/AndroidManifest.xml). Anything else, and the
advertising id in particular, fails the build. Stdlib only.
"""
import glob
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET

ALLOWED = {
    "android.permission.INTERNET",  # API
    "android.permission.POST_NOTIFICATIONS",  # order / alert notifications (asked in context)
    "android.permission.ACCESS_NETWORK_STATE",  # firebase_messaging
    "android.permission.WAKE_LOCK",  # firebase_messaging
    "android.permission.VIBRATE",  # flutter_local_notifications
    "com.google.android.c2dm.permission.RECEIVE",  # FCM delivery
}
ALLOWED_SUFFIX = (".DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",)  # androidx.core, app-private
FORBIDDEN = {"com.google.android.gms.permission.AD_ID"}
ANDROID = "{http://schemas.android.com/apk/res/android}"
TOOLS = "{http://schemas.android.com/tools}"


def aapt2():
    found = shutil.which("aapt2")
    if found:
        return found
    for root in (os.environ.get("ANDROID_HOME"), os.environ.get("ANDROID_SDK_ROOT")):
        if root:
            c = sorted(glob.glob(os.path.join(root, "build-tools", "*", "aapt2")))
            if c:
                return c[-1]
    sys.exit("check_manifest: aapt2 not found (set ANDROID_HOME)")


def from_apk(apk):
    out = subprocess.run([aapt2(), "dump", "permissions", apk], capture_output=True, text=True, check=True).stdout
    return set(re.findall(r"^uses-permission(?:-sdk-23)?: name='([^']+)'", out, re.M))


def from_manifest(path):
    names = set()
    for el in ET.parse(path).getroot().iter():
        if el.tag in ("uses-permission", "uses-permission-sdk-23") and el.get(TOOLS + "node") != "remove":
            names.add(el.get(ANDROID + "name"))
    return names


def main():
    a = sys.argv[1:]
    if len(a) != 2 or a[0] not in ("--apk", "--manifest"):
        sys.exit(__doc__)
    perms = from_apk(a[1]) if a[0] == "--apk" else from_manifest(a[1])
    bad = sorted(p for p in perms if p in FORBIDDEN or (p not in ALLOWED and not p.endswith(ALLOWED_SUFFIX)))
    for p in sorted(perms):
        print(("FAIL " if p in bad else "ok   ") + p)
    if not {"android.permission.INTERNET", "android.permission.POST_NOTIFICATIONS"} <= perms:
        print("FAIL INTERNET or POST_NOTIFICATIONS is missing")
        return 1
    if bad:
        print("check_manifest: %d permission(s) outside the allowed list: %s" % (len(bad), ", ".join(bad)))
        return 1
    print("check_manifest: OK (%d permissions)" % len(perms))
    return 0


if __name__ == "__main__":
    sys.exit(main())
