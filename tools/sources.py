#!/usr/bin/env python3
"""sources.py OUT PACKAGES COMMIT: gather the source code for the binaries we publish.

PACKAGES is a list of category/name-version lines (what a release or the binhost
holds); COMMIT is the gentoo-m4 commit those packages were built from. For every
package that repacks Gravity's (or Fedora's) RPMs, this finds the RPM's source
package (SRPM) and saves it in OUT, so the source sits next to the binary it
built. It also writes OUT/SOURCES.txt, which says where every other source is.

Options:
  --stage1           the release also ships boot/m1n1.bin (Gravity's first stage
                     with our 4-byte patch): save the patch script next to its source
  --esp DIR          the ESP that the release ships: name the GRUB it carries
  --name TEXT        what these sources are for, for SOURCES.txt
"""
import argparse, hashlib, json, os, re, shutil, struct, subprocess, sys, urllib.parse, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COPR_OWNER, COPR_PROJECT = "adevwithanidea", "gravity"
COPR = f"https://download.copr.fedorainfracloud.org/results/{COPR_OWNER}/{COPR_PROJECT}/fedora-44-aarch64/Packages"
COPR_API = "https://copr.fedorainfracloud.org/api_3/build/list"
KOJI = "https://kojipkgs.fedoraproject.org/packages"
FEDORA = ["https://dl.fedoraproject.org/pub/fedora/linux/releases/44/Everything/aarch64/os/Packages",
          "https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/44/Everything/aarch64/os/Packages"]
UA = {"User-Agent": "gentoo-m4-sources"}

# Packages that repack RPMs, and the ebuild variables naming them.
REPACK = {
    "sys-kernel/gravity-kernel-bin": None,   # four kernel RPMs from KVER/KREL
    "sys-boot/gravity-boot-bin": ["M1N1_RPM", "UBOOT_RPM"],
    "media-sound/beatdropd-bin": ["RPM"],
    "media-plugins/triforce-lv2-bin": ["RPM"],
    "media-libs/gravity-flatpak-graphics-bin": ["RPM"],
    "sys-apps/gravity-platform-bin": ["REMIX_RPM", "AUDIO_RPM", "AVDFW_RPM", "VA_RPM", "MESACONF_RPM"],
}
KERNEL_PARTS = ["kernel-16k-core", "kernel-16k-modules-core", "kernel-16k-modules", "kernel-16k-modules-extra"]


def get(url, rng=None):
    h = dict(UA)
    if rng:
        h["Range"] = f"bytes={rng[0]}-{rng[1]}"
    with urllib.request.urlopen(urllib.request.Request(url, headers=h), timeout=120) as r:
        return r.read()


def save(url, path):
    tmp = path + ".part"
    subprocess.run(["curl", "-fsSL", "--retry", "4", "-A", UA["User-Agent"], "-o", tmp, url], check=True)
    with open(tmp, "rb") as f:
        if f.read(4) != b"\xed\xab\xee\xdb":
            sys.exit(f"{url}: not an RPM")
    os.replace(tmp, path)


def rpm_tags(url):
    """String tags of an RPM's main header, read with ranged requests."""
    def header(b, off):
        if b[off:off + 3] != b"\x8e\xad\xe8":
            sys.exit(f"{url}: bad RPM header")
        n, size = struct.unpack(">II", b[off + 8:off + 16])
        return off + 16 + 16 * n + size, n
    b = get(url, (0, 65535))
    end, _ = header(b, 96)
    start = (end + 7) // 8 * 8
    if len(b) < start + 16:
        b = get(url, (0, start + 65535))
    end, n = header(b, start)
    if len(b) < end:
        b = get(url, (0, end))
    idx, data, tags = start + 16, start + 16 + 16 * n, {}
    for i in range(n):
        tag, typ, off, _ = struct.unpack(">IIII", b[idx + 16 * i:idx + 16 * i + 16])
        if typ in (6, 9):
            tags[tag] = b[data + off:].split(b"\0", 1)[0].decode()
    return tags


def binary_url(rpm):
    if ".gravity." in rpm:
        return [f"{COPR}/{rpm[0].lower()}/{rpm}"]
    return [f"{u}/{rpm[0].lower()}/{rpm}" for u in FEDORA]


