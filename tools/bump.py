#!/usr/bin/env python3
"""Move the recipes to Gravity's newest published packages.

Reads Gravity's COPR index and source pins, checks every RPM against the
index checksum and Gravity's signing key, then rewrites ebuilds + Manifests.
Changed packages are printed one per line (category/name-version).
Needs: python3, rpmkeys (package "rpm").
"""
import gzip, hashlib, json, os, re, subprocess, sys, tempfile, time, urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COPR = "https://download.copr.fedorainfracloud.org/results/adevwithanidea/gravity/fedora-44-aarch64/"
PINS = "https://raw.githubusercontent.com/GravityLinux/packages/main/sources.json"
KEY = ROOT / "tools/RPM-GPG-KEY-gravity"
NS = {"c": "http://linux.duke.edu/metadata/common", "r": "http://linux.duke.edu/metadata/repo",
      "rpm": "http://linux.duke.edu/metadata/rpm"}
KEEP_KERNELS = 2


def get(url):
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "gentoo-m4-bump"}), timeout=120) as r:
                return r.read()
        except OSError:
            if attempt == 3:
                raise
            time.sleep(5 * 2 ** attempt)


def load_index():
    """name -> newest {ver, rel, href, sha256, file} for this architecture."""
    repomd = ET.fromstring(get(COPR + "repodata/repomd.xml"))
    node = repomd.find("r:data[@type='primary']", NS)
    raw = get(COPR + node.find("r:location", NS).get("href"))
    want = node.find("r:checksum", NS)
    if hashlib.new(want.get("type"), raw).hexdigest() != want.text:
        sys.exit("COPR index checksum mismatch")
    best = {}
    for p in ET.fromstring(gzip.decompress(raw)).findall("c:package", NS):
        if p.find("c:arch", NS).text not in ("aarch64", "noarch"):
            continue
        v = p.find("c:version", NS)
        e = dict(name=p.find("c:name", NS).text, ver=v.get("ver"), rel=v.get("rel"),
                 built=int(p.find("c:time", NS).get("build")), sha=p.find("c:checksum", NS).text,
                 href=p.find("c:location", NS).get("href"))
        e["file"] = e["href"].rsplit("/", 1)[1]
        e["provides"] = {x.get("name"): x.get("ver") for x in p.findall("c:format/rpm:provides/rpm:entry", NS)}
        best.setdefault(e["name"], []).append(e)
    for v in best.values():
        v.sort(key=lambda e: e["built"], reverse=True)
    return best


class Signatures:
    def __init__(self):
        self.db = tempfile.mkdtemp()
        subprocess.run(["rpmkeys", "--dbpath", self.db, "--import", str(KEY)], check=True)

    def check(self, path):
        r = subprocess.run(["rpmkeys", "--dbpath", self.db, "--checksig", path], capture_output=True, text=True, env={**os.environ, "LC_ALL": "C"})
        if r.returncode or not re.search(r"signatures OK\s*$", r.stdout):
            sys.exit(f"RPM signature check failed: {r.stdout}{r.stderr}")


def dist(name, data):
    return f"DIST {name} {len(data)} BLAKE2B {hashlib.blake2b(data).hexdigest()} SHA512 {hashlib.sha512(data).hexdigest()}"


def fetch_rpm(e, sigs):
    data = get(COPR + e["href"])
    if hashlib.sha256(data).hexdigest() != e["sha"]:
        sys.exit(f"{e['file']}: checksum differs from the index")
    with tempfile.NamedTemporaryFile(suffix=".rpm") as f:
        f.write(data); f.flush()
        sigs.check(f.name)
    return dist(e["file"], data)


def vkey(path):
    return [int(x) for x in re.findall(r"\d+", path.stem)]


def current(cp):
    return sorted((ROOT / cp).glob("*.ebuild"), key=vkey)[-1]


def getvar(text, name):
    return re.search(rf'^{name}="([^"]*)"', text, re.M).group(1)


def rewrite(cp, version, variables, dists, drop, keep=1):
    """New ebuild from the newest old one; swap Manifest lines."""
    d, pn = ROOT / cp, cp.split("/")[1]
    old = current(cp)
    text = old.read_text()
    for k, v in variables.items():
        text, n = re.subn(rf'^{k}="[^"]*"', f'{k}="{v}"', text, flags=re.M)
        if n != 1:
            sys.exit(f"{cp}: {k} not found")
    (d / f"{pn}-{version}.ebuild").write_text(text)
    for e in sorted(d.glob("*.ebuild"), key=vkey)[:-keep]:
        e.unlink()
    manifest = d / "Manifest"
    lines = [l for l in manifest.read_text().splitlines() if not drop(l.split()[1])]
    manifest.write_text("\n".join(sorted(set(lines + dists), key=lambda l: l.split()[1])) + "\n")
    print(f"{cp}-{version}")


def gentoo_ver(ver):
    """26.3.0~devel -> 26.3.0_pre: Gentoo versions have no "~"."""
    v = re.sub(r"~(devel|git[0-9a-z]*|pre[0-9]*)$", "_pre", ver)
    v = re.sub(r"~rc([0-9]*)$", r"_rc\1", v)
    if not re.fullmatch(r"[\d.]+(_pre|_rc\d*)?", v):
        sys.exit(f"unexpected version {ver}")
    return v


def relnum(rel):
    return re.match(r"\d+", rel).group(0)


