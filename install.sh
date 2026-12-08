#!/bin/sh
# Install Gravity Gentoo from macOS on a 13-inch MacBook Air M4.
# Runs Gravity's own installer with this project's image list; the installer
# asks before it touches the disk.
set -eu
REPO=vgs499p/gravity-gentoo
[ "$(uname -s)" = Darwin ] || { echo "Run this from macOS." >&2; exit 1; }
model=$(sysctl -n hw.model)
[ "$model" = Mac16,12 ] || { echo "This image is only for the 13-inch MacBook Air M4 (Mac16,12); this is $model." >&2; exit 1; }
export INSTALLER_DATA="https://github.com/$REPO/releases/latest/download/installer_data.json"
curl -fsSLI "$INSTALLER_DATA" >/dev/null || { echo "Cannot reach $INSTALLER_DATA" >&2; exit 1; }
script=$(curl -fsSL https://install.gravitylinux.org)
exec sh -c "$script"