def ebuild_text(cpv, commit):
    cat, pf = cpv.split("/")
    pn = re.sub(r"-[0-9].*$", "", pf)
    path = f"{cat}/{pn}/{pf}.ebuild"
    for ref in (commit, "HEAD"):
        r = subprocess.run(["git", "-C", ROOT, "show", f"{ref}:{path}"], capture_output=True, text=True)
        if r.returncode == 0:
            return r.stdout
    # Not in either commit: look through history.
    r = subprocess.run(["git", "-C", ROOT, "log", "--all", "--format=%H", "-1", "--", path], capture_output=True, text=True)
    if r.stdout.strip():
        return subprocess.run(["git", "-C", ROOT, "show", f"{r.stdout.strip()}^:{path}"], capture_output=True, text=True, check=True).stdout
    sys.exit(f"no ebuild for {cpv}")


def var(text, name):
    m = re.search(rf'^{name}="([^"]*)"', text, re.M)
    return m.group(1) if m else None


def rpms_of(cpv, commit):
    cp = re.sub(r"-[0-9].*$", "", cpv)
    text = ebuild_text(cpv, commit)
    if REPACK[cp] is None:
        kv, kr = var(text, "KVER"), var(text, "KREL")
        return [f"{p}-{kv}-{kr}.aarch64.rpm" for p in KERNEL_PARTS]
    return [var(text, k) for k in REPACK[cp]]


def copr_srpm(name, srpm):
    nvr = srpm[:-len(".src.rpm")]
    vr = nvr[len(name) + 1:]
    offset, fallback = 0, None
    while True:
        q = urllib.parse.urlencode({"ownername": COPR_OWNER, "projectname": COPR_PROJECT,
                                    "packagename": name, "limit": 100, "offset": offset})
        items = json.loads(get(f"{COPR_API}?{q}")).get("items", [])
        if not items:
            return fallback
        for it in items:
            sp = it.get("source_package") or {}
            u = sp.get("url") or ""
            if os.path.basename(u) == srpm:
                return u
            if u and sp.get("version") and it.get("state") == "succeeded" and \
                    (vr == sp["version"] or vr.startswith(sp["version"] + ".")):
                fallback = fallback or u
        offset += len(items)


def koji_srpm(name, srpm):
    nvr = srpm[:-len(".src.rpm")]
    ver, rel = nvr[len(name) + 1:].rsplit("-", 1)
    return f"{KOJI}/{name}/{ver}/{rel}/src/{srpm}"


def find_srpm(srpm):
    name = srpm[:-len(".src.rpm")].rsplit("-", 2)[0]
    tries = []
    if ".gravity" in srpm:
        u = copr_srpm(name, srpm)
        if u:
            tries.append(u)
    tries.append(koji_srpm(name, srpm))
    for u in tries:
        r = subprocess.run(["curl", "-fsIL", "-o", "/dev/null", "-A", UA["User-Agent"], u])
        if r.returncode == 0:
            return u
    sys.exit(f"cannot find the source package {srpm} (tried {', '.join(tries)})")


