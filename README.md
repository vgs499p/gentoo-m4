# Gravity Gentoo

Gravity Gentoo for the 13-inch MacBook Air M4. It's unofficial and alpha, so expect bugs.

## Install

In Terminal on macOS:

```sh
curl -fsSL https://raw.githubusercontent.com/vgs499p/gravity-gentoo/main/install.sh -o gravity-gentoo.sh && sh gravity-gentoo.sh
```

macOS stays installed. After the first start, connect to Wi-Fi and run `sudo gravity-update`.

## Use

- **Update:** `sudo gravity-update`
- **Install anything:** `sudo emerge NAME`
- **Pick an older kernel:** plug in a USB keyboard; the built-in one is off until Linux starts

## Other Macs (experimental)

You can build Gravity Gentoo for other M4 Macs and the MacBook Neo. **These builds are untested, and
so is speaker protection on them.** Only try it if you can restore your Mac.

1. Fork this repository and turn on Actions in the fork.
2. Go to **Actions → Build image → Run workflow** and pick your Mac. It takes about half an hour.
3. Install it, with your GitHub username in place of `YOU`:

```sh
curl -fsSL https://raw.githubusercontent.com/YOU/gravity-gentoo/main/install.sh -o gravity-gentoo.sh && GENTOO_REPO=YOU/gravity-gentoo sh gravity-gentoo.sh
```

## Credits

Built on [Gravity Linux](https://gravitylinux.org) ([source](https://github.com/GravityLinux),
[source packages](https://copr.fedorainfracloud.org/coprs/adevwithanidea/gravity/)) and
[Gentoo](https://www.gentoo.org). The boot fix comes from
[Foxbat](https://github.com/poopware-laboratories/foxbat). Scripts are MIT, ebuilds are GPL-2, and
everything else keeps its own licence.
