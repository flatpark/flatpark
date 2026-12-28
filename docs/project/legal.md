---
description: What FlatPark collects (almost nothing) and the terms for the packaged apps.
order: 9
---

# Privacy & terms

## Privacy

FlatPark's website is a static site. It sets **no cookies**, runs **no
analytics**, and has **no accounts**. There is nothing to sign in to, and we
do not track you.

When you install or update an app, two servers are involved:

- **FlatPark's repository**, served by Cloudflare (Pages and R2), holds the
  small Flatpak package: the signed metadata and the files around the app.
  Cloudflare sees your IP address, like any web server, and may keep standard,
  short-lived access logs for abuse prevention.
- **The app itself** is downloaded straight from the developer's own servers,
  not through FlatPark. The developer sees your IP address too, and their
  privacy policy applies.

FlatPark doesn't collect IP addresses or other personal information itself,
and sells nothing.

To show how many people install each app, FlatPark counts repository downloads.
The count is taken on Cloudflare, where the repository is hosted on R2: a
Cloudflare Worker in front of the repository records one row per download in
Cloudflare's Analytics Engine as the request passes through. FlatPark doesn't
capture or store IP addresses. Each row holds only the Flatpak ref, commit and
previous commit if this is an update, along with client and distribution
versions, architecture, country, network provider and response status. It
stores no raw user agent, and nothing finer than the country for location.
The public counts exclude downloads from known cloud and CI networks using the
network's autonomous system number (ASN). The daily totals are public at
[dl.flatpark.org/stats/](https://dl.flatpark.org/stats/totals.json).

## Terms

FlatPark's own code is provided **as is, without warranty of any kind**. FlatPark
only repackages official downloads. It does **not** license the packaged
applications. Each application remains the property of its vendor, is governed by
that vendor's own license, and is fetched from the vendor's official source at
install time.

Trademarks and brand names belong to their respective owners; their use here is
for identification only and does not imply endorsement. If you believe an app is
listed in error, see the [de-listing process](policies.md) or open an issue.
