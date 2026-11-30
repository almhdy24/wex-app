#!/usr/bin/env bash
# Signature and debuggable checks for the release artifacts (CI, needs the Android SDK build-tools).
#   tools/verify_signing.sh keystore <keystore.jks> <alias> <expected-sha256>      (env KS_PASS)
#   tools/verify_signing.sh artifacts <app-release.apk> <app-release.aab> <expected-sha256>
# <expected-sha256> is the upload certificate fingerprint, colons optional, any case.
# Fails when: the certificate differs, the APK is not v2/v3 signed, or the APK is debuggable.
set -euo pipefail

norm() { printf '%s' "$1" | tr -d ': \n' | tr 'A-F' 'a-f'; }
fail() { echo "::error::$*"; exit 1; }

mode="${1:-}"
case "$mode" in
  keystore)
    ks="$2"; alias="$3"; expected="$(norm "$4")"
    out="$(keytool -list -v -keystore "$ks" -alias "$alias" -storepass:env KS_PASS)" \
      || fail "cannot open the keystore with ANDROID_KEYSTORE_PASSWORD / ANDROID_KEY_ALIAS"
    got="$(norm "$(grep -m1 'SHA256:' <<<"$out" | sed 's/.*SHA256: *//')")"
    [ "$got" = "$expected" ] || fail "keystore certificate SHA-256 $got is not the expected upload key $expected"
    echo "keystore OK: upload certificate matches"
    ;;
  artifacts)
    apk="$2"; aab="$3"; expected="$(norm "$4")"
    bt="$(ls -d "$ANDROID_HOME"/build-tools/*/ | sort -V | tail -1)"
    out="$("$bt/apksigner" verify --verbose --print-certs "$apk")" || fail "apksigner: the APK signature does not verify"
    echo "$out"
    grep -Eq 'Verified using v[23] scheme .*: true' <<<"$out" || fail "APK is not signed with the v2 or v3 scheme"
    [ "$(grep -c 'certificate SHA-256 digest:' <<<"$out")" = "1" ] || fail "APK must have exactly one signer"
    got="$(norm "$(grep -m1 'certificate SHA-256 digest:' <<<"$out" | sed 's/.*digest: *//')")"
    [ "$got" = "$expected" ] || fail "APK signed with $got, expected the upload key $expected"
    jarsigner -verify "$aab" | tail -1
    aout="$(keytool -printcert -jarfile "$aab")"
    agot="$(norm "$(grep -m1 'SHA256:' <<<"$aout" | sed 's/.*SHA256: *//')")"
    [ "$agot" = "$expected" ] || fail "AAB signed with $agot, expected the upload key $expected"
    badging="$("$bt/aapt2" dump badging "$apk")"
    if grep -q 'application-debuggable' <<<"$badging"; then fail "the APK is debuggable"; fi
    if "$bt/aapt2" dump xmltree --file AndroidManifest.xml "$apk" | grep -qi 'debuggable'; then
      fail "AndroidManifest.xml of the APK sets android:debuggable"
    fi
    echo "artifacts OK: signed by the upload key, v2/v3, not debuggable"
    ;;
  *)
    sed -n 2,8p "$0"; exit 2 ;;
esac
