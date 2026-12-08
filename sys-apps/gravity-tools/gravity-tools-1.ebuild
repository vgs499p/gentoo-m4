# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit systemd

DESCRIPTION="Kernel installation, updates and first-boot setup for Gravity Gentoo"
HOMEPAGE="https://github.com/vgs499p/gravity-gentoo"
S="${WORKDIR}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="-* arm64"

RDEPEND="
	sys-apps/gravity-scripts
	sys-apps/kbd
	sys-apps/kmod[lzma]
	sys-apps/util-linux
	sys-kernel/dracut
"

src_unpack() { :; }

src_install() {
	dosbin "${FILESDIR}"/gravity-{kernel,update,setup}
	systemd_dounit "${FILESDIR}"/gravity-{setup,zram,update-check}.service
	systemd_dounit "${FILESDIR}"/gravity-update-check.timer
	systemd_douserunit "${FILESDIR}"/gravity-update-notify.{path,service}
	insinto /usr/lib/dracut/dracut.conf.d
	doins "${FILESDIR}"/20-gravity-gentoo.conf
	keepdir /var/lib/gravity-gentoo
}
