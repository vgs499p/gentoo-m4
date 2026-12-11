# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Everything Gentoo needs to run on a Gravity-supported M4 MacBook Air"
HOMEPAGE="https://github.com/vgs499p/gentoo-m4"

LICENSE="metapackage"
SLOT="0"
KEYWORDS="-* arm64"
IUSE="+flatpak"

# Without tkip, networks on mixed WPA/WPA2 routers are invisible.
RDEPEND="
	media-libs/mesa[vulkan,video_cards_asahi,video_cards_zink]
	media-sound/beatdropd-bin
	net-wireless/wpa_supplicant[tkip]
	>=sys-apps/gravity-platform-bin-20261208-r1
	sys-apps/gravity-scripts
	>=sys-apps/gravity-tools-5
	>=sys-boot/gravity-boot-bin-1.6.1_p117_p209-r2
	sys-kernel/gravity-kernel-bin
	flatpak? (
		media-libs/gravity-flatpak-graphics-bin
		sys-apps/flatpak
	)
"
