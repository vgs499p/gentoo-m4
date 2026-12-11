# Distributed under the terms of the GNU General Public License v2
# Version variables are rewritten by tools/bump.py.

EAPI=8

inherit rpm

KVER="7.3.0"
KREL="543.gravity.fc44"
KV_FULL="${KVER}-${KREL}.aarch64+16k"
COPR="https://download.copr.fedorainfracloud.org/results/adevwithanidea/gravity/fedora-44-aarch64/Packages/k"

DESCRIPTION="Gravity Linux kernel for Apple M4 Macs (repackaged signed RPMs)"
HOMEPAGE="https://github.com/GravityLinux/linux"
SRC_URI="
	${COPR}/kernel-16k-core-${KVER}-${KREL}.aarch64.rpm
	${COPR}/kernel-16k-modules-core-${KVER}-${KREL}.aarch64.rpm
	${COPR}/kernel-16k-modules-${KVER}-${KREL}.aarch64.rpm
	${COPR}/kernel-16k-modules-extra-${KVER}-${KREL}.aarch64.rpm
"
S="${WORKDIR}"

LICENSE="GPL-2"
SLOT="${PV}"
KEYWORDS="-* arm64"
RESTRICT="binchecks mirror strip test"

RDEPEND="sys-apps/gravity-tools"

QA_PREBUILT="*"

src_install() {
	dodir /usr/lib/modules
	mv lib/modules/${KV_FULL} "${ED}"/usr/lib/modules/ || die
	# Dangling links into a -devel package that is not shipped.
	rm -f "${ED}"/usr/lib/modules/${KV_FULL}/{build,source} || die
	[[ -s ${ED}/usr/lib/modules/${KV_FULL}/vmlinuz ]] || die "no kernel"
	[[ -s ${ED}/usr/lib/modules/${KV_FULL}/dtb/apple/t8132-j713.dtb ]] || die "no MacBook Air M4 device tree"
	# The licence texts travel with the binaries.
	if [[ -d usr/share/licenses ]]; then
		insinto /usr/share
		doins -r usr/share/licenses
	fi
}

pkg_postinst() {
	depmod -a -b "${EROOT:-/}" "${KV_FULL}" || die "depmod failed"
	[[ -n ${ROOT} ]] || "${EROOT}"/usr/sbin/gravity-kernel add "${KV_FULL}" ||
		ewarn "Boot files were not installed. Mount /boot and run: gravity-kernel add ${KV_FULL}"
}

pkg_postrm() {
	# Keep the files when the same version is only being reinstalled.
	[[ -n ${REPLACED_BY_VERSION} ]] && return
	rm -rf "${EROOT}/usr/lib/modules/${KV_FULL}"
	[[ -n ${ROOT} || ! -x ${EROOT}/usr/sbin/gravity-kernel ]] ||
		"${EROOT}"/usr/sbin/gravity-kernel remove "${KV_FULL}"
}
