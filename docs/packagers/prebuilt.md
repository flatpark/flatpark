---
description: "Shared support libraries built once in flatpark/prebuilt: what exists, when to use one, and how to add one."
order: 4
---

# Prebuilt stacks

Some apps need a library or tool that neither the Flatpak runtime nor the
vendor's download provides: a tray-icon library for Tauri apps, an `ffmpeg`
with subtitle support, the MariaDB client library. Rather than every package
compiling these from source, FlatPark builds each one once in
[`flatpark/prebuilt`](https://github.com/flatpark/prebuilt) and publishes it as
a release archive. A package pins that archive as extra-data by URL, SHA-256
and size, like any other download.

Prebuilt holds general-purpose support libraries that many apps can use: the
tray library, OpenSSL, FFmpeg, mpv. Each is open source, may be redistributed,
and is built by GitHub Actions from a manifest that pins every source and
patch. It never holds an app, nor a component that belongs to one app, such as
the backend or engine a single app's front end drives, even when that
component is open source and runs as its own program.

## The stacks

Sizes are the compressed archive. "Mode" is how packages pull it in (see
[archive or extra-data](#archive-module-or-extra-data)): extra-data for every
stack but `ayatana-stack`. "Used by" names
examples, not every consumer: `git grep <release> registry/` lists the current
ones.

| Stack | Release | Built on | Size | What it is | Mode | Used by |
|---|---|---|---|---|---|---|
| `ayatana-stack` | `ayatana-v3` | GNOME 51 | 0.1 MB | libdbusmenu, ayatana-ido, libayatana-indicator, libayatana-appindicator: the tray library used by Tauri and other apps | archive | Apps with a tray icon, e.g. AeroFTP, DBX, Handy, Voquill, NyaTerm, Alma |
| `appimage-tools` | `appimage-tools-v3` | fd 26.08 | 0.1 MB | `appimage-offset` and `unsquashfs`: open an AppImage without running it | extra-data | AppImage packages (e.g. Compass, Audacity, darktable) and other SquashFS payloads (DaVinci Resolve, Stirling PDF) |
| `mpv-stack` | `mpv-v3` | GNOME 51 | 1.5 MB | libmpv and the `mpv` player, with libass, libplacebo and libXpresent; Wayland, X11 and DRM output | extra-data (some consumers still pin it as archive; [moving](#archive-module-or-extra-data)) | Nuvio, SubtitleEdit, PiliPlus, Mornye, Love Iwara |
| `libxdo` | `libxdo-v2` | GNOME 51 | <0.1 MB | `libxdo.so.3` (xdotool 3.x) for X11 input automation (the enigo crate); not the `xdotool` CLI | extra-data (some consumers still pin it as archive; [moving](#archive-module-or-extra-data)) | Vibe, Handy, NextAI Translator |
| `ffmpeg-full` | `ffmpeg-full-v3` | GNOME 51 | 13.0 MB | FFmpeg 9.0 `ffmpeg`/`ffprobe` with x264, x265, LAME, Rubber Band, libass, VAAPI, NVENC; ships those codec libraries too, so one pin is enough | extra-data | SubtitleEdit, UU Remote Viewer, FFmpeg |
| `tesseract` | `tesseract-v2` | GNOME 51 | 1.6 MB | Tesseract 5.5 OCR library and CLI; no language data | extra-data | SubtitleEdit, Stirling PDF, Filee |
| `leptonica` | `leptonica-v2` | GNOME 51 | 1.2 MB | `libleptonica.so.6`, needed by `tesseract` | extra-data | SubtitleEdit, Stirling PDF, Filee |
| `uchardet` | `uchardet-v2` | GNOME 51 | 0.1 MB | `libuchardet.so.0`, guesses a text file's encoding | extra-data | SubtitleEdit |
| `sevenzip` | `sevenzip-v2` | GNOME 51 | 0.5 MB | 7-Zip `7zr`, `.7z` only (an app that unpacks other formats needs the full `7z`) | extra-data | SubtitleEdit |
| `poppler-glib` | `poppler-glib-v2` | GNOME 51 | 1.5 MB | `libpoppler-glib.so.8` and `libpoppler`, PDF rendering for GLib apps | extra-data | Flux, Strata, Hylki, Inua |
| `cups-client` | `cups-client-v1` | fd 26.08 | 0.3 MB | CUPS 2.4.20 `lp`, `lpstat`, `lpoptions` behind a wrapper that finds the CUPS socket Flatpak mounted; for print dialogs that run them | extra-data | WordCraft, PhotoCraft, PdfCraft, VectorCraft, GridCraft, DesignCraft; Bramble Letters, Notes, Values |
| `sql-clients` | `sql-clients-v1` | fd 25.08 | 0.5 MB | `libmariadb.so.3` with its auth plugins, `libpq.so.5`, `libsybdb.so.5`, `sshpass` | extra-data | [HeidiSQL](../../registry/com.heidisql.HeidiSQL/com.heidisql.HeidiSQL.yml) (on KDE 6.11, a 25.08 base) |
| `opencv-imgproc` | `opencv-imgproc-v3` | fd 26.08 | 4.4 MB | OpenCV 4.13 core and imgproc | extra-data | WeMeet (loaded by the screen-share hook) |
| `wemeet-screenshare-hook` | `wemeet-screenshare-hook-v2` | fd 26.08 | 0.1 MB | libportal and the XWayland screen-share hook | extra-data (its consumer still pins it as archive; [moving](#archive-module-or-extra-data)) | WeMeet |
| `openssl-1.1-compat` | `openssl-1.1-compat-v2` | fd 26.08 | 1.3 MB | `libssl.so.1.1` and `libcrypto.so.1.1` for payloads that predate OpenSSL 3. **1.1.1 is end-of-life**: a last resort | extra-data | None at the moment |
| `openssl-4` | `openssl-4-v1` | fd 26.08 | 2.3 MB | `libssl.so.4` and `libcrypto.so.4` (OpenSSL 4.1) for payloads linked on an OpenSSL 4 host, plus its own `etc/openssl.cnf`: set `OPENSSL_CONF` to it, since the runtime's loads an engine OpenSSL 4 lacks and every TLS connection fails | extra-data | Mixtapes |
| `krb5-gss` | `krb5-gss-v2` | fd 26.08 | 0.5 MB | `libgssapi_krb5.so.2` and its load-time closure, for a bundled Qt built with GSSAPI | extra-data | IBKR Desktop, Ely Office, Euro-Office, ITK-SNAP, NectarLink |
| `libvips` | `libvips-v1` | fd 26.08 | 1.1 MB | libvips 8.17 linked against the runtime's GLib, for sharp before 0.33, whose own libvips carries a second GLib and aborts in Electron; JPEG, PNG, WebP, TIFF, GIF load only | extra-data | WPS协作 |
| `noto-fonts` | `noto-fonts-v1` | any (`noarch`) | 11.2 MB | Noto Sans CJK Regular (`.ttc`, SC/TC/HK/JP/KR) and Noto Sans Regular, byte-identical to upstream, in `share/fonts` | extra-data | Apps whose toolkit builds its own font database (GPUI, Slint): Navop, FluxDown, Zedis, DBFlux, DBDelve, NyaTerm, MeatShell, Concat, Longbridge, bawkseek, Hydra, MarkVerse |

Each stack's manifest in `flatpark/prebuilt` says in its header why it exists,
what is left out and what to watch for. Read it before pinning the stack.

## When to use one

Work down this list, and stop at the first that fits:

1. **The runtime has it.** Check before anything else; a different runtime may
   too ([choosing a format](formats/README.md#choosing-the-runtime)).
2. **A stack in [the table above](#the-stacks) has it.** Pin that stack, even
   when a Debian package or an upstream binary would also work: one shared pin
   is one thing to re-cut and review, and the next package finds it here. Read
   the row and the stack's manifest header for what it leaves out (`libxdo`
   has no `xdotool` CLI, `sevenzip` reads only `.7z`); a stack that lacks the
   part the app uses doesn't count.
3. **Upstream publishes a Linux binary of it.** Pin that as a second
   extra-data download.
4. **A distribution package works.** Pin the Debian package as extra-data in a
   managed block ([how](formats/deb.md#pinning-a-debian-package-for-a-missing-tool)).
5. **A new prebuilt stack.** Only for a general-purpose library or tool that
   other apps can use too, and only when no usable binary exists (it has to
   be built with a particular option, like `ffmpeg` with libass) or several
   apps need the same thing. Add it to the table, and list each new consumer
   in its row. A component of one app (see [what doesn't
   belong](#what-doesnt-belong-in-prebuilt)) never becomes a stack: the
   package uses upstream's or a distribution's binary from steps 3 and 4.

Never compile a dependency inside an app's own manifest, and never unpack a
download into `/app` at build time. Its bytes would land in FlatPark's
repository for that one app (and every package needing it would keep its own
copy of the recipe); whatever the package needs comes in as extra-data.

## For agents

### Archive module or extra-data

A stack can be consumed two ways, and the choice decides where its bytes live.

**Extra-data (the default).** The archive is downloaded from the GitHub release
at install time, next to the app's own download, and `apply_extra.sh` unpacks
it into `/app/extra/<stack>/`. Nothing is stored in FlatPark's repository.

```yaml
sources:
  # Outside the managed block: the updater rewrites that block whole.
  - type: extra-data
    filename: sql-clients.tar.xz
    only-arches: [x86_64]
    url: https://github.com/flatpark/prebuilt/releases/download/sql-clients-v1/sql-clients-sql-clients-v1-fd-25.08-x86_64.tar.xz
    sha256: …
    size: …
  # BEGIN MANAGED EXTRA-DATA
  # … the app's own download
  # END MANAGED EXTRA-DATA
```

```sh
# apply_extra.sh
bsdtar --no-same-owner -xf sql-clients.tar.xz
rm -f sql-clients.tar.xz
```

`/app/extra/<stack>/lib` is not on the loader's search path, so the app finds
nothing until the wrapper says where. Prefer the narrowest way that works:

- a tool's own wrapper or an environment variable the app reads (for example
  `TESSDATA_PREFIX`, `MARIADB_PLUGIN_DIR`);
- `LD_LIBRARY_PATH` in the app's wrapper only when the app itself links the
  library;
- `/app/etc/ld.so.conf` when the app discovers libraries through `ldconfig -p`,
  as HeidiSQL does.

**Archive module.** The archive is unpacked into `/app` at build time, so it
becomes part of the app's commit and is stored in FlatPark's repository.

```yaml
modules:
  - name: ayatana-stack
    buildsystem: simple
    build-commands:
      - cp -a ./. /app/
    sources:
      - type: archive
        only-arches: [x86_64]
        url: https://github.com/flatpark/prebuilt/releases/download/ayatana-v3/ayatana-stack-ayatana-v3-gnome-51-x86_64.tar.xz
        sha256: 21b02738793af6cd8d3355a1c5008697096b3000c9d2a4d7dfdbc43375a70056
      - type: archive
        only-arches: [aarch64]
        url: https://github.com/flatpark/prebuilt/releases/download/ayatana-v3/ayatana-stack-ayatana-v3-gnome-51-aarch64.tar.xz
        sha256: b9f9cb632dc4456dd3711059df72e4fc92b30f59b688e411ab7c6df9a2bb7c27
  - name: app
    # …
```

Only `ayatana-stack` is consumed this way: dozens of apps, one stored copy,
because the repository stores identical files once. Every other stack is
extra-data, whatever its size or use count, and so is every new stack and
every new consumer. Another archive module needs the project owner's written
approval, linked in a manifest comment. `mpv-stack`, `libxdo` and
`wemeet-screenshare-hook` were once consumed as archives; the packages that
still pin them that way are being moved to extra-data, so don't copy their
pin as a model.

`appimage-tools` must be extra-data whatever its use count: `apply_extra.sh`
runs it, and a system-wide install runs that script with only the runtime's
`/usr` and `/app/extra` visible. A copy in `/app/bin` passes a `--user` test
and fails on a system install.

Copy the current pin (URL, SHA-256 and size) from a package that already uses
the stack as extra-data, not from this page.

### A stack per runtime base

An archive is built against one SDK, and its file name says which:
`…-gnome-51-x86_64`, `…-fd-26.08-x86_64`. Pin one whose base matches the
app's runtime: GNOME 51 and KDE 6.12 share the freedesktop 26.08 base.
KDE 6.11 apps still awaiting migration use freedesktop 25.08. Never pin an
archive built for an older base to dodge a rebuild.

A stack with no machine code (`noto-fonts`) is cut once as `noarch`: one
archive, `<stack>-<tag>-noarch.tar.xz`, pinned without `only-arches` by apps
on any runtime, and not re-cut when the runtime moves.

When the catalog moves to a new runtime major, every stack is re-cut for it:

1. Measure first. Compare each stack's `DT_NEEDED` closure against the new
   runtime; a library that disappeared may need a newer component before the
   stack builds at all. (From the 25.08 to the 26.08 base, `mpv-stack` lost the
   whole `libav*` generation and needed a newer mpv; `ffmpeg-full` lost
   `libvpx.so.11`.)
2. Cut releases in dependency order, one PR each. A stack that builds
   against another (`tesseract` on `leptonica`; `wemeet-screenshare-hook` on
   `opencv-imgproc`) pins its dependency's new release in its manifest, and
   that release exists only once the dependency's PR has merged.
3. Re-pin every consumer, and test one app per stack with its real feature.

### Adding or changing a stack

1. **Open a PR on `flatpark/prebuilt`** with a manifest named for the stack,
   not for an app (`libxdo.yml`, not `vibe-libs.yml`), so other packages can
   pin it. Start the file with a comment: why the runtime lacks it, the first
   consumer, what is deliberately left out, and anything a consumer must do.
2. **Pin every source** by URL and SHA-256, or by git tag and commit. Carry
   patches in `patches/<stack>/`.
3. **Build only what consumers need:** shared libraries and the tools apps run.
   Leave out headers unless another stack builds against it, and leave out
   docs, static libraries and unused front ends. A library only this stack
   links is a module of it and ships inside its archive; it becomes a stack of
   its own when a second package needs it alone. (`ffmpeg-full` once linked
   five codec stacks that nothing else pinned: five pins in its consumer and a
   release order on every runtime bump, for reuse that never came.)
4. **Set both `no-debuginfo: true` and `strip: true`.** The first alone keeps
   full DWARF in every library.
5. **Declare the arches** on a `# release-arches:` line, normally
   `x86_64 aarch64`. List only x86_64 when the stack pins another stack's
   archive that exists for x86_64 alone, and say why in a comment.
6. **Declare the release** on a `# release-tag: <name>-v<N>` line. A new
   stack starts at `-v1`. A change that alters the archive, a new arch
   included, bumps it (`-v2` to `-v3`); a comment-only change leaves it alone.
7. **Test the PR's archives.** The `release` workflow builds every stack the
   PR changes whose release-tag is new, natively for each declared arch, and
   uploads `<stack>-<tag>-<base>-<arch>.tar.xz` with its `.sha256` as
   workflow artifacts (`gh run download <run-id> -n <stack>@<arch>`). Nothing
   is released yet. Test them against the first consumer in a local build,
   with the archive as a local `path:` source.
8. **Merge, and the release is cut.** On `main` the workflow releases every
   stack whose release-tag does not exist yet, from the merged commit, and
   tags that commit, so every release tag is on `main`. Releases are never cut
   from a branch, and there is no tag to enter by hand. A release that turns
   out wrong while nothing pins it is deleted with its tag; the next push to
   `main`, or a manual run of the workflow on `main`, cuts it again.
9. **Never replace or add an asset on an existing tag**, another arch
   included: the workflow refuses a tag that exists. A change, or a new arch,
   is a new tag; consumers move to it in their own PRs.
10. **Pin it in the consuming package** and test that app's feature that needs
    the stack, inside the sandbox. A library that loads is not the same as a
    feature that works.

A release that no package or stack pins any more is deleted together with its
tag, so the release and tag lists only show what is in use.

### What doesn't belong in prebuilt

- An app, or anything closed-source.
- A component of one app: the backend, daemon or engine that app starts and
  depends on (a sync client behind its GUI, say), even if it is open source
  and a separate program. Prebuilt is for libraries and tools many apps share,
  like the tray library, OpenSSL, FFmpeg or mpv.
- A library only one app needs when a usable upstream or distribution binary
  exists (see the order above).
- Patches that change an app's behaviour. A stack supports apps from outside;
  it never stands in for a modified app.
