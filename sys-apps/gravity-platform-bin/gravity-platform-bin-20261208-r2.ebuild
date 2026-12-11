# Distributed under the terms of the GNU General Public License v2
# Version variables are rewritten by tools/bump.py.

EAPI=8

inherit rpm udev

REMIX_RPM="gravity-remix-scripts-20260915-112.gravity.fc44.noarch.rpm"
AUDIO_RPM="gravity-audio-1-11.gravity.fc44.noarch.rpm"
AVDFW_RPM="avd-fw-0.2-2.20261128git09e8856.gravity.fc44.noarch.rpm"
VA_RPM="asahi-va-driver-2.0-2.20261203git60e1558.gravity.fc44.aarch64.rpm"
MESACONF_RPM="gravity-platform-metapackage-mesa-0-120.gravity.fc44.aarch64.rpm"
COPR="https://download.copr.fedorainfracloud.org/results/adevwithanidea/gravity/fedora-44-aarch64/Packages"

DESCRIPTION="Gravity power, sleep, microphone, headphone and video-decode integration"
HOMEPAGE="https://github.com/GravityLinux/packages"
SRC_URI="
	${COPR}/g/${REMIX_RPM}
	${COPR}/g/${AUDIO_RPM}
	${COPR}/a/${AVDFW_RPM}
	${COPR}/a/${VA_RPM}
	${COPR}/g/${MESACONF_RPM}
"
S="${WORKDIR}"

LICENSE="MIT BSD GPL-3+"
SLOT="0"
KEYWORDS="-* arm64"
RESTRICT="mirror strip test"
RDEPEND="
	media-libs/alsa-ucm-conf-asahi
	media-libs/libva
	media-plugins/triforce-lv2-bin
	media-video/pipewire[lv2]
	x11-libs/libdrm
"
QA_PREBUILT="*"

src_install() {
	# Fedora-only pieces: the dnf-based extras installer and swap tool.
	rm -rf usr/lib/systemd/system/gravity-extras-firstboot.service \
		usr/libexec/gravity-remix-scripts/{install-extras,setup-swap}.sh \
		usr/share/gravity-remix-scripts usr/lib/.build-id usr/share/doc || die
	# usr/share/licenses stays: the licence texts must travel with the binaries.
	dodir /usr/lib64/va/drivers
	mv usr/lib64/dri/asahi_drv_video.so "${ED}"/usr/lib64/va/drivers/ || die
	rm -rf usr/lib64 || die
	cp -a usr "${ED}"/ || die
}

pkg_postinst() { udev_reload; }
pkg_postrm() { udev_reload; }
