# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit rpm

RPM="lv2-triforce-0.3.2-3.fc44.aarch64.rpm"

DESCRIPTION="Microphone beamformer for Apple Silicon laptops (Fedora build)"
HOMEPAGE="https://github.com/chadmed/triforce"
SRC_URI="
	https://dl.fedoraproject.org/pub/fedora/linux/releases/44/Everything/aarch64/os/Packages/l/${RPM}
	https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/44/Everything/aarch64/os/Packages/l/${RPM}
"
S="${WORKDIR}"

LICENSE="GPL-2+"
SLOT="0"
KEYWORDS="-* arm64"
RESTRICT="mirror strip test"
RDEPEND=">=sys-libs/glibc-2.43"
QA_PREBUILT="*"

src_install() {
	insinto /usr/lib64/lv2
	doins -r usr/lib64/lv2/triforce.lv2
	fperms +x /usr/lib64/lv2/triforce.lv2/triforce.so
	# The licence texts travel with the binaries.
	if [[ -d usr/share/licenses ]]; then
		insinto /usr/share
		doins -r usr/share/licenses
	fi
}
