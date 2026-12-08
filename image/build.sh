#!/bin/bash
# Build the Gravity Gentoo image. Run as root inside a privileged
# gentoo/stage3:arm64-desktop-systemd container with the repository at /work:
#   build.sh root    unpack stage3, install everything, leave new binary packages in $OUT/packages
#   build.sh image   turn that root into $OUT/gravity-gentoo.zip + installer_data.json
set -euo pipefail

WORK=${WORK:-/work}
BUILD=${BUILD:-/build}
OUT=${OUT:-/out}
REPO=${GITHUB_REPOSITORY:-vgs499p/gravity-gentoo}
VERSION=${VERSION:-$(date -u +%Y%m%d)}
# The Mac to build for. Only j713, the 13-inch MacBook Air M4, is tested.
BOARD=${BOARD:-j713}
[[ $BOARD =~ ^j[0-9]+[a-z]?$ ]] || { echo "bad model: $BOARD" >&2; exit 1; }
[[ $BOARD == j713 ]] || VERSION+=-$BOARD-experimental
MIRROR=https://distfiles.gentoo.org/releases/arm64/autobuilds
TOP=$BUILD/top
ROOT=$TOP/root
CMDLINE="rw idle=nop arm64.nowfxt appledrm.hdmi_audio=1 selinux=0 loglevel=4"

log() { echo; echo "=== $*"; }

mounts() {
	mountpoint -q "$ROOT/proc" && return
	mount -t proc proc "$ROOT/proc"
	mount --rbind /sys "$ROOT/sys"; mount --make-rslave "$ROOT/sys"
	mount --rbind /dev "$ROOT/dev"; mount --make-rslave "$ROOT/dev"
	mount -t tmpfs tmpfs "$ROOT/run"
	mkdir -p "$ROOT"/var/{db/repos,cache}/{gentoo,gravity} "$ROOT"/var/{cache/{distfiles,binpkgs},tmp/portage} \
		"$BUILD"/{gentoo,distfiles,tmp} "$OUT/packages"
	# A copy, so ownership and (on a Mac) extended attributes of the checkout do not leak in.
	mkdir -p "$BUILD/overlay"
	find "$BUILD/overlay" -mindepth 1 -delete
	tar -C "$WORK" --exclude=./.git --exclude=./out -cf - . | tar -C "$BUILD/overlay" --no-same-owner -xf -
	mount --bind "$BUILD/overlay" "$ROOT/var/db/repos/gravity"
	mount --bind "$BUILD/gentoo" "$ROOT/var/db/repos/gentoo"
	mount --bind "$BUILD/distfiles" "$ROOT/var/cache/distfiles"
	mount --bind "$OUT/packages" "$ROOT/var/cache/binpkgs"
	mount --bind "$BUILD/tmp" "$ROOT/var/tmp/portage"
	cp -L /etc/resolv.conf "$ROOT/run/resolv.conf"
}

unmounts() {
	local m
	for m in var/tmp/portage var/cache/binpkgs var/cache/distfiles var/db/repos/gentoo var/db/repos/gravity run dev sys proc; do
		! mountpoint -q "$ROOT/$m" || umount -R -l "$ROOT/$m"
	done
}

# Big C++ files need up to 2 GB per compiler.
JOBS=$(awk -v n="$(nproc)" '/MemTotal/ {j=int($2/2000000); print (j<1?1:(j<n?j:n))}' /proc/meminfo)

inroot() {
	chroot "$ROOT" /usr/bin/env -i HOME=/root TERM=dumb PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
		CFLAGS="-O2 -pipe" CXXFLAGS="-O2 -pipe" MAKEOPTS="-j$JOBS" NOCOLOR=true \
		FEATURES="getbinpkg parallel-fetch buildpkg binpkg-multi-instance -news" "$@"
}

