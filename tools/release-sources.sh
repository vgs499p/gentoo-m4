#!/bin/bash
# release-sources.sh TAG [ESP]: attach the source code for release TAG to it.
#   TAG is an image release (vVERSION) or "binhost".
#   ESP is the image's EFI partition folder, if already at hand (image builds).
# Needs: gh (GH_TOKEN), git history, curl, python3, unzip, binutils (strings), docker for binhost.
set -euo pipefail
[[ -n ${SOURCES_TRACE:-} ]] && set -x
tag=$1 esp=${2:-}
repo=${GITHUB_REPOSITORY:-vgs499p/gentoo-m4}
here=$(cd "$(dirname "$0")/.." && pwd)
work=${RUNNER_TEMP:-/tmp}/sources-$tag
rm -rf "$work"; mkdir -p "$work/out"
# Older ebuilds are looked up in history.
[[ $(git -C "$here" rev-parse --is-shallow-repository) == false ]] || git -C "$here" fetch -q --unshallow origin
dl() { gh release download "$tag" -R "$repo" -p "$1" -D "$work" --clobber 2>/dev/null; }

if [[ $tag == binhost ]]; then
	dl Packages
	awk '/^CPV:/{c=$2} /^REPO:/{print c"::"$2}' "$work/Packages" | sort -u > "$work/out/packages.txt"
	commit=$(git -C "$here" rev-parse HEAD)
	python3 "$here/tools/sources.py" "$work/out" "$work/out/packages.txt" "$commit" --name "the binary packages in the binhost release"
	# Packages compiled here: their distfiles.
	mapfile -t built < <(grep -vE '^(sys-kernel/gravity-kernel-bin|sys-boot/gravity-boot-bin|media-sound/beatdropd-bin|media-plugins/triforce-lv2-bin|media-libs/gravity-flatpak-graphics-bin|sys-apps/gravity-platform-bin|sys-apps/gravity-meta|sys-apps/gravity-tools)-[0-9]' "$work/out/packages.txt" | sed 's/::.*//')
	docker run --rm --privileged -v "$here:/work:ro" -v "$work:/out" gentoo/stage3:arm64-desktop-systemd \
		bash /work/image/fetch-sources.sh "${built[@]}"
	sudo chown -R "$USER" "$work" 2>/dev/null || :
	{
		echo
		echo "Source archives (distfiles) of the packages compiled for this binhost, attached:"
		ls "$work/distfiles" | sed 's/^/- /'
		if [[ -s $work/missing.txt ]]; then
			echo "Gentoo no longer has the ebuilds of these, so their archives are on Gentoo's mirrors only:"
			sed 's/^/- /' "$work/missing.txt"
		fi
	} >> "$work/out/SOURCES.txt"
	mv "$work"/distfiles/* "$work/out/"
else
	dl PROVENANCE.txt
	commit=$(grep -oE 'from commit [0-9a-f]{40}' "$work/PROVENANCE.txt" | awk '{print $3}')
	run=$(grep -oE 'actions/runs/[0-9]+' "$work/PROVENANCE.txt" | cut -d/ -f3)
	[[ -n $commit && -n $run ]] || { echo "cannot read $tag's PROVENANCE.txt" >&2; exit 1; }
	git -C "$here" cat-file -e "$commit^{commit}" || git -C "$here" fetch -q origin "$commit"
	if dl packages.txt; then
		cp "$work/packages.txt" "$work/out/packages.txt"
	else
		# Older releases: what the build log says was installed on top of the stage3.
		job=$(gh api "repos/$repo/actions/runs/$run/jobs" --jq '.jobs[0].id')
		curl -fsSL -H "Authorization: Bearer $GH_TOKEN" "https://api.github.com/repos/$repo/actions/jobs/$job/logs" > "$work/build.log"
		{
			echo "# Packages installed by $tag's build on top of Gentoo's stage3:"
			{ grep -oE 'stage3-arm64-desktop-systemd-[0-9TZ]+' "$work/build.log" || :; } | sort -u | sed 's/^/# /'
			grep -oE '>>> Installing \([0-9]+ of [0-9]+\) [^ ]+::[a-z0-9_-]+' "$work/build.log" | awk '{print $NF}' | sort -u
		} > "$work/out/packages.txt"
	fi
	if [[ -z $esp ]]; then
		zip=$(gh release view "$tag" -R "$repo" --json assets --jq '.assets[].name' | grep -E '^gentoo-m4-.*\.zip$')
		dl "$zip"
		unzip -q "$work/$zip" 'esp/*' -d "$work/zip"
		rm -f "$work/$zip"
		esp=$work/zip/esp
	fi
	python3 "$here/tools/sources.py" "$work/out" "$work/out/packages.txt" "$commit" --stage1 --esp "$esp" \
		--name "Gentoo Linux for Apple silicon Macs, $tag"
fi

(cd "$work/out" && ls | grep -vx SOURCES-SHA256SUMS | xargs -d '\n' sha256sum > SOURCES-SHA256SUMS)
ls -l "$work/out"
gh release upload "$tag" -R "$repo" --clobber "$work"/out/*
