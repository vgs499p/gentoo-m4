#!/bin/bash
# Download the source archives (distfiles) of the given packages into
# /out/distfiles. Runs in the stage3 container, like packages.sh.
# Prints the packages whose ebuilds are gone from the tree to /out/missing.txt.
set -uo pipefail
cp -r /work/image/rootfs/etc/portage/. /etc/portage/
printf '[gravity]\nlocation = /var/db/repos/gravity\nauto-sync = no\n' > /etc/portage/repos.conf/gravity.conf
mkdir -p /var/db/repos/gravity /out/distfiles
mount --bind /work /var/db/repos/gravity
emerge-webrsync -q || exit 1
eselect profile set default/linux/arm64/23.0/desktop/plasma/systemd
: > /out/missing.txt
for cpv in "$@"; do
	DISTDIR=/out/distfiles FEATURES="-getbinpkg -userfetch" emerge --quiet --fetchonly --nodeps "=$cpv" \
		|| echo "$cpv" >> /out/missing.txt
done
rm -rf /out/distfiles/.locks /out/distfiles/*.__download__ 2>/dev/null
ls -l /out/distfiles
