---
description: What an app needs before it can be listed, and when an app already on Flathub can be.
order: 1
---

# Can it be packaged?

Check these before writing anything. An app can be listed when:

- **Upstream publishes an official prebuilt release** at a stable public URL
  that requires no login and can be pinned as extra-data. The app must run on
  Linux and may be extracted from an installer or archive. See the
  [packaging formats and examples](formats/README.md#packaging-formats-and-reference-implementations).
- **Its main feature works inside the sandbox.** It doesn't depend on a host
  toolchain or service the sandbox can't reach, or on a capability Flatpak
  can't grant.
- **It runs on the current runtime** the rest of the catalog uses.
- **It may be downloaded and used**, and has a legitimate purpose. Closed-source
  apps are welcome.
- **It isn't already on Flathub from its own developer** (unless the developer
  asks), and if a third party packages it there, that package is missing a
  feature, has fallen behind or has stopped working
  ([below](#apps-already-on-flathub)).
- **It hasn't been de-listed or declined.** Apps in
  [de-listed apps](../reference/delisted.md) come back only on the condition
  their section names. A developer who [declined](../reference/delisted.md#declined)
  or [didn't back](../reference/delisted.md#upstream-didnt-back-it) the listing
  is not asked again; only their own public yes brings the app back.

The toolkit doesn't matter (Electron and Tauri apps are welcome), the licence
doesn't matter, and neither does how the app was written: an app is judged by
what it does, not by whether someone calls it AI-made
([listing policies](../project/policies.md)).

## Apps already on Flathub

- **The developer publishes it on Flathub themselves** (the app is verified
  there, or upstream maintains the Flathub manifest): we don't package it
  again. If the developer asks us to, we do; the developer decides about their
  own app.
- **A third party packages it on Flathub:** we can package it when that
  package falls short:
  - it is missing or breaks a feature: Enpass on Flathub can't verify the
    browser behind its extension, which ours does
    ([how](permissions.md#declaring-high-risk-permissions));
  - it has fallen far behind upstream, or no longer works at all.

  The reason goes in the PR and in
  [apps also on Flathub](../reference/flathub-overlap.md), and the app's
  description says how our package differs from the Flathub one.
- **An app already on FlatPark whose developer later publishes it on Flathub**
  stays, unless the developer asks for it to be removed.

## For agents

### Checking

- **Flathub:** search [flathub.org](https://flathub.org) by the app's **name**,
  not a guessed id; ids differ more often than expected. Then:

  ```sh
  curl -s -o /dev/null -w '%{http_code}\n' https://flathub.org/api/v2/appstream/<id>   # 404 = not there
  curl -s https://flathub.org/api/v2/verification/<id>/status                         # "verified": true = the developer's
  ```

  A Flathub manifest repository whose commits come from upstream's maintainers
  counts as the developer's own even without the badge.
- **The download:** find the official one, on the vendor's site or the
  project's releases. A mirror, a personal account or a third-party repack
  doesn't qualify. One exception: when the vendor's own links carry a
  signature that expires (so they can't be pinned), a distribution's partner
  repository that carries the vendor's file byte for byte (same sha256) under
  a versioned URL may be used. The resolver still takes the version from the
  vendor's page, and the manifest says why (`cn.wps.linux`).
- **What the payload needs:** inspect its entry point and dependencies. For
  an ELF executable, unpack the payload and run `readelf -d` on the binary
  ([choosing a format](formats/README.md#choosing-the-runtime)).
- **Upstream's tracker:** search its issues for Flatpak and Flathub. A
  maintainer's earlier answer often names the real blocker.

### Maintenance-cost gate

Before packaging, estimate the dependency downloads per architecture. Compare
with the `type: extra-data` sources in a similar app's Flatpak manifest, excluding
the app payload. Use a high count as a cue to check which pins need separate
updates and which must move together.
[Immurok Settings](../../registry/com.immurok.Settings/com.immurok.Settings.yml)
adds one wheel per architecture. [llama.cpp ROCm 10](../../registry/io.github.ggml_org.LlamaCpp.ROCM10/io.github.ggml_org.LlamaCpp.ROCM10.yml)
pins 25 wheels to one ROCm release outside the managed block. A ROCm version
bump needs a review of the whole set.

For Python apps, check transitive dependencies and wheel compatibility on each
target architecture. For PyQt or PySide, check the bindings against the Python
and Qt versions the app will use. If you identify significant maintenance risks,
such as substantial dependency builds, multiple workarounds or recurring
compatibility fixes, pause and ask the packager for a decision before proceeding.
If the packager decides to proceed, record the risks, why proceeding is justified
and the expected upkeep in the PR body and in comments beside the affected
dependencies or resolver logic. Put comments about managed pins above the
managed extra-data block so they survive pin updates.

### What doesn't work in the sandbox

These have stopped listings. When the main feature needs one of them, the app
isn't listed; when only a side feature does, the app can be, and its
description says what doesn't work.

- **A host toolchain or runtime as the main feature:** an IDE that needs the
  host's .NET SDK, a front end for host `qemu`, an R IDE whose engine must load
  the host's R. A read-only grant of the host tree doesn't help.
- **Capabilities:** packet capture and VPNs need `CAP_NET_RAW` or
  `CAP_NET_ADMIN`, which Flatpak never grants. A proxy client's TUN mode can't
  work; its local proxy port can. Its system-proxy switch doesn't work either:
  `gsettings` inside the sandbox writes a private keyfile, not the host's
  dconf. Such a client is listed only with the first paragraph of its
  description saying it works as a manual local-port proxy, and nothing
  claiming TUN or system proxy works.
- **Its own sandbox, built on namespaces:** Flatpak blocks the mount and
  namespace syscalls an app's own `bwrap` or minijail needs, whatever the
  permissions. Chromium-based apps use zypak instead; others have to turn their
  sandbox off (closed-source only, declared) or do without the feature.
- **Directly managing the host:** apps whose purpose is to change system
  settings, install system packages or control other apps' processes. Their
  developers usually want them to run unconfined, and that is a reason not to
  list them.
- **An open-source app that needs code injected or files changed** to work.
  The fix belongs upstream; it isn't listed until then.

### The app id

- **Use upstream's own identifier** when it has one: the id of its own Flatpak,
  or a Tauri app's `identifier` in `tauri.conf.json`. Then our package and any
  upstream one are the same application, not two rival ones.
- Otherwise reverse-DNS of the project's home: `io.github.<owner>.<App>` for a
  GitHub project, the vendor's domain for a company.
- **A rename is a new package.** A Flatpak ref is keyed on the id, so users don't
  move to a new id by themselves. Add the new id as its own directory and keep
  the old one until the new one is out, then de-list it. There is no automatic
  migration yet: users of the old id install the new one themselves, so say so
  in the old app's last release note or the de-listing PR. An approval
  carries over; cite the original link in the new
  [approvals](../reference/upstream-approvals.md) row.
- An id containing someone else's trademark (`com.youtube.…`) is avoided even if
  upstream uses it; pick a neutral one.

### Content and licences

- **Closed source** is fine with `policy.proprietary: true`, as long as the
  licence allows downloading from the vendor for personal use.
- **Downloaders and streaming clients** get a look at the service's terms and
  copyright first.
- **Piracy, malware and trademark impersonation** are never listed.
