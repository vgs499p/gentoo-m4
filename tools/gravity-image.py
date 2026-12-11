#!/usr/bin/env python3
"""gravity-image.py OUT: fetch the boot files of Gravity Linux's current KDE image
(its ESP and boot partition, not its multi-GB root) and Gravity's first-stage
m1n1, into OUT/gravity. Prints and records what was fetched in OUT/gravity/info.json.

The image build reuses Gravity's own GRUB, boot partition layout and EFI files
as they are, because that is the boot path known to start on the M4 Air.
"""
import hashlib, io, json, os, shutil, sys, urllib.request, zipfile

CDN = "https://cdn.gravitylinux.org"
out = sys.argv[1]


def req(url, method="GET", headers=None):
    r = urllib.request.Request(url, method=method, headers={"User-Agent": "gentoo-m4-build", **(headers or {})})
    return urllib.request.urlopen(r, timeout=300)


class Remote(io.RawIOBase):
    """A seekable view of a remote file, read with HTTP ranges."""
    def __init__(self, url):
        self.url, self.pos = url, 0
        self.size = int(req(url, "HEAD").headers["Content-Length"])
    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.pos
    def seek(self, off, whence=0):
        self.pos = {0: off, 1: self.pos + off, 2: self.size + off}[whence]
        return self.pos
    def readinto(self, b):
        if self.pos >= self.size:
            return 0
        end = min(self.pos + len(b), self.size) - 1
        data = req(self.url, headers={"Range": f"bytes={self.pos}-{end}"}).read()
        b[:len(data)] = data
        self.pos += len(data)
        return len(data)


catalog = json.load(req(CDN + "/installer/installer_data.json"))
kde = [o for o in catalog["os_list"] if "KDE" in o["name"] and "j713" in o.get("supported_boards", ["j713"])]
if len(kde) != 1:
    sys.exit(f"expected one Gravity KDE image for j713, found {[o['name'] for o in kde]}")
os_ = kde[0]
print("Gravity image:", os_["name"], os_["package"])

g = os.path.join(out, "gravity")
shutil.rmtree(g, ignore_errors=True)
os.makedirs(g)
pkg = os_["package"] if os_["package"].startswith("https://") else f"{CDN}/os/{os_['package']}"
with zipfile.ZipFile(io.BufferedReader(Remote(pkg), 8 << 20)) as z:
    for i in z.infolist():
        if i.is_dir() or not (i.filename == "boot.img" or i.filename.startswith("esp/")):
            continue
        if ".." in i.filename.split("/") or i.filename.startswith("/"):
            sys.exit(f"unsafe path in Gravity's zip: {i.filename}")
        z.extract(i, g)

stage1 = req(CDN + "/boot/m1n1.bin").read()
want = req(CDN + "/boot/m1n1.bin.sha256").read().decode().split()[0]
if hashlib.sha256(stage1).hexdigest() != want:
    sys.exit("Gravity's stage 1 does not match its checksum")
open(os.path.join(g, "stage1.bin"), "wb").write(stage1)

esp = next(p for p in os_["partitions"] if p.get("type") == "EFI")
info = {"name": os_["name"], "package": pkg, "volume_id": esp["volume_id"],
        "supported_fw": os_.get("supported_fw"), "supported_boards": os_.get("supported_boards"), "stage1_sha256": want,
        "boot_img_sha256": hashlib.sha256(open(os.path.join(g, "boot.img"), "rb").read()).hexdigest()}
json.dump(info, open(os.path.join(g, "info.json"), "w"), indent=1)
print(json.dumps(info, indent=1))