def main():
    index, pins, sigs = load_index(), json.loads(get(PINS)), Signatures()
    newest = lambda n: index[n][0]

    # Kernel: the newest build whose four parts are all published.
    cp = "sys-kernel/gravity-kernel-bin"
    parts = ["kernel-16k-core", "kernel-16k-modules-core", "kernel-16k-modules", "kernel-16k-modules-extra"]
    for core in index[parts[0]]:
        rpms = [next((e for e in index[p] if (e["ver"], e["rel"]) == (core["ver"], core["rel"])), None) for p in parts]
        if all(rpms):
            break
    else:
        sys.exit("no complete kernel in COPR")
    pv = f"{core['ver']}_p{relnum(core['rel'])}"
    if not re.fullmatch(r"[\d.]+_p\d+", pv):
        sys.exit(f"unexpected kernel version {core['ver']}-{core['rel']}")
    cur = current(cp)
    if [int(x) for x in re.findall(r"\d+", pv)] > vkey(cur)[-len(re.findall(r"\d+", pv)):]:
        dists = [fetch_rpm(e, sigs) for e in rpms]
        kept = sorted((ROOT / cp).glob("*.ebuild"), key=vkey)[-(KEEP_KERNELS - 1):]
        alive = [f"{getvar(k.read_text(), 'KVER')}-{getvar(k.read_text(), 'KREL')}." for k in kept]
        rewrite(cp, pv, {"KVER": core["ver"], "KREL": core["rel"]}, dists,
                drop=lambda f: not any(a in f for a in alive), keep=KEEP_KERNELS)

    # Packages that repack one or more RPMs.
    today = time.strftime("%Y%m%d", time.gmtime())
    single = lambda e: f"{e['ver']}_p{relnum(e['rel'])}"
    m1n1, uboot, beat = newest("gravity-bootloader"), newest("uboot-images-armv8"), newest("beatdropd")
    repack = [
        ("sys-boot/gravity-boot-bin", f"{single(m1n1)}_p{relnum(uboot['rel'])}", {"M1N1_RPM": m1n1, "UBOOT_RPM": uboot}),
        ("media-sound/beatdropd-bin", single(beat), {"RPM": beat}),
        ("sys-apps/gravity-platform-bin", today, {
            "REMIX_RPM": newest("gravity-remix-scripts"), "AUDIO_RPM": newest("gravity-audio"), "AVDFW_RPM": newest("avd-fw"),
            "VA_RPM": newest("asahi-va-driver"), "MESACONF_RPM": newest("gravity-platform-metapackage-mesa")}),
    ]
    for cp, pv, rpms in repack:
        text = current(cp).read_text()
        if all(getvar(text, k) == e["file"] for k, e in rpms.items()):
            continue
        rewrite(cp, pv, {k: e["file"] for k, e in rpms.items()}, [fetch_rpm(e, sigs) for e in rpms.values()], drop=lambda f: True)

    # Packages built from a pinned commit.
    cp, ref = "sys-apps/gravity-scripts", pins["gravity-scripts"]["ref"]
    pv = single(newest("gravity-scripts"))
    if getvar(current(cp).read_text(), "COMMIT") != ref and not (ROOT / cp / f"gravity-scripts-{pv}.ebuild").exists():
        data = get(f"https://github.com/GravityLinux/scripts/archive/{ref}.tar.gz")
        rewrite(cp, pv, {"COMMIT": ref}, [dist(f"gravity-scripts-{pv}.tar.gz", data)], drop=lambda f: True)

    # Flatpak graphics: Gravity's Mesa built for the Flatpak runtimes. Prefer the
    # build from the same Mesa commit as the host drivers.
    cp, ref = "media-libs/gravity-flatpak-graphics-bin", pins["mesa"]["ref"]
    builds = index.get("gravity-flatpak-graphics", [])
    tag = "gravity-flatpak-graphics(git-ref)"
    fp = next((e for e in builds if e["provides"].get(tag) == ref), builds[0] if builds else None)
    if fp is None:
        print("no gravity-flatpak-graphics in COPR", file=sys.stderr)
    elif getvar(current(cp).read_text(), "RPM") != fp["file"]:
        if fp["provides"].get(tag) != ref:
            print(f"{fp['file']} is from Mesa {fp['provides'].get(tag)}, host Mesa is {ref}", file=sys.stderr)
        rewrite(cp, f"{gentoo_ver(fp['ver'])}_p{relnum(fp['rel'])}", {"RPM": fp["file"]}, [fetch_rpm(fp, sigs)],
                drop=lambda f: True)

    cp, ref = "media-libs/mesa", pins["mesa"]["ref"]
    if not all(re.fullmatch(r"[0-9a-f]{40}", p["ref"]) for p in (pins["mesa"], pins["gravity-scripts"])):
        sys.exit("unexpected source pin")
    if getvar(current(cp).read_text(), "COMMIT") != ref:
        ver = get(f"https://raw.githubusercontent.com/GravityLinux/mesa/{ref}/VERSION").decode().strip().split("-")[0]
        data = get(f"https://github.com/GravityLinux/mesa/archive/{ref}.tar.gz")
        rewrite(cp, f"{ver}_p{today}", {"COMMIT": ref}, [dist(f"gravity-mesa-{ref}.tar.gz", data)],
                drop=lambda f: f.startswith("gravity-mesa-"))


main()
