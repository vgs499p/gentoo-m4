#!/bin/sh
# In macOS: open Gravity's own installer with the Gentoo image. The installer
# asks before it changes the disk; nothing here touches it.
#   curl -fsSL https://raw.githubusercontent.com/vgs499p/gentoo-m4/vVERSION/install.sh | sh
# Each release's own copy of this file names that release below, so the image,
# its catalog and its first-stage boot loader always match.
if true; then   # so nothing runs if only half of this arrives
	set -eu
	repo=${GENTOO_M4_REPO:-vgs499p/gentoo-m4}
	tag=${GENTOO_M4_TAG:-}   # set by the release
	[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS." >&2; exit 1; }
	if [ -z "$tag" ]; then
		tag=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$repo/releases/latest") || :
		tag=${tag##*/tag/}
		case $tag in v[0-9]*) ;; *) echo "No release found in $repo. Run a release's own install.sh." >&2; exit 1 ;; esac
	fi
	model=$(sysctl -n hw.model)
	[ "$(uname -m)" = arm64 ] || { echo "This needs a Mac with Apple silicon." >&2; exit 1; }
	case $tag in
		*-all-experimental)   # one image for every Mac Gravity supports; untested beyond the M4 Air
			[ "$model" = Mac16,12 ] || echo "Warning: Gentoo has not been tested on this Mac ($model). Gravity's installer lists it only if Gravity supports it." >&2 ;;
		*-experimental) ;;    # built for one other Mac on purpose
		*) [ "$model" = Mac16,12 ] || [ "$repo" != vgs499p/gentoo-m4 ] ||
			{ echo "This image is only for the 13-inch MacBook Air M4; this is $model." >&2; exit 1; } ;;
	esac
	export INSTALLER_DATA="https://github.com/$repo/releases/download/$tag/installer_data.json"
	export REPO_BASE="https://raw.githubusercontent.com/$repo/$tag"   # boot/m1n1.bin, the first stage, as built for this release
	for u in "$INSTALLER_DATA" "$REPO_BASE/boot/m1n1.bin.sha256"; do
		curl -fsSL -o /dev/null "$u" || { echo "Cannot reach $u" >&2; exit 1; }
	done
	echo "Installing Gentoo Linux $tag from $repo."
	script=$(curl -fsSL https://install.gravitylinux.org)
	sh -c "$script" gravity-install --update
	exec caffeinate -dis "/Applications/Gravity Installer.app/Contents/Resources/launch.sh" --catalog "$INSTALLER_DATA" --repository "$REPO_BASE" "$@"
fi