build_root() {
	if [[ ! -e $ROOT/etc/gentoo-release ]]; then
		log "Stage 3"
		mkdir -p "$ROOT" "$BUILD/dl"
		local path file
		path=$(wget -qO- "$MIRROR/latest-stage3-arm64-desktop-systemd.txt" | grep -oE '^[0-9TZ]+/stage3-arm64-desktop-systemd-[0-9TZ]+\.tar\.xz')
		file=$BUILD/dl/${path##*/}
		wget -qcO "$file" "$MIRROR/$path"
		wget -qO "$file.asc" "$MIRROR/$path.asc"
		gpg --batch -q --import /usr/share/openpgp-keys/gentoo-release.asc
		gpg --batch --verify "$file.asc" "$file"
		tar xpf "$file" --xattrs-include='*.*' --numeric-owner -C "$ROOT"
	fi

	log "Configuration"
	cp -r --no-preserve=ownership "$WORK/image/rootfs/." "$ROOT/"
	chmod 0440 "$ROOT/etc/sudoers.d/wheel"
	chown -R root:root "$ROOT/etc/portage"
	mounts
	trap unmounts EXIT
	ln -sfn ../run/resolv.conf "$ROOT/etc/resolv.conf"
	# While building, the package recipes come from this checkout.
	printf '[gravity]\nlocation = /var/db/repos/gravity\nauto-sync = no\n' > "$ROOT/etc/portage/repos.conf/gravity.conf"

	[[ -d $BUILD/gentoo/metadata/md5-cache ]] || inroot emerge-webrsync -q
	inroot eselect profile set default/linux/arm64/23.0/desktop/plasma/systemd
	inroot getuto
	inroot locale-gen -q
	inroot eselect locale set en_US.utf8

	log "Packages"
	# shellcheck disable=SC2046
	inroot emerge --quiet-build --jobs=1 --update --deep --newuse --with-bdeps=n @world $(cat "$WORK/image/world")
	inroot emerge -q --depclean --with-bdeps=n
	inroot emerge -q @preserved-rebuild || :

	log "Services"
	inroot systemctl enable NetworkManager bluetooth systemd-resolved systemd-timesyncd sddm \
		gravity-setup gravity-zram gravity-update-check.timer \
		beatdropd-setup beatdropd-setup-online beatdropd
	inroot systemctl set-default graphical.target
	inroot systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service \
		beatdropd-pipewire.service gravity-update-notify.path
	inroot systemctl mask systemd-firstboot.service
	inroot usermod -L root
	unmounts
	trap - EXIT
}

build_image() {
	local boot_uuid root_uuid esp_id kv
	boot_uuid=$(uuidgen); root_uuid=$(uuidgen)
	esp_id=$(od -An -N4 -tx4 /dev/urandom | tr -d ' ')
	local img=$BUILD/img
	mkdir -p "$img"
	find "$img" -mindepth 1 -delete
	mkdir -p "$img"/zip/esp/EFI/BOOT "$TOP/home"

	log "Boot files"
	cp "$WORK"/image/rootfs/etc/portage/repos.conf/*.conf "$ROOT/etc/portage/repos.conf/"
	cat > "$ROOT/etc/fstab" <<-F
		UUID=$root_uuid  /          btrfs  subvol=root,compress=zstd:1,x-systemd.growfs  0 0
		UUID=$root_uuid  /home      btrfs  subvol=home,compress=zstd:1  0 0
		UUID=$boot_uuid  /boot      ext4   defaults  0 2
		UUID=$(echo "${esp_id:0:4}-${esp_id:4}" | tr a-f A-F)  /boot/efi  vfat  umask=0077,nofail  0 2
	F
	mkdir -p "$ROOT/etc/kernel"
	echo "root=UUID=$root_uuid rootflags=subvol=root $CMDLINE" > "$ROOT/etc/kernel/cmdline"
	mounts
	trap unmounts EXIT
	find "$ROOT/boot" -mindepth 1 -delete
	mkdir -p "$ROOT/boot/efi/m1n1"
	kv=$(ls "$ROOT/usr/lib/modules" | sort -rV | head -n1)
	compgen -G "$ROOT/usr/lib/modules/$kv/dtb/apple/*-$BOARD.dtb" >/dev/null || { echo "the kernel does not support $BOARD" >&2; exit 1; }
	inroot depmod -a "$kv"
	inroot GRAVITY_IMAGE_BUILD=1 gravity-kernel add "$kv"
	touch "$ROOT/boot/efi/.builder"
	inroot update-m1n1 /boot/efi/m1n1/boot.bin
	rm "$ROOT/boot/efi/.builder"
	cat > "$ROOT/run/grub-early.cfg" <<-G
		search --no-floppy --fs-uuid --set=root $boot_uuid
		set prefix=(\$root)/grub
		configfile /grub/grub.cfg
	G
	inroot grub-mkimage -O arm64-efi -o /boot/efi/BOOTAA64.EFI -p /grub -c /run/grub-early.cfg \
		part_gpt ext2 fat normal linux search search_fs_uuid configfile echo test sleep \
		reboot halt ls cat minicmd all_video gfxterm font
	mv "$ROOT/boot/efi/BOOTAA64.EFI" "$img/zip/esp/EFI/BOOT/"
	mv "$ROOT/boot/efi/m1n1" "$img/zip/esp/"
	unmounts
	trap - EXIT

	log "Boot partition ($kv)"
	mkdir -p "$img/boot"
	cp -a "$ROOT/boot/." "$img/boot/"
	find "$ROOT/boot" -mindepth 1 -delete
	mkfs.ext4 -q -U "$boot_uuid" -L gentoo-boot -d "$img/boot" "$img/zip/boot.img" 1G

	log "Root filesystem"
	local d
	for d in var/db/repos var/cache/distfiles var/cache/binpkgs var/cache/binhost var/cache/edb var/tmp tmp var/log/portage usr/share/doc usr/share/gtk-doc root; do
		[[ ! -d $ROOT/$d ]] || find "$ROOT/$d" -mindepth 1 -delete
	done
	rm -f "$ROOT"/var/log/{emerge.log,emerge-fetch.log,dracut.log} "$ROOT"/var/lib/gravity-gentoo/setup-done "$ROOT"/etc/ssh/ssh_host_*
	mkdir -p "$ROOT"/var/{db/repos,cache/{distfiles,binpkgs,binhost,edb},tmp/portage}
	inroot chown -R portage:portage /var/cache/distfiles /var/tmp/portage 2>/dev/null || :
	: > "$ROOT/etc/machine-id"
	ln -sfn ../run/systemd/resolve/stub-resolv.conf "$ROOT/etc/resolv.conf"
	ln -sfn ../usr/share/zoneinfo/UTC "$ROOT/etc/localtime"
	{ echo "GRAVITY_GENTOO_VERSION=$VERSION"; echo "GRAVITY_KERNEL=$kv"; } > "$ROOT/etc/gravity-gentoo-release"
	du -sm "$ROOT" | cut -f1 | xargs echo "installed size (MiB):"

	# The target's own btrfs-progs: this container has none. Left uncompressed
	# here because deflating the whole image in the zip is far smaller.
	LD_LIBRARY_PATH=$ROOT/usr/lib64 "$ROOT/usr/bin/mkfs.btrfs" -q -U "$root_uuid" -L gentoo \
		--rootdir "$TOP" --subvol rw:root --subvol rw:home --shrink "$img/zip/root.img"
	truncate -s %4096 "$img/zip/root.img"

	log "Package"
	mkdir -p "$OUT"
	python3 - "$img/zip" "$OUT" "$REPO" "$VERSION" "$esp_id" "$BOARD" <<-'P'
		import json, os, sys, zipfile
		src, out, repo, version, esp_id, board = sys.argv[1:]
		name = f"gravity-gentoo-{version}.zip"
		with zipfile.ZipFile(f"{out}/{name}", "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
		    for d, dirs, files in os.walk(src):
		        dirs.sort()
		        for f in sorted(files):
		            p = os.path.join(d, f)
		            z.write(p, os.path.relpath(p, src))
		size = lambda f: f"{os.path.getsize(os.path.join(src, f))}B"
		entry = {
		    "name": f"Gravity Gentoo KDE ({version})", "default_os_name": "Gentoo",
		    "boot_object": "m1n1.bin", "next_object": "m1n1/boot.bin",
		    "package": f"https://github.com/{repo}/releases/download/image-{version}/{name}",
		    "supported_fw": ["26.6.2"], "supported_boards": [board], "extras": [],
		    "partitions": [
		        {"name": "EFI", "type": "EFI", "size": "524288000B", "format": "fat", "volume_id": f"0x{esp_id}",
		         "copy_firmware": True, "copy_installer_data": True, "source": "esp"},
		        {"name": "Boot", "type": "Linux", "size": size("boot.img"), "image": "boot.img"},
		        {"name": "Root", "type": "Linux", "size": size("root.img"), "expand": True, "image": "root.img"}]}
		json.dump({"os_list": [entry]}, open(f"{out}/installer_data.json", "w"), indent=2)
	P
	ls -l "$OUT" "$img/zip"
}

case ${1:-all} in
	root) build_root ;;
	image) build_image ;;
	all) build_root; build_image ;;
	*) echo "usage: $0 root|image|all" >&2; exit 1 ;;
esac
