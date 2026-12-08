# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="ALSA use case profiles for Apple Silicon, included by Gravity's M4 profiles"
HOMEPAGE="https://github.com/AsahiLinux/alsa-ucm-conf-asahi"
SRC_URI="https://github.com/AsahiLinux/alsa-ucm-conf-asahi/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="BSD"
SLOT="0"
KEYWORDS="-* arm64"
RESTRICT="mirror"
RDEPEND="media-libs/alsa-ucm-conf"

src_install() {
	insinto /usr/share/alsa
	doins -r ucm2
}
