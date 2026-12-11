#!/bin/bash
# In macOS: copy Gentoo's boot logs to your home folder and say how far the
# last start got. It only reads; nothing on the Linux side changes.
#   curl -fsSL https://raw.githubusercontent.com/vgs499p/gentoo-m4/main/read-logs.sh | bash
set -u
[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS."; exit 1; }
[ "$(id -u)" = 0 ] || exec sudo bash -c "$(cat "$0" 2>/dev/null || curl -fsSL https://raw.githubusercontent.com/vgs499p/gentoo-m4/main/read-logs.sh)" read-logs "$@"
home=$(eval echo "~${SUDO_USER:-root}"); dest="$home/gentoo-logs-$(date +%Y%m%d-%H%M%S)"; tmp=$(mktemp -d); found=
for p in $(diskutil list disk0 | awk '/Linux Filesystem/{print $NF}'); do
	# The log partition starts with a FAT boot sector labelled GENTOOLOGS.
	dd if="/dev/r$p" bs=4096 count=1 2>/dev/null | grep -aq GENTOOLOGS || continue
	found=1; mkdir -p "$dest"
	# macOS won't mount a Linux-type partition, so copy it and open the copy.
	dd if="/dev/r$p" of="$tmp/logs.img" bs=1m 2>/dev/null
	m=$(hdiutil attach -readonly -nobrowse -imagekey diskimage-class=CRawDiskImage "$tmp/logs.img" 2>/dev/null | grep -o '/Volumes/.*') || m=
	if [ -n "$m" ]; then
		cp "$m"/*.txt "$m"/grub.env "$dest/" 2>/dev/null; hdiutil detach -quiet "$m"
	else
		cp "$tmp/logs.img" "$dest/logs.img"
		echo "macOS could not open the log partition; its raw copy is logs.img. Please send that file."
	fi
	break
done
rm -rf "$tmp"
[ -n "$found" ] || { echo "No Gentoo log partition (GENTOOLOGS) found on the internal disk."; exit 1; }
# GRUB writes reached=grub on every start, Linux changes it to reached=linux,
# and a normal shutdown to reached=shutdown.
reached=$(grep -a '^reached=' "$dest/grub.env" 2>/dev/null | cut -d= -f2)
{ echo "Last start reached: ${reached:-nothing yet (GRUB never ran)}"; echo "Linux: $(cat "$dest/stage.txt" 2>/dev/null || echo unknown)"; } | tee "$dest/summary.txt"
echo
grub=; [ "$reached" = grub ] && grub=1
if [ "$reached" = linux ]; then echo "The newest boot-*.txt files show what Linux was doing."
elif [ -n "$grub" ]; then echo "It stopped after GRUB, before Linux could write anything: photograph the screen."
elif [ "$reached" = shutdown ]; then echo "The last start shut down normally. If the Mac then stopped before GRUB, in m1n1 or U-Boot, photograph the screen, which shows m1n1's text."
elif [ -s "$dest/grub.env" ]; then echo "It stopped before GRUB, in m1n1 or U-Boot: photograph the screen, which shows m1n1's text."; fi
[ -z "${SUDO_USER:-}" ] || chown -R "$SUDO_USER" "$dest"
echo "Saved in $dest"
