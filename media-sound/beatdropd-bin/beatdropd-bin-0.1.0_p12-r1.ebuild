# Distributed under the terms of the GNU General Public License v2
# Version variables are rewritten by tools/bump.py.
#
# Speaker protection: keep Gravity's binary and service unmodified.

EAPI=8

inherit rpm udev

RPM="beatdropd-0.1.0-12.gravity.fc44.aarch64.rpm"

DESCRIPTION="Speaker protection and DSP daemon for Apple Silicon Macs"
HOMEPAGE="https://github.com/GravityLinux/beatdropd"
SRC_URI="https://download.copr.fedorainfracloud.org/results/adevwithanidea/gravity/fedora-44-aarch64/Packages/b/${RPM}"
S="${WORKDIR}"

LICENSE="GPL-2+"
SLOT="0"
KEYWORDS="-* arm64"
RESTRICT="mirror strip test"
RDEPEND="
	>=sys-libs/glibc-2.43
	media-video/pipewire
	media-video/wireplumber
	sys-apps/gravity-scripts
"
QA_PREBUILT="*"

src_install() {
	# Keep usr/share/licenses: the licence texts must travel with the binaries.
	rm -rf usr/lib/.build-id usr/share/doc || die
	cp -a usr "${ED}"/ || die
	keepdir /var/lib/beatdropd
}

pkg_postinst() {
	systemd-sysusers ${ROOT:+--root="${ROOT}"} beatdropd.conf || die
	chown beatdropd:beatdropd "${EROOT}"/var/lib/beatdropd || die
	udev_reload
}
pkg_postrm() { udev_reload; }
