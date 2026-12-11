# Distributed under the terms of the GNU General Public License v2
# Version variables are rewritten by tools/bump.py.

EAPI=8

PYTHON_COMPAT=( python3_{13..15} )
inherit python-single-r1 udev

COMMIT="6e4b8776141a8b0da13a537cb8ae4147824564fa"

DESCRIPTION="Gravity firmware loader, dracut modules, update-m1n1 and firmware tools"
HOMEPAGE="https://github.com/GravityLinux/scripts"
SRC_URI="https://github.com/GravityLinux/scripts/archive/${COMMIT}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/scripts-${COMMIT}"

LICENSE="MIT GPL-2+"
SLOT="0"
KEYWORDS="-* arm64"
RESTRICT="mirror test"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

RDEPEND="${PYTHON_DEPS}
	app-alternatives/cpio
	dev-libs/lzfse
	sys-kernel/dracut
"
DEPEND="${PYTHON_DEPS}"

src_install() {
	emake DESTDIR="${D}" PREFIX=/usr SYS_PREFIX=/usr BIN_DIR=/usr/bin CONFIG_DIR=/etc/default \
		INSTALL_FIRMWARE=0 install-dracut install-macsmc-battery install-udev-hwdb
	python_domodule gravity_firmware
	python_doscript gravity-fwextract gravity-beatdrop-extract
	keepdir /usr/lib/firmware/vendor

	insinto /etc/default
	newins - update-m1n1 <<-EOF
		SOURCE=/usr/lib/gravity-boot
		DTBS=/boot/dtb
	EOF
}

pkg_postinst() { udev_reload; }
pkg_postrm() { udev_reload; }
