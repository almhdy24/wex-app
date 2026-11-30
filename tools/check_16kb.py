#!/usr/bin/env python3
"""16 KB page-size check for the 64-bit native libraries inside an APK or AAB (Google Play
requires it for apps targeting Android 15+). Stdlib only.

  python3 tools/check_16kb.py build/app/outputs/flutter-apk/app-release.apk
  python3 tools/check_16kb.py build/app/outputs/bundle/release/app-release.aab

Per arm64-v8a / x86_64 .so it checks (1) every PT_LOAD segment has p_align a multiple of 16384 and
(2) in an APK, the entry is stored (not compressed) and its data starts on a 16384 boundary.
(2) is the same thing as `zipalign -c -P 16 -v 4` (CI runs both). 32-bit ABIs are not subject to
the rule and are only listed. Prints the failing libraries so the owning plugin can be identified.
Exit 1 when any 64-bit library fails.
"""
import struct
import sys
import zipfile

PAGE = 16384


def elf_aligns(data):
    if data[:4] != b"\x7fELF" or data[4] != 2 or data[5] != 1:
        return None  # not 64-bit little-endian ELF
    phoff, = struct.unpack_from("<Q", data, 0x20)
    phentsize, phnum = struct.unpack_from("<HH", data, 0x36)
    out = []
    for i in range(phnum):
        p_type, _flags, _off, _va, _pa, _fs, _ms, align = struct.unpack_from("<IIQQQQQQ", data, phoff + i * phentsize)
        if p_type == 1:
            out.append(align)
    return out


def data_offset(zf, info):
    with open(zf.filename, "rb") as f:
        f.seek(info.header_offset)
        hdr = f.read(30)
    n, m = struct.unpack_from("<HH", hdr, 26)
    return info.header_offset + 30 + n + m


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    path = sys.argv[1]
    is_apk = path.endswith(".apk")
    bad, checked = [], 0
    with zipfile.ZipFile(path) as zf:
        for info in zf.infolist():
            name = info.filename
            if not name.endswith(".so") or "/lib/" not in "/" + name:
                continue
            abi = name.split("/lib/", 1)[-1].split("/")[0] if "/lib/" in name else name.split("/")[1]
            if abi not in ("arm64-v8a", "x86_64"):
                print("info  %s (32-bit ABI, not subject to the 16 KB rule)" % name)
                continue
            checked += 1
            why = []
            aligns = elf_aligns(zf.read(info))
            if aligns is None:
                why.append("not a 64-bit ELF")
            elif any(a % PAGE for a in aligns):
                why.append("PT_LOAD p_align %s < 16384" % sorted(set(aligns)))
            if is_apk:
                if info.compress_type != zipfile.ZIP_STORED:
                    why.append("stored compressed (needs useLegacyPackaging=false)")
                elif data_offset(zf, info) % PAGE:
                    why.append("zip data offset %d not 16 KB aligned" % data_offset(zf, info))
            print(("FAIL  " if why else "ok    ") + name + ("  <- " + "; ".join(why) if why else ""))
            if why:
                bad.append(name)
    if checked == 0:
        print("check_16kb: no 64-bit native libraries found in %s (wrong file?)" % path)
        return 1
    if bad:
        print("check_16kb: %d of %d libraries are not 16 KB compatible:" % (len(bad), checked))
        for n in bad:
            print("  " + n)
        return 1
    print("check_16kb: OK (%d libraries)" % checked)
    return 0


if __name__ == "__main__":
    sys.exit(main())
