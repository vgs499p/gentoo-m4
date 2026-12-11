# Gentoo Linux for the MacBook Air M4

Gentoo Linux with KDE Plasma for the 13-inch MacBook Air M4 (Mac16,12). It is **unofficial and
experimental**: neither Gentoo nor Gravity Linux makes or supports it. macOS stays installed beside it.

It starts the same way [Gravity Linux](https://gravitylinux.org) does, because that start is known to
work on this Mac. Everything after GRUB is Gentoo: Portage, Gentoo's own binary packages, and a small
overlay (this repository) with Gravity's kernel, boot loader, graphics driver and speaker protection.

## Install

Each release's notes give its install command. That command installs that release as a whole (image,
boot menu and first-stage boot loader). In Terminal on macOS it looks like this:

```sh
curl -fsSL https://raw.githubusercontent.com/vgs499p/gentoo-m4/vVERSION/install.sh | sh
```

Gravity's installer opens and asks before it changes the disk. At the end it has you restart into
Recovery once to finish. System Integrity Protection stays on.

On the first start, a text screen asks for a keyboard layout, a user account, a computer name and a
time zone, then the desktop starts. Connect to Wi-Fi in KDE, then run `sudo gravity-update`.

## Use

- **Update everything:** `sudo gravity-update`. Gentoo's packages come prebuilt from Gentoo's binary
  package server; this project's come prebuilt from this repository's `binhost` release.
- **Install a program:** `sudo emerge NAME`
- **Kernels:** `gravity-kernel list` shows them. A new kernel gets one try: if the Mac does not start
  with it, the next start goes back to the previous kernel by itself and names the failed one in
  `/var/lib/gravity-gentoo/failed-kernel`. The built-in keyboard does not work in the boot menu, so this
  needs no keys; with a USB keyboard you can also pick any kernel there.
- **Boot logs:** every start writes to a small `GENTOOLOGS` partition that Linux and macOS can both
  read. In Linux, `sudo mount /boot/logs`. From macOS, run
  `curl -fsSL https://raw.githubusercontent.com/vgs499p/gentoo-m4/main/read-logs.sh | bash`: it copies
  the logs to your home folder and says how far the last start got.

## If it does not start

The screen shows m1n1's text under the logo, so a start that stops early says where.

- **Stops after a boot loader update:** the previous one is kept as `m1n1/boot.bin.old` on Gentoo's
  EFI partition. In macOS, mount that partition with `diskutil` and copy `boot.bin.old` over
  `boot.bin`.
- **Back to macOS:** hold the power button at start-up and pick macOS, or choose it in System Settings
  → Startup Disk.

## If you used an older gravity-gentoo image

Images from the older gravity-gentoo project shipped Portage's keyring (`/etc/portage/gnupg`) with
its private key, so every install from them shares that key. Treat it as exposed and make a new
one on each such install:

```
sudo rm -rf /etc/portage/gnupg && sudo getuto
```

Gentoo M4 images leave that keyring out; each computer makes its own on its first update.

## How it is built

`Build image` (GitHub Actions) does all of this. Each release lists what it used in `PROVENANCE.txt`,
with checksums in `SHA256SUMS`.

- **Boot files:** Gravity's current KDE image provides the EFI partition (GRUB) and the boot partition
  (kernel, initramfs, device trees). The build changes only the boot menu entry, adds the log initramfs
  and GRUB's log and fallback lines, and checks every file it changes.
- **m1n1 and U-Boot:** rebuilt from this overlay's packages and compared byte for byte with Gravity's.
  Two changes are allowed and nothing else:
  - m1n1 shows its text console on the built-in screen. Release builds of m1n1 turn it off with one
    call, `fb_set_active(!display)`. `m1n1_patch.py` finds that call by its code, not its position,
    makes it `fb_set_active(1)` (four bytes), and refuses unless it finds exactly one match.
  - U-Boot never takes the built-in keyboard, because U-Boot can wait forever on it when letting go
    (fix by [Foxbat](https://github.com/poopware-laboratories/foxbat)). Linux still uses it.
- **First-stage m1n1** (installed from Recovery) gets the same console change and is kept in each
  release's tag as `boot/m1n1.bin`.
- **Root:** Gentoo's signed stage3 and signed Portage snapshot, profile
  `default/linux/arm64/23.0/desktop/plasma/systemd`, Gentoo's official binary packages.
- **Speaker protection:** Gravity's `beatdropd`, ALSA UCM files and microphone plugin, unchanged.
  The kernel's speaker limits are left alone.

### Portage settings, and why

- **Masks:** one. `media-libs/mesa::gentoo` is masked because M4 graphics need Gravity's Mesa.
- **Licences, keywords, autounmask:** Gentoo's defaults. Nothing is unmasked or accepted in bulk.
- **Compiler options:** `-O2 -pipe -march=armv8.6-a+crypto+sha3+fp16fml -mtune=apple-m4` for what you compile
  yourself. Prebuilt packages are Gentoo's generic arm64 ones. The build's GCC (16.2) shows that
  `-mcpu=apple-m4` alone leaves out AES, SHA2/3 and FP16FML, and `-march=armv9.2-a` turns on SVE,
  which M4 lacks. Each release includes that check as `compiler-probe.txt`. `-mcpu=native` is avoided
  too: earlier builds found it turns on SME without SVE on M4.
- **USE flags:** five, in `/etc/portage/package.use/gravity`, each needed by the hardware or Gravity's
  drivers.

### Other Macs (experimental)

`Build image` can target other M4 Macs and the MacBook Neo. Those builds are untested, and so is speaker
protection on them. Fork this repository, run the workflow for your Mac, and run its release's install
command.

## Credits

Built on [Gravity Linux](https://gravitylinux.org) ([source](https://github.com/GravityLinux)), the
[Asahi Linux](https://asahilinux.org) work it carries on, and [Gentoo](https://www.gentoo.org).
Gentoo is a trademark of the Gentoo Foundation; this project is not affiliated with it. Scripts are MIT,
ebuilds are GPL-2, and everything else keeps its own licence.
