# Runs in the initramfs beside everything else: nothing waits for it and it cannot stop the boot.
L=/dev/disk/by-label/GENTOOLOGS M=/run/gentoologs-initrd
if [ "$1" = stop ]; then
	[ -e /run/gentoologs-n ] && dmesg > "$M/boot-$(cat /run/gentoologs-n)-1-kernel.txt" 2>&1
	umount $M; exit 0
fi
i=0
while [ ! -e $L ]; do i=$((i+1)); [ $i -gt 600 ] && exit 0; sleep 0.2; done
modprobe vfat; mkdir -p $M
mount -t vfat -o sync,nodev,noexec $L $M || exit 0
n=$(cat $M/count.txt 2>/dev/null); case $n in ''|*[!0-9]*) n=0;; esac
n=$((n+1)); echo $n > $M/count.txt; echo $n > /run/gentoologs-n
# Keep the last 8 boots.
rm -f $M/boot-$((n-8))-*.txt
echo "Linux started (boot $n)" > $M/stage.txt
cp /usr/lib/gravity-gentoo/grubenv-linux $M/grub.env
while :; do
	dmesg > $M/boot-$n-1-kernel.txt 2>&1
	journalctl -b --no-pager -o short-monotonic > $M/boot-$n-2-initramfs.txt 2>&1
	sleep 2
done
