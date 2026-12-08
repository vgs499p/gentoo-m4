# Distributed under the terms of the GNU General Public License v2
# Version variables are rewritten by tools/bump.py.

EAPI=8

inherit rpm

M1N1_RPM="gravity-bootloader-1.6.1-117.gravity.fc44.noarch.rpm"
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

# U-Boot waits, with no time limit, for the built-in keyboard's controller, and
# that can hang the Mac at the Gravity logo. Rename the device U-Boot looks for
# so it never finds the keyboard. Linux still starts it. Fix found by Foxbat.
src_prepare() {
	default
	local f=usr/share/uboot/apple_m1/u-boot-nodtb.bin
	cp "${f}" "${T}"/u-boot.orig || die
	LC_ALL=C sed -i 's/apple,dockchannel-hid\x00/apple,dockchannel-hiX\x00/g' "${f}" || die
	# Exactly one byte may differ; anything else means U-Boot changed.
	[[ $(stat -c %s "${f}") == $(stat -c %s "${T}"/u-boot.orig) ]] || die "U-Boot changed size"
	[[ $(cmp -l "${T}"/u-boot.orig "${f}" | wc -l) == 1 ]] || die "keyboard fix no longer fits this U-Boot"
}

src_install() {
	insinto /usr/lib/gravity-boot
	doins usr/lib64/m1n1/m1n1.bin usr/share/uboot/apple_m1/u-boot-nodtb.bin
	insinto /etc
	doins etc/m1n1.conf
}

pkg_postinst() {
	# Only on a running Gravity machine; image builds assemble boot.bin later.
	if [[ -z ${ROOT} && -e /proc/device-tree/chosen/gravity,efi-system-partition && -e /boot/dtb ]]; then
		"${EROOT}"/usr/bin/update-m1n1 || ewarn "update-m1n1 failed; the old boot.bin is still in place"
	fi
}
