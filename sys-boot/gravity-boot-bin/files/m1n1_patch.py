#!/usr/bin/env python3
"""m1n1_patch.py console|check FILE...   Turn on m1n1's on-screen console.

Release builds of m1n1 (FB_SILENT_MODE in config.h) call
    fb_set_active(!cur_boot_args.video.display);
right after fb_init() and fb_display_logo(), so the text console stays off on a
Mac's built-in screen. This finds that one call and makes it
    fb_set_active(true);
which is what a build without FB_SILENT_MODE does. Four bytes change; nothing
moves. Works on stage 1 (m1n1.bin), stage 2, and boot.bin.

The call site is found by meaning, not by offset, and the tool refuses to
write unless exactly one site matches:
    cmp  xN, #0          (cur_boot_args.video.display)
    cset w0, eq          <- becomes  mov w0, #1
    bl   T
where T is also called elsewhere as  mov w0, #1; bl T  (fb_set_active(true)
in the "no payload" path), and T is fb_set_active's body:
    adrp xM, console; [and w0, w0, #0xff;] strb w0, [xM, #active]; tbz/tbnz w0, ...
GCC (Gravity's stage 2, built on Fedora) and clang (Gravity's stage 1, built
on macOS) both compile to this shape, with different registers.
"""
import struct, sys

CMP_XN_0, CMP_MASK = 0xF100001F, 0xFFFFFC1F   # cmp xN, #0 (subs xzr, xN, #0)
CSET_EQ = 0x1A9F17E0
MOV_1 = 0x52800020
AND_FF = 0x12001C00


def words(b):
    n = len(b) // 4
    return struct.unpack_from(f"<{n}I", b, 0)


def bl_target(i, w):
    if (w >> 26) != 0b100101:
        return None
    imm = w & 0x3FFFFFF
    if imm & 0x2000000:
        imm -= 0x4000000
    return i + imm


def is_adrp(w):
    return (w & 0x9F000000) == 0x90000000


def is_tb_w0(w):
    # TBZ/TBNZ on w0, any bit below 32
    return (w & 0xFE80001F) == 0x36000000


def is_fb_set_active(w, t):
    if not is_adrp(w[t]):
        return False
    k = t + 2 if w[t + 1] == AND_FF else t + 1
    return is_strb_w0(w[k]) and is_tb_w0(w[k + 1])


def is_strb_w0(w):
    # STRB (immediate, unsigned offset) of w0: 0x39000000 | imm12<<10 | Rn<<5 | 0
    return (w & 0xFFC0001F) == 0x39000000


def analyse(b):
    w = words(b)
    on, off = {}, []
    for i in range(1, len(w) - 1):
        t = bl_target(i + 1, w[i + 1])
        if t is None or not 0 <= t < len(w) - 4 or not is_fb_set_active(w, t):
            continue
        if w[i] == MOV_1:
            on.setdefault(t, []).append(i)
        elif w[i] == CSET_EQ and (w[i - 1] & CMP_MASK) == CMP_XN_0:
            off.append((i, t))
    sites = [(i, t) for i, t in off if t in on]
    return sites, on


def main():
    mode, files = sys.argv[1], sys.argv[2:]
    if mode not in ("console", "check") or not files:
        sys.exit(__doc__)
    for f in files:
        b = bytearray(open(f, "rb").read())
        sites, on = analyse(b)
        if len(sites) == 1:
            i, t = sites[0]
            if mode == "check":
                print(f"{f}: console off (site at 0x{i*4:x}, fb_set_active at 0x{t*4:x})")
                continue
            struct.pack_into("<I", b, i * 4, MOV_1)
            if analyse(b)[0]:
                sys.exit(f"{f}: patch did not take")
            open(f, "wb").write(b)
            print(f"{f}: console on (patched 0x{i*4:x})")
        elif not sites and any(len(v) >= 2 for v in on.values()):
            # Already patched, or a build without FB_SILENT_MODE.
            print(f"{f}: console already on")
        else:
            sys.exit(f"{f}: m1n1 changed ({len(sites)} candidate sites); refusing to patch")


if __name__ == "__main__":
    main()
