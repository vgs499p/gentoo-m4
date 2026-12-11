#!/bin/bash
# Build the Gentoo image for Apple silicon Macs. Run as root inside a privileged
# gentoo/stage3:arm64-desktop-systemd container with the repository at /work
# and Gravity's boot files in /work/out/gravity (tools/gravity-image.py):
#   build.sh root    unpack stage3, install everything, leave new binary packages in $OUT/packages
#   build.sh image   turn that root into $OUT/gentoo-m4-VERSION.zip, installer_data.json and boot/m1n1.bin
set -euo pipefail

WORK=${WORK:-/work}
BUILD=${BUILD:-/build}
OUT=${OUT:-/out}
REPO=${GITHUB_REPOSITORY:-vgs499p/gentoo-m4}
VERSION=${VERSION:-$(date -u +%Y%m%d)}
# "all" (the default) makes one image for every Mac that Gravity's own KDE image
# supports. A board name (j713, the 13-inch MacBook Air M4) makes one for that Mac only.
BOARD=${BOARD:-all}
[[ $BOARD =~ ^j[0-9]+[a-z]?$ || $BOARD == all ]] || { echo "bad model: $BOARD" >&2; exit 1; }
[[ $BOARD == all ]] || VERSION+=-$BOARD-experimental
MIRROR=https://distfiles.gentoo.org/releases/arm64/autobuilds
TOP=$BUILD/top
ROOT=$TOP/root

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
		gravity-setup gravity-zram gravity-update-check.timer gentoo-logs gentoo-boot-ok \
		beatdropd-setup beatdropd-setup-online beatdropd
	inroot systemctl set-default graphical.target
	inroot systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service \
		beatdropd-pipewire.service gravity-update-notify.path
	inroot systemctl mask systemd-firstboot.service
	inroot usermod -L root
	unmounts
	trap - EXIT
}

# Gravity's own boot files, unchanged except where noted, are the known-good
# start: its EFI partition (Fedora's GRUB) and its boot partition (kernel,
# initramfs, device trees, GRUB settings). tools/gravity-image.py fetches them
# into $WORK/out/gravity. Our changes:
#   - the boot menu entry says Gentoo Linux and starts our root filesystem
#   - a small extra initramfs saves boot logs to the GENTOOLOGS partition
#   - GRUB marks that it ran, and goes back to the old kernel after a failed try
#   - m1n1/boot.bin is rebuilt from our packages (screen text on, keyboard fix)
#     and checked against Gravity's byte for byte otherwise
#   - stage 1 m1n1 (installed from Recovery) gets the same screen-text change
dfs() { debugfs -R "$1" "$2" 2>/dev/null; }

