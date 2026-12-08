#!/bin/sh
# Install Gravity Gentoo from macOS.
# Built your own in a fork? Run with GENTOO_REPO=you/gravity-gentoo.
# Runs Gravity's own installer with this project's image list; the installer
# asks before it touches the disk.
set -eu
OURS=vgs499p/gravity-gentoo
REPO=${GENTOO_REPO:-$OURS}
[ "$(uname -s)" = Darwin ] || { echo "Run this from macOS." >&2; exit 1; }
model=$(sysctl -n hw.model)
if [ "$REPO" != "$OURS" ]; then
	echo "Experimental: installing the image from $REPO on this $model."
elif [ "$model" != Mac16,12 ]; then
	echo "This image is only for the 13-inch MacBook Air M4; this is $model. See the README to build your own." >&2
	exit 1
fi
export INSTALLER_DATA="https://github.com/$REPO/releases/latest/download/installer_data.json"
curl -fsSLI "$INSTALLER_DATA" >/dev/null || { echo "Cannot reach $INSTALLER_DATA" >&2; exit 1; }
script=$(curl -fsSL https://install.gravitylinux.org)
exec sh -c "$script"
