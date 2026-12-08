#!/usr/bin/env python3
"""Publish a Portage PKGDIR as the flat GitHub release "binhost".

usage: binhost.py PKGDIR OWNER/REPO [--dry-run OUTDIR]
Packages go up first and the index last, so clients never see an index
entry whose file is missing. Needs: gh (authenticated).
"""
import gzip, json, os, re, shutil, subprocess, sys, tempfile, time
from pathlib import Path

TAG = "binhost"
KEEP = 2  # versions per package (and slot)


def parse(text):
    blocks = [dict(l.split(": ", 1) if ": " in l else (l.rstrip(":"), "") for l in b.splitlines() if l)
              for b in text.strip().split("\n\n")]
    return blocks[0], blocks[1:]


def render(header, entries):
    header = {**header, "PACKAGES": str(len(entries)), "TIMESTAMP": str(int(time.time()))}
    return "\n\n".join("\n".join(f"{k}: {v}" for k, v in b.items()) for b in [header, *entries]) + "\n"


def name(cpv):
    return re.match(r"(.+?)-\d[^/]*$", cpv).group(1)


def gh(*a, **k):
    return subprocess.run(["gh", *a], check=True, text=True, **k)


def main():
    pkgdir, repo = Path(sys.argv[1]), sys.argv[2]
    dry = Path(sys.argv[4]) if "--dry-run" in sys.argv else None
    header, new = parse((pkgdir / "Packages").read_text())
    stage = dry or Path(tempfile.mkdtemp())
    stage.mkdir(parents=True, exist_ok=True)
    for e in new:
        src = pkgdir / e["PATH"]
        # GitHub assets have no directories and allow few characters.
        e["PATH"] = re.sub(r"[^A-Za-z0-9._-]", ".", f"{e['CPV'].split('/')[0]}.{src.name}")
        if (stage / e["PATH"]).exists():
            sys.exit(f"duplicate asset {e['PATH']}")
        shutil.copy2(src, stage / e["PATH"])

    old, assets = [], []
    if not dry:
        r = subprocess.run(["gh", "release", "view", TAG, "-R", repo, "--json", "assets"], capture_output=True, text=True)
        if r.returncode:
            if "not found" not in r.stderr:
                sys.exit(r.stderr)
            gh("release", "create", TAG, "-R", repo, "--prerelease", "--title", "Binary packages",
               "--notes", "Prebuilt Gentoo packages used by emerge. Not for manual download.")
        else:
            assets = [a["name"] for a in json.loads(r.stdout)["assets"]]
            if "Packages" in assets:
                tmp = tempfile.mkdtemp()
                gh("release", "download", TAG, "-R", repo, "-p", "Packages", "-D", tmp)
                old = parse(Path(tmp, "Packages").read_text())[1]

    fresh = {e["PATH"] for e in new}
    merged = sorted(new + [e for e in old if e["PATH"] not in fresh and e["PATH"] in assets],
                    key=lambda e: int(e.get("BUILD_TIME", 0)), reverse=True)
    count, keep = {}, []
    for e in merged:
        slot = "" if "gravity-kernel" in e["CPV"] else e.get("SLOT", "0").split("/")[0]
        k = (name(e["CPV"]), slot)
        count[k] = count.get(k, 0) + 1
        if count[k] <= KEEP:
            keep.append(e)
    keep.sort(key=lambda e: e["CPV"])
    (stage / "Packages").write_text(render(header, keep))
    with open(stage / "Packages.gz", "wb") as f:
        f.write(gzip.compress((stage / "Packages").read_bytes()))
    print(f"{len(new)} new, {len(keep)} in index")
    if dry:
        return
    up = [str(stage / p) for p in sorted(fresh)]
    for i in range(0, len(up), 10):
        gh("release", "upload", TAG, "-R", repo, "--clobber", *up[i:i + 10])
    gh("release", "upload", TAG, "-R", repo, "--clobber", str(stage / "Packages.gz"), str(stage / "Packages"))
    live = {e["PATH"] for e in keep} | {"Packages", "Packages.gz"}
    for a in assets:
        if a not in live:
            gh("release", "delete-asset", TAG, a, "-R", repo, "--yes")


main()
