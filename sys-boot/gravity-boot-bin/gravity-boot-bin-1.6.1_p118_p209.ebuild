# Distributed under the terms of the GNU General Public License v2
# Version variables are rewritten by tools/bump.py.

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )
inherit python-any-r1 rpm

M1N1_RPM="gravity-bootloader-1.6.1-118.gravity.fc44.noarch.rpm"
UBOOT_RPM="uboot-images-armv8-2026.07-209.gravity.fc44.noarch.rpm"
COPR="https://download.copr.fedorainfracloud.org/results/adevwithanidea/gravity/fedora-44-aarch64/Packages"

DESCRIPTION="Gravity m1n1 stage 2 and U-Boot for Apple M4 Macs"
HOMEPAGE="https://github.com/GravityLinux/bootloader"
SRC_URI="${COPR}/g/${M1N1_RPM} ${COPR}/u/${UBOOT_RPM}"
S="${WORKDIR}"

LICENSE="GPL-2+ MIT BSD"
SLOT="0"
KEYWORDS="-* arm64"
RESTRICT="binchecks mirror strip test"
RDEPEND="sys-apps/gravity-scripts"
BDEPEND="${PYTHON_DEPS}"

# U-Boot can hang at the logo because of the built-in keyboard. When U-Boot
# lets go of it (drivers/input/apple_mtp_kbd.c, apple_mtp_kbd_remove) it reads
# "while bytes are waiting, read a message", but a message is only read once 8
# bytes are there, so 1 to 7 waiting bytes loop forever. Rename the device
# U-Boot looks for so it never uses the keyboard; Linux still does. The
# built-in keyboard therefore does not work in U-Boot or GRUB. Fix by Foxbat.
src_prepare() {
	default
	local f=usr/share/uboot/apple_m1/u-boot-nodtb.bin
	cp "${f}" "${T}"/u-boot.orig || die
	LC_ALL=C sed -i 's/apple,dockchannel-hid\x00/apple,dockchannel-hiX\x00/g' "${f}" || die
	# Exactly one byte may differ; anything else means U-Boot changed.
	[[ $(stat -c %s "${f}") == $(stat -c %s "${T}"/u-boot.orig) ]] || die "U-Boot changed size"
	[[ $(cmp -l "${T}"/u-boot.orig "${f}" | wc -l) == 1 ]] || die "keyboard fix no longer fits this U-Boot"

	# Show m1n1's text console on the built-in screen instead of only the logo,
	# so a start that stops in m1n1 says why. This is what m1n1 does when built
	# without FB_SILENT_MODE; the tool finds that one call, changes four bytes,
	# and refuses if m1n1's code no longer matches.
	"${EPYTHON}" "${FILESDIR}"/m1n1_patch.py console usr/lib64/m1n1/m1n1.bin || die
}

src_install() {
	insinto /usr/lib/gravity-boot
	doins usr/lib64/m1n1/m1n1.bin usr/share/uboot/apple_m1/u-boot-nodtb.bin
	insinto /etc
	doins etc/m1n1.conf
	# The licence texts travel with the binaries.
	if [[ -d usr/share/licenses ]]; then
		insinto /usr/share
		doins -r usr/share/licenses
	fi
}

pkg_postinst() {
	# Only on a running Gravity machine; image builds assemble boot.bin later.
	if [[ -z ${ROOT} && -e /proc/device-tree/chosen/gravity,efi-system-partition && -e /boot/dtb ]]; then
		"${EROOT}"/usr/bin/update-m1n1 || ewarn "update-m1n1 failed; the old boot.bin is still in place"
	fi
}
