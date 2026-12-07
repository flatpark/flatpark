#!/usr/bin/env python3
import hashlib
import json
import urllib.request

API = "https://api.github.com/repos/Antux912012/Valinor/releases/latest"
ASSET = "io.github.antux912012.Valinor-flatpak-x86_64.tar.gz"

req = urllib.request.Request(API, headers={"User-Agent": "flatpark-resolver"})
with urllib.request.urlopen(req) as resp:
    rel = json.load(resp)

version = rel["tag_name"].lstrip("v")
for asset in rel.get("assets", []):
    if asset["name"] == ASSET:
        url = asset["browser_download_url"]
        size = asset["size"]
        h = hashlib.sha256()
        with urllib.request.urlopen(url) as dl:
            while chunk := dl.read(65536):
                h.update(chunk)
        print(json.dumps({"version": version, "url": url, "sha256": h.hexdigest(), "size": size}))
        break
