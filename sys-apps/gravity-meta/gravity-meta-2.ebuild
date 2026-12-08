# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Everything Gentoo needs to run on a Gravity-supported M4 MacBook Air"
HOMEPAGE="https://github.com/vgs499p/gravity-gentoo"

LICENSE="metapackage"
SLOT="0"
KEYWORDS="-* arm64"

# Without tkip, networks on mixed WPA/WPA2 routers are invisible.
RDEPEND="
	media-libs/mesa[vulkan,video_cards_asahi,video_cards_zink]
	media-sound/beatdropd-bin
	net-wireless/wpa_supplicant[tkip]
	>=sys-apps/gravity-platform-bin-20261208-r1
	sys-apps/gravity-scripts
	sys-apps/gravity-tools
	sys-boot/gravity-boot-bin
	sys-kernel/gravity-kernel-bin
"