build_image() {
	local G=$WORK/out/gravity img=$BUILD/img Z S entry kv token boot_uuid root_uuid esp_id opts n
	[[ -s $G/boot.img && -d $G/esp && -s $G/stage1.bin ]] || { echo "run tools/gravity-image.py first" >&2; exit 1; }
	mkdir -p "$img"; find "$img" -mindepth 1 -delete
	# S is the same folder seen from here; in the build root it is /var/tmp/portage/img.
	Z=$img/zip S=$BUILD/tmp/img
	mkdir -p "$Z" "$TOP/home"

	log "Gravity's boot files"
	cp --sparse=always "$G/boot.img" "$img/gravity-boot.img"
	entry=$(dfs "ls /loader/entries" "$img/gravity-boot.img" | grep -oE '[0-9a-f]{32}-[^ ]+\.conf' || :)
	[[ $(wc -w <<<"$entry") == 1 ]] || { echo "expected one boot entry in Gravity's boot.img, found: $entry" >&2; exit 1; }
	entry=${entry%.conf} token=${entry%%-*} kv=${entry#*-}
	dfs "cat /loader/entries/$entry.conf" "$img/gravity-boot.img" > "$img/gravity-entry"
	dfs "cat /grub2/grub.cfg" "$img/gravity-boot.img" > "$img/grub.cfg"
	boot_uuid=$(grep -oE -m1 '[0-9a-f-]{36}' "$G/esp/EFI/fedora/grub.cfg")
	root_uuid=$(grep -oE 'root=UUID=[0-9a-f-]{36}' "$img/gravity-entry" | cut -d= -f3)
	esp_id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["volume_id"])' "$G/info.json")
	cat "$img/gravity-entry"
	# Fail closed on anything this build relies on.
	grep -q 'idle=nop arm64.nowfxt appledrm.hdmi_audio=1' "$img/gravity-entry" || { echo "Gravity changed its kernel options" >&2; exit 1; }
	[[ -n $boot_uuid && -n $root_uuid && $esp_id =~ ^0x[0-9a-fA-F]{8}$ ]] || { echo "could not read Gravity's partition IDs" >&2; exit 1; }
	[[ $(grep -c '### END /etc/grub.d/00_header ###' "$img/grub.cfg") == 1 ]] && grep -q 'load_env' "$img/grub.cfg" &&
		grep -q 'saved_entry' "$img/grub.cfg" && grep -q 'blscfg' "$img/grub.cfg" || { echo "Gravity's grub.cfg changed shape" >&2; exit 1; }
	dfs "stat /grub2/grubenv" "$img/gravity-boot.img" | grep -q 'Type: regular' || { echo "Gravity's /grub2/grubenv is not a plain file" >&2; exit 1; }
	for n in "/vmlinuz-$kv" "/initramfs-$kv.img" "/dtb-$kv"; do
		dfs "stat $n" "$img/gravity-boot.img" | grep -q '^Inode:' || { echo "Gravity's boot.img has no $n" >&2; exit 1; }
	done
	[[ -s $ROOT/usr/lib/modules/$kv/vmlinuz ]] || {
		echo "the kernel package is $(ls "$ROOT/usr/lib/modules"), Gravity's image has $kv: bump sys-kernel/gravity-kernel-bin" >&2; exit 1; }
	cmp "$ROOT/usr/lib/modules/$kv/vmlinuz" <(dfs "cat /vmlinuz-$kv" "$img/gravity-boot.img") ||
		{ echo "kernel $kv here is not the one in Gravity's image" >&2; exit 1; }
	# The Macs this image is for: Gravity's own list for "all", less any Mac whose
	# device tree the kernel lacks (the installer must not offer it there).
	local b boards=()
	for b in $( [[ $BOARD == all ]] && python3 -c 'import json,sys; print(*(json.load(open(sys.argv[1])).get("supported_boards") or ["j713"]))' "$G/info.json" || echo "$BOARD"); do
		if compgen -G "$ROOT/usr/lib/modules/$kv/dtb/apple/*-$b.dtb" >/dev/null; then boards+=("$b")
		elif [[ $BOARD == all ]]; then echo "left out: Gravity lists $b, but its kernel has no device tree for it"
		else echo "the kernel does not support $b" >&2; exit 1; fi
	done
	[[ $BOARD != all || " ${boards[*]} " == *" j713 "* ]] || { echo "the kernel does not support j713" >&2; exit 1; }
	echo "Macs: ${boards[*]}"; echo "${boards[*]}" > "$img/boards.txt"
	opts="idle=nop arm64.nowfxt appledrm.hdmi_audio=1 root=UUID=$root_uuid rootflags=subvol=root rw selinux=0"

	log "Settings"
	cp "$WORK"/image/rootfs/etc/portage/repos.conf/*.conf "$ROOT/etc/portage/repos.conf/"
	cat > "$ROOT/etc/fstab" <<-F
		UUID=$root_uuid  /          btrfs  subvol=root,compress=zstd:1,x-systemd.growfs  0 0
		UUID=$root_uuid  /home      btrfs  subvol=home,compress=zstd:1  0 0
		UUID=$boot_uuid  /boot      ext4   defaults  0 2
		UUID=$(echo "${esp_id#0x}" | tr a-f A-F | sed 's/..../&-/')  /boot/efi  vfat  umask=0077,nofail  0 2
		LABEL=GENTOOLOGS  /boot/logs  vfat  noauto,nofail,umask=0077  0 0
	F
	mkdir -p "$ROOT/etc/kernel" "$ROOT/boot/logs"
	echo "$opts" > "$ROOT/etc/kernel/cmdline"
	echo "$token" > "$ROOT/etc/kernel/entry-token"

	mounts
	trap unmounts EXIT
	mkdir -p "$S"; find "$S" -mindepth 1 -delete
	inroot depmod -a "$kv"
	inroot gravity-kernel logs-to /var/tmp/portage/img/gentoo-logs.img

	log "m1n1/boot.bin"
	# Our m1n1 and U-Boot, this kernel's device trees, /etc/m1n1.conf: what update-m1n1 does on the Mac.
	find "$ROOT/boot" -mindepth 1 -maxdepth 1 ! -name logs -exec rm -rf {} +
	cp -r "$ROOT/usr/lib/modules/$kv/dtb" "$ROOT/boot/dtb"
	inroot update-m1n1 /var/tmp/portage/img/boot.bin
	rm -rf "$ROOT/boot/dtb"
	python3 "$WORK/tools/bootbin.py" "$S/boot.bin" "$G/esp/m1n1/boot.bin" "$(stat -c %s "$ROOT/usr/lib/gravity-boot/m1n1.bin")"

	log "Stage 1 m1n1"
	mkdir -p "$OUT/boot"
	cp "$G/stage1.bin" "$OUT/boot/m1n1.bin"
	python3 "$WORK/sys-boot/gravity-boot-bin/files/m1n1_patch.py" console "$OUT/boot/m1n1.bin"
	(cd "$OUT/boot" && sha256sum m1n1.bin > m1n1.bin.sha256)

	log "Log partition"
	# Apple's NVMe drives use 4096-byte sectors. Linux will not mount a FAT
	# filesystem whose sectors are smaller than the disk's, so this one uses 4096.
	truncate -s 320M "$S/logs.img"
	inroot mkfs.vfat -F 32 -S 4096 -s 1 -n GENTOOLOGS /var/tmp/portage/img/logs.img
	inroot grub-editenv /var/tmp/portage/img/grub.env create
	inroot fsck.vfat -n /var/tmp/portage/img/logs.img
	# The same filesystem with 512-byte sectors, as the earlier images had, to compare below.
	truncate -s 320M "$S/old.img"; inroot mkfs.vfat -F 32 -n OLDLOGS /var/tmp/portage/img/old.img >/dev/null || :
	unmounts
	trap - EXIT
	local loop mnt=$img/mnt; mkdir -p "$mnt"
	loop=$(losetup -f --show -b 4096 "$S/logs.img")
	mount -t vfat "$loop" "$mnt"
	cp "$S/grub.env" "$mnt/grub.env"
	echo "Never started" > "$mnt/stage.txt"
	umount "$mnt"; losetup -d "$loop"
	echo "GENTOOLOGS mounts on a 4096-byte-sector device"
	loop=$(losetup -f --show -b 4096 "$S/old.img")
	if mount -t vfat -o ro "$loop" "$mnt" 2>/dev/null; then umount "$mnt"; echo "note: a 512-byte-sector FAT also mounts there"
	else echo "a 512-byte-sector FAT does not mount on a 4096-byte-sector device: $(dmesg | grep -i fat | tail -1)"; fi
	losetup -d "$loop"; rm -f "$S/old.img"
	mv "$S/logs.img" "$Z/logs.img"

	log "Boot partition"
	cat > "$S/entry" <<-E
		title Gentoo Linux ($kv)
		version $kv
		linux /vmlinuz-$kv
		initrd /gentoo-logs.img /initramfs-$kv.img
		options $opts
		grub_users \$grub_users
		grub_arg --unrestricted
		grub_class gentoo
	E
	python3 - "$img/grub.cfg" <<-'P'
		import sys
		f = sys.argv[1]; s = open(f).read(); a = "### END /etc/grub.d/00_header ###"
		add = """
		# Gentoo: a new kernel gets one try. gravity-kernel sets boot_trial=1 and
		# fallback_entry when it installs one; GRUB counts the try here, and
		# gentoo-boot-ok.service clears both once the system has started.
		if [ -n "${fallback_entry}" ]; then
		  if [ "${boot_trial}" = "1" ]; then
		    set boot_trial=2
		    save_env -f ${config_directory}/grubenv boot_trial
		  elif [ "${boot_trial}" = "2" ]; then
		    set default="${fallback_entry}"
		  fi
		fi
		# Gentoo: tell read-logs.sh in macOS that this start got as far as GRUB.
		search --no-floppy --label GENTOOLOGS --set=gentoologs
		if [ -n "${gentoologs}" ]; then
		  set reached=grub
		  save_env -f (${gentoologs})/grub.env reached
		fi
		"""
		open(f, "w").write(s.replace(a, a + add))
	P
	grep -q 'config_directory' "$img/grub.cfg" || { echo "Gravity's grub.cfg has no config_directory" >&2; exit 1; }
	cp --sparse=always "$img/gravity-boot.img" "$Z/boot.img"
	debugfs -w -f - "$Z/boot.img" >/dev/null <<-X
		rm /loader/entries/$entry.conf
		rm /grub2/grub.cfg
		cd /grub2
		write $img/grub.cfg grub.cfg
		cd /
		write $S/gentoo-logs.img gentoo-logs.img
		cd /loader/entries
		write $S/entry $entry.conf
	X
	dfs "stat /dtb" "$Z/boot.img" | grep -q '^Inode:' || debugfs -w -R "symlink /dtb dtb-$kv" "$Z/boot.img"
	e2fsck -fn "$Z/boot.img" >/dev/null || { echo "boot.img is damaged" >&2; exit 1; }
	dfs "cat /loader/entries/$entry.conf" "$Z/boot.img" | cmp - "$S/entry"
	dfs "cat /grub2/grub.cfg" "$Z/boot.img" | cmp - "$img/grub.cfg"
	dfs "cat /gentoo-logs.img" "$Z/boot.img" | cmp - "$S/gentoo-logs.img"
	cat "$S/entry"

	log "EFI partition"
	cp -r "$G/esp" "$Z/esp"
	cp "$S/boot.bin" "$Z/esp/m1n1/boot.bin"

	log "Root filesystem"
	local d
	for d in var/db/repos var/cache/distfiles var/cache/binpkgs var/cache/binhost var/cache/edb var/tmp tmp var/log/portage usr/share/doc usr/share/gtk-doc root; do
		[[ ! -d $ROOT/$d ]] || find "$ROOT/$d" -mindepth 1 -delete
	done
	rm -f "$ROOT"/var/log/{emerge.log,emerge-fetch.log,dracut.log} "$ROOT"/var/lib/gravity-gentoo/setup-done "$ROOT"/etc/ssh/ssh_host_*
	rm -f "$ROOT/var/lib/systemd/random-seed"
	mkdir -p "$ROOT"/var/{db/repos,cache/{distfiles,binpkgs,binhost,edb},tmp/portage}
	chroot "$ROOT" chown -R portage:portage /var/cache/distfiles /var/tmp/portage 2>/dev/null || :
	: > "$ROOT/etc/machine-id"
	ln -sfn ../run/systemd/resolve/stub-resolv.conf "$ROOT/etc/resolv.conf"
	ln -sfn ../usr/share/zoneinfo/UTC "$ROOT/etc/localtime"
	{ echo "GENTOO_M4_VERSION=$VERSION"; echo "GENTOO_M4_KERNEL=$kv"; echo "GENTOO_M4_GRAVITY_IMAGE=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["name"])' "$G/info.json")"; } > "$ROOT/etc/gentoo-m4-release"
	# Every computer makes its own keys: none may be in a public image. getuto
	# made Portage's keyring here with a private key; gravity-update remakes it.
	rm -rf "$ROOT/etc/portage/gnupg"
	if grep -rlE "BEGIN .*PRIVATE KEY" "$ROOT/etc" "$ROOT/root" || find "$ROOT" -xdev -path "*private-keys-v1.d/*" | grep .; then
		echo "private keys in the image" >&2; exit 1
	fi
	[[ -L $ROOT/etc/portage/make.profile ]] || { echo "Portage's profile link is missing" >&2; exit 1; }
	du -sm "$ROOT" | cut -f1 | xargs echo "installed size (MiB):"
	# Every package and version in the image, for the release's source notice.
	mkdir -p "$OUT"; (cd "$ROOT/var/db/pkg" && printf '%s\n' */*) | sort > "$OUT/packages.txt"
	# The target's own btrfs-progs: this container has none. Left uncompressed
	# here because deflating the whole image in the zip is far smaller.
	LD_LIBRARY_PATH=$ROOT/usr/lib64 "$ROOT/usr/bin/mkfs.btrfs" -q -U "$root_uuid" -L gentoo \
		--rootdir "$TOP" --subvol rw:root --subvol rw:home --shrink "$Z/root.img"
	truncate -s %16384 "$Z/root.img"
	# Check the finished file system, not only the folder it was made from.
	loop=$(losetup -f --show "$Z/root.img"); mkdir -p "$S/rootchk"
	mount -o ro,subvol=root "$loop" "$S/rootchk"
	ls -la "$S/rootchk/etc/portage/make.profile"
	if [[ ! -L $S/rootchk/etc/portage/make.profile ]]; then umount "$S/rootchk"; losetup -d "$loop"; echo "root.img lost Portage's profile link" >&2; exit 1; fi
	umount "$S/rootchk"; losetup -d "$loop"

	log "Package"
	mkdir -p "$OUT"
	python3 - "$Z" "$OUT" "$REPO" "$VERSION" "$esp_id" "$img/boards.txt" "$G/info.json" <<-'P'
		import json, os, sys, zipfile
		src, out, repo, version, esp_id, boards, info = sys.argv[1:]
		gravity = json.load(open(info))
		name = f"gentoo-m4-{version}.zip"
		with zipfile.ZipFile(f"{out}/{name}", "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
		    for d, dirs, files in os.walk(src):
		        dirs.sort()
		        for f in sorted(files):
		            p = os.path.join(d, f)
		            z.write(p, os.path.relpath(p, src))
		size = lambda f: f"{os.path.getsize(os.path.join(src, f))}B"
		L = lambda name, image, **k: {"name": name, "type": "Linux", "size": size(image), "image": image, **k}
		entry = {
		    "name": f"Gentoo Linux KDE, unofficial ({version})", "default_os_name": "Gentoo Linux",
		    "boot_object": "m1n1.bin", "next_object": "m1n1/boot.bin",
		    "package": f"https://github.com/{repo}/releases/download/v{version}/{name}",
		    # Firmware and Macs as Gravity's own image lists them; "all" keeps every Mac it supports.
		    "supported_fw": gravity.get("supported_fw") or ["26.6.2"], "extras": [],
		    "partitions": [
		        {"name": "EFI", "type": "EFI", "size": "524288000B", "format": "fat", "volume_id": esp_id,
		         "copy_firmware": True, "copy_installer_data": True, "source": "esp"},
		        L("Boot", "boot.img"), L("Logs", "logs.img"), L("Root", "root.img", expand=True)]}
		entry["supported_boards"] = open(boards).read().split()
		json.dump({"os_list": [entry]}, open(f"{out}/installer_data.json", "w"), indent=2)
	P
	ls -l "$OUT" "$Z"
}

case ${1:-all} in
	root) build_root ;;
	image) build_image ;;
	all) build_root; build_image ;;
	*) echo "usage: $0 root|image|all" >&2; exit 1 ;;
esac
