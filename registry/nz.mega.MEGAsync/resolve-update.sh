#!/usr/bin/env bash
# Update resolver for MEGAsync.
#
# MEGA publishes no self-contained Linux build: its Linux packages live in
# per-distribution repositories on mega.nz and run only on the Qt of the
# distribution they were built for. The package pins MEGA's Fedora build and
# the Fedora packages it needs from the same Fedora release:
#   - megasync: the newest build in MEGA's Fedora_<N> repository (repodata);
#   - Qt 6 and the libraries org.freedesktop.Platform lacks: the newest build
#     in Koji's f<N>-updates tag (stable updates plus the release itself), at
#     its permanent kojipkgs URL, so a pin never disappears from a mirror.
# Prints JSON on stdout (logs on stderr), one source per package per arch.
#
# The version is megasync's; MEGA re-rolls a build as release 2.1, 3.1, ... of
# the same version, and that revision is appended (7.0.0-2) so it is re-pinned.
# The Fedora pins are refreshed with each MEGAsync release, not on their own.
#
# When Fedora <N> nears its end of life and MEGA has a Fedora_<N+1> repository,
# bump FEDORA here and the comment in the manifest.
set -euo pipefail

FEDORA=45

exec python3 - "$FEDORA" <<'PY'
import re, subprocess, sys, urllib.request, xmlrpc.client
import xml.etree.ElementTree as ET
from datetime import datetime, timezone

fedora = sys.argv[1]
arches = {"x86_64": "x86_64", "aarch64": "aarch64"}
# Binary package -> the Koji package (source RPM) that builds it.
fedora_pkgs = {
    "qt6-qtbase": "qt6-qtbase",
    "qt6-qtbase-gui": "qt6-qtbase",
    "qt6-qtdeclarative": "qt6-qtdeclarative",
    "qt6-qtsvg": "qt6-qtsvg",
    "qt6-qtimageformats": "qt6-qtimageformats",
    "qt6-qtscxml": "qt6-qtscxml",
    "qt6-qtwayland": "qt6-qtwayland",
    "openssl-libs": "openssl",
    "double-conversion": "double-conversion",
    "libb2": "libb2",
    "krb5-libs": "krb5",
    "keyutils-libs": "keyutils",
}

def log(*a): print(*a, file=sys.stderr)
def get(url): 
    with urllib.request.urlopen(url, timeout=60) as r: return r.read()
def vkey(v): return [int(x) if x.isdigit() else x for x in re.split(r"[.\-]", v)]

ns = {"c": "http://linux.duke.edu/metadata/common", "r": "http://linux.duke.edu/metadata/repo"}
repo = f"https://mega.nz/linux/repo/Fedora_{fedora}/"
repomd = ET.fromstring(get(repo + "repodata/repomd.xml"))
href = repomd.find("r:data[@type='primary']/r:location", ns).get("href")
raw = get(repo + href)
if href.endswith(".zst"):
    raw = subprocess.run(["zstd", "-dcq"], input=raw, stdout=subprocess.PIPE, check=True).stdout
elif href.endswith(".gz"):
    import gzip; raw = gzip.decompress(raw)
primary = ET.fromstring(raw)

sources, mega = [], {}
for p in primary.findall("c:package", ns):
    if p.find("c:name", ns).text != "megasync": continue
    arch = p.find("c:arch", ns).text
    if arch not in arches: continue
    v = p.find("c:version", ns)
    key = vkey(v.get("ver")) + [0] + vkey(v.get("rel"))
    if arch not in mega or key > mega[arch][0]:
        mega[arch] = (key, v.get("ver"), v.get("rel"), p)
if set(mega) != set(arches):
    sys.exit(f"megasync missing for {set(arches) - set(mega)} in {repo}")
vers = {(m[1], m[2]) for m in mega.values()}
if len(vers) != 1:
    sys.exit(f"megasync versions differ between arches: {vers}")
ver, rel = vers.pop()
for arch, (_, _, _, p) in mega.items():
    sources.append({
        "filename": "megasync.rpm", "arch": arch,
        "url": repo + p.find("c:location", ns).get("href").lstrip("./"),
        "sha256": p.find("c:checksum[@type='sha256']", ns).text,
        "size": int(p.find("c:size", ns).get("package")),
    })
built = int(mega["x86_64"][3].find("c:time", ns).get("build"))
date = datetime.fromtimestamp(built, timezone.utc).strftime("%Y-%m-%d")

koji = xmlrpc.client.ServerProxy("https://koji.fedoraproject.org/kojihub")
latest = {}
for src in sorted(set(fedora_pkgs.values())):
    b = koji.getLatestBuilds(f"f{fedora}-updates", {"package": src, "__starstar": True})
    if not b: sys.exit(f"no build of {src} in f{fedora}-updates")
    latest[src] = (b[0]["version"], b[0]["release"])
for name, src in fedora_pkgs.items():
    v, r = latest[src]
    for arch in arches:
        sources.append({
            "filename": f"{name}.rpm", "arch": arch,
            "url": f"https://kojipkgs.fedoraproject.org/packages/{src}/{v}/{r}/{arch}/{name}-{v}-{r}.{arch}.rpm",
        })

revision = rel.split(".")[0]
version = ver if revision == "1" else f"{ver}-{revision}"
log(f"resolved MEGAsync {version} ({date}) from Fedora_{fedora}; Qt {latest['qt6-qtbase'][0]}-{latest['qt6-qtbase'][1]}")
import json
print(json.dumps({"version": version, "releaseDate": date, "sources": sources}, indent=2))
PY
