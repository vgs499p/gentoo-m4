<p align="center">
  <img src=".github/assets/banner.svg" alt="Gentoo Linux for the 13-inch MacBook Air M4" width="100%">
</p>

<p align="center">
  <a href="https://github.com/vgs499p/gentoo-m4/releases"><img alt="Latest build" src="https://img.shields.io/github/v/release/vgs499p/gentoo-m4?include_prereleases&label=build&color=7c6cf0"></a>
  <a href="https://github.com/vgs499p/gentoo-m4/actions/workflows/update.yml"><img alt="Package updates" src="https://github.com/vgs499p/gentoo-m4/actions/workflows/update.yml/badge.svg"></a>
  <img alt="Mac" src="https://img.shields.io/badge/Mac-MacBook%20Air%20M4%2013%E2%80%B3-555">
  <img alt="Desktop" src="https://img.shields.io/badge/desktop-KDE%20Plasma%206-1d99f3">
  <a href="LICENSE"><img alt="Licence" src="https://img.shields.io/badge/licence-MIT%20%2B%20GPL--2-informational"></a>
</p>

<p align="center">
  Gentoo with KDE Plasma on the 13-inch MacBook Air M4 (Mac16,12), next to macOS.<br>
  It starts the way <a href="https://gravitylinux.org">Gravity Linux</a> does; everything after GRUB is Gentoo.
</p>

> [!WARNING]
> **Unofficial and experimental.** Neither Gentoo nor Gravity Linux makes or supports this. The first
> builds have not been tested on a Mac yet, so keep a backup and make sure macOS starts before you try it.

## At a glance

| | |
|---|---|
| **Mac** | MacBook Air M4, 13-inch (Mac16,12 / j713) |
| **Desktop** | KDE Plasma 6, Wayland, systemd |
| **Packages** | Portage with Gentoo's official binary packages, plus this overlay |
| **Kernel** | Gravity's kernel (16K pages), repackaged here each night after Gravity releases one |
| **Boot** | m1n1 → U-Boot → GRUB, Gravity's chain, with the m1n1 text console turned on |
| **Safety nets** | kernel fallback, previous boot loader kept, boot logs readable from macOS |
| **Speakers** | Gravity's `beatdropd` speaker protection, unchanged |

## Install

In Terminal on macOS:

```sh
curl -fsSL https://raw.githubusercontent.com/vgs499p/gentoo-m4/v20261211/install.sh | sh
```

That installs build `v20261211`. Each [release](https://github.com/vgs499p/gentoo-m4/releases) gives its own command.

1. Gravity's installer opens and asks before it changes the disk. macOS stays where it is.
2. At the end it has you restart into Recovery once to finish. System Integrity Protection stays on.
3. On the first start, a text screen asks for a keyboard layout, a user account, a computer name and a
   time zone. Then KDE starts.
4. Connect to Wi-Fi, then run `sudo gravity-update`.

## Everyday use

| To | Run |
|---|---|
| Update everything | `sudo gravity-update` |
| Install a program | `sudo emerge NAME` |
| See installed kernels | `gravity-kernel list` |
| Read boot logs in Linux | `sudo mount /boot/logs` |
| Read boot logs from macOS | `curl -fsSL https://raw.githubusercontent.com/vgs499p/gentoo-m4/main/read-logs.sh \| bash` |

- **Updates:** Gentoo's packages come prebuilt from Gentoo. This project's (kernel, boot loader,
  graphics, audio) come prebuilt from this repository's `binhost` release, rebuilt each night when
  Gravity releases something new.
- **New kernels get one try.** If the Mac does not start with it, the next start goes back to the
  previous kernel by itself and names the failed one in `/var/lib/gravity-gentoo/failed-kernel`.
  The built-in keyboard does not work in the boot menu, so this needs no keys; with a USB keyboard you
  can also pick any kernel there.
- **Boot logs:** every start writes to a small `GENTOOLOGS` partition. The macOS script copies the logs
  to your home folder and says how far the last start got.

## If it does not start

The screen shows m1n1's text under the logo, so a start that stops early says where.

- **Stops after a boot loader update:** the previous one is kept as `m1n1/boot.bin.old` on Gentoo's
  EFI partition. In macOS, mount that partition with `diskutil` and copy `boot.bin.old` over
  `boot.bin`.
- **Back to macOS:** hold the power button at start-up and pick macOS, or choose it in System Settings
  → Startup Disk.

> [!IMPORTANT]
> **Used an older gravity-gentoo image?** Those images shipped Portage's keyring
> (`/etc/portage/gnupg`) with its private key, so every install from them shares that key. Treat it as
> exposed and make a new one on each such install:
>
> ```sh
> sudo rm -rf /etc/portage/gnupg && sudo getuto
> ```
>
> Gentoo M4 images leave that keyring out; each computer makes its own on its first update.

## How it is built

<details>
<summary><b>Boot chain and image</b></summary>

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

</details>

<details>
<summary><b>Portage settings, and why</b></summary>

- **Masks:** one. `media-libs/mesa::gentoo` is masked because M4 graphics need Gravity's Mesa.
- **Licences, keywords, autounmask:** Gentoo's defaults. Nothing is unmasked or accepted in bulk.
- **Compiler options:** `-O2 -pipe -march=armv8.6-a+crypto+sha3+fp16fml -mtune=apple-m4` for what you compile
  yourself. Prebuilt packages are Gentoo's generic arm64 ones. The build's GCC (16.2) shows that
  `-mcpu=apple-m4` alone leaves out AES, SHA2/3 and FP16FML, and `-march=armv9.2-a` turns on SVE,
  which M4 lacks. Each release includes that check as `compiler-probe.txt`. `-mcpu=native` is avoided
  too: earlier builds found it turns on SME without SVE on M4.
- **USE flags:** five, in `/etc/portage/package.use/gravity`, each needed by the hardware or Gravity's
  drivers.

</details>

<details>
<summary><b>Other Macs (experimental)</b></summary>

Gravity's kernel and boot files already carry device trees for every Mac from M1 to M5, so one
image can serve them all. Run `Build image` with **all** to make that image: its catalog lists the
same Macs as Gravity's own KDE image, and Gravity's installer offers it only on those. Releases built
this way end in `-all-experimental`.

- **Tested:** only the 13-inch MacBook Air M4. Everything else is untested.
- **Compiler options:** the image ships options every chip can run (M1). On the first start,
  `gravity-cpuflags` sets the ones for that Mac's chip; M1 gets no `armv8.6-a`, because it lacks the
  BF16 and Int8 matrix instructions that `armv8.6-a` allows.
- **Speakers:** Gravity's `beatdropd` keeps speakers it has no settings for turned off. That is the
  safe outcome, and this project does not change it.

`Build image` can also make an image for one other Mac by its board name. Those builds are untested too.

</details>

## Credits

Built on [Gravity Linux](https://gravitylinux.org) ([source](https://github.com/GravityLinux)), the
[Asahi Linux](https://asahilinux.org) work it carries on, and [Gentoo](https://www.gentoo.org).
Gentoo is a trademark of the Gentoo Foundation; this project is not affiliated with it. Scripts are MIT,
ebuilds are GPL-2, and everything else keeps its own licence.
