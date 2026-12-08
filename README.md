# Gravity Gentoo

Gentoo with KDE Plasma for the **13-inch MacBook Air M4** (Mac16,12 / J713).
Kernel, bootloader, graphics and speaker protection come from
[Gravity Linux](https://gravitylinux.org); everything else is Gentoo.

Unofficial: not made or supported by Gravity Linux or Gentoo. M4 support is alpha, so expect bugs.

## Install

From macOS, in Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/vgs499p/gravity-gentoo/main/install.sh -o gravity-gentoo.sh && sh gravity-gentoo.sh
```

This runs Gravity's own installer with this project's image. macOS stays installed.
The first start asks for a keyboard layout, username, password, computer name and time zone.

Then connect to Wi-Fi and run `sudo gravity-update` once. The image leaves out
Gentoo's package list, and this fetches it.

**Your Wi-Fi is missing from the list?** Images up to 20261208 cannot see routers set to mixed
WPA/WPA2 security. Set the router to WPA2 or WPA2/WPA3, or get online once through a phone hotspot,
then run `sudo gravity-update` and restart.

**No sound?** Pick *Built-in Speakers* from the volume icon. The same update fixes the default.

**Stops at a U-Boot prompt?** Type `boot`, then run `sudo gravity-update`. From then on the built-in
keyboard stays off until Linux starts, so nothing can interrupt the boot.

## Updates

`sudo gravity-update` updates everything. `sudo gravity-update --boot` updates only the kernel,
bootloader, graphics and audio.

Every day [GitHub Actions](.github/workflows/update.yml) checks for new Gravity packages, verifies
their signatures, builds them and publishes them here. The laptop checks daily and shows a
notification; it never installs on its own.

If a new kernel does not boot, pick the older one in the menu at startup. The built-in keyboard is
off there, so turn it on from macOS first (`diskutil list` shows which disk is `EFI - GRAVI`):

```sh
sudo diskutil mount disk0s4
sudo cp "/Volumes/EFI - GRAVI/m1n1/boot-keyboard.bin" "/Volumes/EFI - GRAVI/m1n1/boot.bin"
```

To keep it on for good, put `BOOT_KEYBOARD=yes` in `/etc/default/gravity-kernel` and run
`sudo gravity-kernel boot`.

## Installing packages

`sudo emerge NAME` works for any package in Gentoo. [make.conf](image/rootfs/etc/portage/make.conf)
accepts every licence and automatically resolves keyword, mask and USE restrictions, recording
each change in `/etc/portage/package.*/zz-autounmask`.

That includes packages Gentoo masked for being broken or insecure, so read what emerge prints.
It cannot run software that only exists for x86, or fix source code that does not compile on ARM.

Prebuilt packages come from Gentoo's ARM binhost (signed), then from this repository's
`binhost` release (over HTTPS, not signed). The rest compiles locally.

## Layout

| Path | What |
| --- | --- |
| `sys-*`, `media-*`, `dev-libs` | Gentoo package recipes (this repository is a Portage overlay) |
| `image/` | Image builder, package list and the files placed on the system |
| `tools/bump.py` | Finds and verifies new Gravity versions |
| `tools/binhost.py` | Publishes binary packages |

No Apple firmware is stored here. Gravity's installer copies it from your own Mac.

## Sources and licences

Scripts here are MIT; ebuilds are GPL-2. Redistributed binaries keep their own licences. Sources:
[kernel](https://github.com/GravityLinux/linux), [bootloader](https://github.com/GravityLinux/bootloader),
[Mesa](https://github.com/GravityLinux/mesa), [beatdropd](https://github.com/GravityLinux/beatdropd),
[packaging](https://github.com/GravityLinux/packages) and [Gentoo](https://packages.gentoo.org).
Source RPMs for the repackaged binaries are in
[Gravity's COPR](https://copr.fedorainfracloud.org/coprs/adevwithanidea/gravity/).