def grub_of(esp):
    found = []
    for d, _, files in os.walk(esp):
        for f in files:
            if f.lower().startswith(("grub", "shim")) and f.lower().endswith(".efi"):
                p = os.path.join(d, f)
                s = subprocess.run(["strings", "-n", "6", p], capture_output=True, text=True).stdout
                nvr = sorted(set(re.findall(r"\b(?:grub2|shim)-[0-9][0-9.]*-[0-9][0-9A-Za-z._]*\.fc[0-9]+\b", s)))
                ver = sorted(set(re.findall(r"GRUB[ -]+(?:version +)?[0-9]+\.[0-9]+[0-9A-Za-z.~+-]*", s)))[:3]
                found.append((os.path.relpath(p, esp), hashlib.sha256(open(p, "rb").read()).hexdigest(), nvr, ver))
    return found


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out"); ap.add_argument("packages"); ap.add_argument("commit")
    ap.add_argument("--stage1", action="store_true"); ap.add_argument("--esp"); ap.add_argument("--name", default="")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    cpvs = sorted({l.split("::")[0].strip() for l in open(a.packages) if l.strip() and "/" in l})

    lines, srpms = [], {}
    for cpv in cpvs:
        cp = re.sub(r"-[0-9].*$", "", cpv)
        if cp not in REPACK:
            continue
        for rpm in rpms_of(cpv, a.commit):
            src = None
            for u in binary_url(rpm):
                try:
                    src = rpm_tags(u).get(1044)
                    break
                except Exception as e:   # try the next mirror
                    err = e
            if not src:
                sys.exit(f"cannot read {rpm}: {err}")
            srpms.setdefault(src, []).append(f"{cpv} ({rpm})")
    for srpm, users in sorted(srpms.items()):
        url = find_srpm(srpm)
        path = os.path.join(a.out, srpm)
        if not os.path.exists(path):
            save(url, path)
        print(f"{srpm} <- {url}")
        lines.append(f"- {srpm}\n  from {url}\n  source of: " + "; ".join(users))

    if a.stage1:
        shutil.copy(os.path.join(ROOT, "sys-boot/gravity-boot-bin/files/m1n1_patch.py"), a.out)

    grub = grub_of(a.esp) if a.esp else []
    for _, _, nvrs, _ in grub:
        for nvr in nvrs:
            name = re.match(r"(grub2|shim)", nvr).group(1)
            for u in (copr_srpm(name, nvr + ".src.rpm") if ".gravity" in nvr else None, koji_srpm(name, nvr + ".src.rpm")):
                if u and subprocess.run(["curl", "-fsIL", "-o", "/dev/null", u]).returncode == 0:
                    save(u, os.path.join(a.out, os.path.basename(u)))
                    lines.append(f"- {os.path.basename(u)}\n  from {u}\n  source of: the ESP's {name}")
                    break

    with open(os.path.join(a.out, "SOURCES.txt"), "w") as f:
        w = lambda s="": print(s, file=f)
        w(f"Source code for {a.name or 'these binaries'}")
        w(f"Built from gentoo-m4 commit {a.commit}: https://github.com/vgs499p/gentoo-m4/tree/{a.commit}")
        w()
        w("Each package below repacks RPMs built by Gravity Linux (or Fedora). The source")
        w("package (SRPM) that built each RPM is attached to this release, unchanged:")
        w()
        for l in lines:
            w(l)
        if a.stage1:
            w()
            w("boot/m1n1.bin in this release's tag is Gravity's first-stage m1n1 with one change:")
            w("m1n1_patch.py (attached) turns m1n1's screen text on by replacing 4 bytes. Its")
            w("source is the gravity-bootloader SRPM above (Gravity's m1n1, commit adab5e2) plus")
            w("that script. m1n1 is GPL-2 (Gravity's changes) and MIT (earlier Asahi code).")
            w("Gravity's boot logo inside it is artwork by Cody Ho, CC BY 4.0:")
            w("https://github.com/GravityLinux/artwork")
        if grub:
            w()
            w("The EFI partition is Gravity Linux's, unchanged apart from m1n1/boot.bin. Its")
            w("boot programs (GRUB is GPL-3) are Fedora's / Gravity's builds:")
            for path, sha, nvrs, ver in grub:
                w(f"- {path} sha256 {sha}" + (f" ({', '.join(nvrs)})" if nvrs else "") + (f" [{'; '.join(ver)}]" if ver else ""))
            w("  Fedora's grub2 sources: https://src.fedoraproject.org/rpms/grub2 and")
            w("  https://koji.fedoraproject.org/koji/packageinfo?packageID=grub2")
        w()
        w("Everything else is built from Gentoo's ebuild repository (and this repository's")
        w("own ebuilds). Packages this project compiled itself are in the binhost release,")
        w("whose assets include their source archives (distfiles). Packages taken unchanged")
        w("from Gentoo's own binary packages have their sources on Gentoo's mirrors:")
        w("https://distfiles.gentoo.org/ (see https://www.gentoo.org/downloads/mirrors/).")
        if os.path.exists(os.path.join(a.out, "packages.txt")):
            w("packages.txt lists every package and version in this image.")
    files = sorted(f for f in os.listdir(a.out) if f != "SOURCES-SHA256SUMS")
    with open(os.path.join(a.out, "SOURCES-SHA256SUMS"), "w") as f:
        for n in files:
            f.write(f"{hashlib.sha256(open(os.path.join(a.out, n), 'rb').read()).hexdigest()}  {n}\n")


main()
