# Distributed under the terms of the GNU General Public License v2
# Version variables are rewritten by tools/bump.py.

EAPI=8

RPM="gravity-flatpak-graphics-26.3.0~devel-114.gravity.fc44.aarch64.rpm"
COPR="https://download.copr.fedorainfracloud.org/results/adevwithanidea/gravity/fedora-44-aarch64/Packages"

inherit rpm

DESCRIPTION="Gravity's Apple GPU drivers for Flatpak apps (fixes the pink window)"
HOMEPAGE="https://github.com/GravityLinux/packages"
SRC_URI="${COPR}/g/${RPM}"
S="${WORKDIR}"

# Mesa; the software fallback carries LLVM and SPIRV-Tools from the Flatpak SDK.
LICENSE="MIT Apache-2.0-with-LLVM-exceptions Apache-2.0"
SLOT="0"
KEYWORDS="-* arm64"
RESTRICT="mirror strip test"
RDEPEND="sys-apps/flatpak"
QA_PREBUILT="*"

src_install() {
	# Built against the Flatpak runtimes, not the host, so it works on Gentoo as is.
	# Flatpak picks these up by itself: no override or setting is needed.
	cp -a var "${ED}"/ || die
	if [[ -d usr/share/licenses ]]; then
		insinto /usr/share
		doins -r usr/share/licenses
	fi
}

pkg_postinst() {
	elog "Close and reopen any Flatpak app that was running to use the new drivers."
}
