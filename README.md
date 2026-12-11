<p align="center">
  <img src=".github/assets/banner.svg" alt="Gentoo Linux for Apple silicon Macs" width="100%">
</p>

<p align="center">
  <a href="https://github.com/vgs499p/gentoo-m4/releases"><img alt="Latest build" src="https://img.shields.io/github/v/release/vgs499p/gentoo-m4?include_prereleases&label=build&color=7c6cf0"></a>
  <a href="https://github.com/vgs499p/gentoo-m4/actions/workflows/update.yml"><img alt="Package updates" src="https://github.com/vgs499p/gentoo-m4/actions/workflows/update.yml/badge.svg"></a>
  <img alt="Macs" src="https://img.shields.io/badge/Macs-M1%20to%20M5-555">
  <img alt="Desktop" src="https://img.shields.io/badge/desktop-KDE%20Plasma%206-1d99f3">
  <a href="LICENSE"><img alt="Licence" src="https://img.shields.io/badge/licence-MIT%20%2B%20GPL--2-informational"></a>
</p>

<p align="center">
  Gentoo Linux with KDE Plasma for Apple silicon Macs, installed next to macOS.<br>
  It starts the way <a href="https://gravitylinux.org">Gravity Linux</a> does; everything after GRUB is Gentoo.
</p>

> [!WARNING]
> Unofficial and experimental. Neither Gentoo nor Gravity Linux makes or supports this project, and
> its images have not yet been tested on a Mac.

## At a glance

| | |
|---|---|
| **Macs** | Every Mac that Gravity Linux's own KDE image supports, from M1 to M5 |
| **Desktop** | KDE Plasma 6, Wayland, systemd |
| **Packages** | Portage with Gentoo's official binary packages, plus this overlay |
| **Kernel** | Gravity's kernel (16K pages), repackaged here each night after Gravity releases one |
| **Boot** | m1n1 → U-Boot → GRUB, Gravity's chain, with m1n1's text console on the screen |
| **Graphics** | Gravity's Mesa with the Asahi drivers |
| **Speakers** | Gravity's `beatdropd` speaker protection, unchanged |
| **Installer** | Gravity's installer, from macOS, with System Integrity Protection left on |

## Macs

One image covers all of these. Gravity's kernel carries device trees for each, and the installer
offers the image on the Macs Gravity's own image lists.

| Chip | Macs |
|---|---|
| **M1** | MacBook Air, MacBook Pro 13-inch, Mac mini, iMac 24-inch |
| **M1 Pro, Max, Ultra** | MacBook Pro 14 and 16-inch, Mac Studio |
| **M2** | MacBook Air 13 and 15-inch, MacBook Pro 13-inch, Mac mini |
| **M2 Pro, Max, Ultra** | MacBook Pro 14 and 16-inch, Mac mini, Mac Studio, Mac Pro |
| **M3** | MacBook Air 13 and 15-inch, MacBook Pro 14-inch, iMac 24-inch |
| **M3 Pro, Max, Ultra** | MacBook Pro 14 and 16-inch, Mac Studio |
| **M4** | MacBook Air 13 and 15-inch, MacBook Pro 14-inch, Mac mini, iMac 24-inch |
| **M4 Pro, Max** | MacBook Pro 14 and 16-inch, Mac mini |
| **M5, A18 Pro** | MacBook Air 13-inch (M5), MacBook Neo |

## What is in it

- **First start:** a text screen sets the keyboard layout, user account, computer name and time zone,
  and the compiler options for the Mac's own chip.
- **Updates:** `gravity-update` brings Gentoo and Gravity's parts up to date together. Gentoo's packages
  come prebuilt from Gentoo; this project's (kernel, boot loader, graphics, audio) come prebuilt from
  this repository's `binhost` release, rebuilt each night when Gravity releases something new.
- **Kernel fallback:** a new kernel gets one try. If the Mac does not start with it, the next start
  goes back to the previous kernel by itself and records the one that failed.
- **Boot loader fallback:** the previous boot loader is kept beside the new one on the EFI partition.
- **Boot logs:** every start writes how far it got to a small `GENTOOLOGS` partition that both Linux
  and macOS can read. `read-logs.sh` in this repository copies them out from macOS.
- **Compiler options:** prebuilt packages are generic arm64. For what is compiled on the Mac,
  `gravity-cpuflags` picks options by chip: M1 gets `armv8.5-a`, because it lacks the BF16 and Int8
  matrix instructions that `armv8.6-a` allows; M2 and later get `armv8.6-a` with their own tuning.
- **Portage settings:** one mask (`media-libs/mesa::gentoo`, because these Macs need Gravity's Mesa),
  five USE flags the hardware needs, and Gentoo's defaults for licences, keywords and autounmask.

> [!IMPORTANT]
> Images from the older gravity-gentoo project shipped Portage's keyring (`/etc/portage/gnupg`) with
> its private key included, so every install from them shares that key and should treat it as exposed.
> This project's images leave that keyring out; each Mac makes its own.

## How it is built

<details>
<summary><b>Boot chain</b></summary>

- **Boot files:** Gravity's current KDE image provides the EFI partition (GRUB) and the boot partition
  (kernel, initramfs, device trees). The build changes only the boot menu entry, adds the log initramfs
  and GRUB's log and fallback lines, and checks every file it changes.
- **m1n1 and U-Boot:** rebuilt from this overlay's packages and compared byte for byte with Gravity's.
  Two changes are allowed and nothing else:
  - m1n1 shows its text console on the built-in screen. Release builds of m1n1 turn it off with one
    call, `fb_set_active(!display)`. `m1n1_patch.py` finds that call by its code, not its position,
    makes it `fb_set_active(1)` (four bytes), and refuses unless it finds exactly one match.
  - U-Boot never takes the built-in keyboard on Macs where it can wait forever on it when letting go
    (fix by [Foxbat](https://github.com/poopware-laboratories/foxbat)). Linux still uses it.
- **First-stage m1n1** (installed from Recovery) gets the same console change and is kept in each
  release's tag as `boot/m1n1.bin`.

</details>

<details>
<summary><b>Root file system and releases</b></summary>

- **Root:** Gentoo's signed stage3 and signed Portage snapshot, profile
  `default/linux/arm64/23.0/desktop/plasma/systemd`, Gentoo's official binary packages.
- **Speaker protection:** Gravity's `beatdropd`, ALSA UCM files and microphone plugin, unchanged. The
  kernel's speaker limits are left alone, and speakers `beatdropd` has no settings for stay off.
- **Releases:** GitHub Actions builds every image. Each release lists what it used in
  `PROVENANCE.txt`, with checksums in `SHA256SUMS` and the compiler evidence in `compiler-probe.txt`.
  The build fails if any private key is left in the image.
- **Single-Mac builds:** the same workflow can build for one Mac by its board name. Those releases end
  in `-BOARD-experimental`.

</details>

## Credits

Built on [Gravity Linux](https://gravitylinux.org) ([source](https://github.com/GravityLinux)), the
[Asahi Linux](https://asahilinux.org) work it carries on, and [Gentoo](https://www.gentoo.org).
Gentoo is a trademark of the Gentoo Foundation; this project is not affiliated with it. Scripts are MIT,
ebuilds are GPL-2, and everything else keeps its own licence.
