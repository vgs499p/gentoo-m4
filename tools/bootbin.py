#!/usr/bin/env python3
"""bootbin.py OURS GRAVITY M1N1_LEN: check that our m1n1/boot.bin is Gravity's
current one with exactly our two documented changes, and nothing else.

boot.bin is m1n1, then device trees, then gzip(U-Boot), then m1n1 settings.
  m1n1:         only the four bytes m1n1_patch.py changes (screen text on)
  device trees: identical
  U-Boot:       only "apple,dockchannel-hid" renamed (built-in keyboard fix)
  settings:     identical
Any other difference means Gravity changed something: stop, and bump the
packages so they match Gravity's image again.
"""
import os, struct, sys, zlib
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "../sys-boot/gravity-boot-bin/files"))
import m1n1_patch

KBD, KBD_OFF = b"apple,dockchannel-hid\x00", b"apple,dockchannel-hiX\x00"


def split(b, n):
    m1n1, off, dtbs = b[:n], n, []
    while b[off:off + 4] == b"\xd0\x0d\xfe\xed":
        size = struct.unpack_from(">I", b, off + 4)[0]
        dtbs.append(b[off:off + size]); off += size
    if b[off:off + 2] != b"\x1f\x8b":
        sys.exit(f"no U-Boot after the device trees at {off:#x}")
    d = zlib.decompressobj(16 + zlib.MAX_WBITS)
    uboot = d.decompress(b[off:]); uboot += d.flush()
    return m1n1, dtbs, uboot, d.unused_data


def main():
    ours, theirs, n = open(sys.argv[1], "rb").read(), open(sys.argv[2], "rb").read(), int(sys.argv[3])
    a, b = split(ours, n), split(theirs, n)
    bad = []
    sites = m1n1_patch.analyse(b[0])[0]
    if len(sites) != 1:
        bad.append(f"Gravity's m1n1 has {len(sites)} places for the screen-text change, not 1")
    else:
        i = sites[0][0]
        want = bytearray(b[0]); struct.pack_into("<I", want, 4 * i, m1n1_patch.MOV_1)
        if a[0] != bytes(want):
            bad.append("m1n1 differs from Gravity's by more than the screen-text change")
    if a[1] != b[1]:
        bad.append(f"device trees differ ({len(a[1])} here, {len(b[1])} in Gravity's)")
    if b[2].count(KBD) != 1 or a[2] != b[2].replace(KBD, KBD_OFF):
        bad.append("U-Boot differs from Gravity's by more than the keyboard fix")
    if a[3] != b[3]:
        bad.append(f"m1n1 settings differ: {a[3]!r} here, {b[3]!r} in Gravity's")
    if bad:
        sys.exit("boot.bin check failed:\n  " + "\n  ".join(bad))
    print(f"boot.bin matches Gravity's except the two changes ({len(a[1])} device trees, "
          f"U-Boot {len(a[2])} bytes, settings {a[3]!r})")


main()
