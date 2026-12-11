# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit systemd

DESCRIPTION="Kernel installation, updates, boot logs and first-boot setup for Gentoo on Apple silicon Macs"
HOMEPAGE="https://github.com/vgs499p/gentoo-m4"
S="${WORKDIR}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="-* arm64"

RDEPEND="
	app-alternatives/cpio
	sys-apps/gravity-scripts
	sys-boot/grub
	sys-apps/kbd
	sys-apps/kmod[lzma]
	sys-apps/util-linux
	sys-kernel/dracut
"

src_unpack() { :; }

src_install() {
	dosbin "${FILESDIR}"/gravity-{kernel,update,setup,cpuflags} "${FILESDIR}"/gentoo-logs
	systemd_dounit "${FILESDIR}"/gravity-{setup,zram,update-check}.service "${FILESDIR}"/gentoo-{logs,boot-ok}.service
	insinto /usr/lib/gravity-gentoo
	doins "${FILESDIR}"/logs-initrd.{sh,service}
	systemd_dounit "${FILESDIR}"/gravity-update-check.timer
	systemd_douserunit "${FILESDIR}"/gravity-update-notify.{path,service}
	insinto /usr/lib/dracut/dracut.conf.d
	doins "${FILESDIR}"/20-gravity-gentoo.conf
	keepdir /var/lib/gravity-gentoo
}

pkg_postinst() {
	# Refresh the boot-log initramfs and boot.bin on a running Mac.
	if [[ -z ${ROOT} && -e /proc/device-tree/chosen/gravity,efi-system-partition ]]; then
		{ "${EROOT}"/usr/sbin/gravity-kernel logs && "${EROOT}"/usr/sbin/gravity-kernel boot; } ||
			ewarn "Boot files were not refreshed. Mount /boot and /boot/efi and run: gravity-kernel logs; gravity-kernel boot"
	fi
}
