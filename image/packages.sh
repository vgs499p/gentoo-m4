#!/bin/bash
# Compile the given packages into /out/packages. Runs in the stage3 container.
set -euo pipefail
cp -r /work/image/rootfs/etc/portage/. /etc/portage/
printf '[gravity]\nlocation = /var/db/repos/gravity\nauto-sync = no\n' > /etc/portage/repos.conf/gravity.conf
mkdir -p /var/db/repos/gravity /out/packages
mount --bind /work /var/db/repos/gravity
emerge-webrsync -q
eselect profile set default/linux/arm64/23.0/desktop/plasma/systemd
getuto
export CFLAGS="-O2 -pipe" CXXFLAGS="-O2 -pipe" MAKEOPTS="-j4" NOCOLOR=true
atoms=("${@/#/=}")
emerge --quiet-build --oneshot --onlydeps --onlydeps-with-rdeps=n "${atoms[@]}"
PKGDIR=/out/packages FEATURES="buildpkg binpkg-multi-instance -getbinpkg" \
	emerge --quiet-build --oneshot --buildpkgonly --nodeps "${atoms[@]}"
PKGDIR=/out/packages emaint binhost --fix
