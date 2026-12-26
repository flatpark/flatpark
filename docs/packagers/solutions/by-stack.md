---
description: A checklist per stack (Electron, Chromium browsers, Tauri, Wails, GPUI, Slint, Iced, Godot, Flutter, Qt, .NET, Java, Compose Desktop, Python, Wine) of what to set and what to test.
order: 6
---

# By stack

Apps built the same way break the same way. Find the app's stack (the `.deb`'s
dependencies, `readelf -d` on the binary and `strings` usually tell), then go
through its list: what to put in the manifest and wrapper, and what to test
before the PR. Each item links to the page that explains it.

## For agents

### Electron

- Runtime `org.freedesktop.Platform` (or its Sdk for [development tools](../formats/README.md#development-tools)), `base: org.electronjs.Electron2.BaseApp`
  at the same version; start with `zypak-wrapper <binary> --ozone-platform-hint=auto "$@"`
  ([Folo](../../../registry/is.folo.Folo/folo-wrapper)).
- `unset ELECTRON_RUN_AS_NODE` in the wrapper. A few apps exit on any
  `ELECTRON_*` variable (VS Code's terminal exports
  `ELECTRON_NO_ATTACH_CONSOLE`); clear them all for those. Test with
  `env -u ELECTRON_RUN_AS_NODE -u ELECTRON_NO_ATTACH_CONSOLE flatpak run …`
  from an IDE terminal, or the test fails for a reason users never hit.
- `StartupWMClass`: measured; it is the product name
  ([desktop integration](desktop-integration.md#windows-not-grouped-under-the-apps-icon)).
- `export TMPDIR="$XDG_RUNTIME_DIR/app/$FLATPAK_ID"` in the wrapper if the app
  has a tray icon or plays media. Chromium writes the tray icon and the cover
  art to files in `$TMPDIR` and hands the desktop their paths, which the host
  can't read in the sandbox's private `/tmp`
  ([tray placeholder](desktop-integration.md#tray-icon-shows-a-placeholder)).
- Media: `--own-name=org.mpris.MediaPlayer2.chromium.*`, if the app plays media
  ([media controls](desktop-integration.md#media-controls-mpris-missing)).
- Saved passwords: `--talk-name=org.freedesktop.secrets` plus
  `--talk-name=org.kde.kwalletd5` and `org.kde.kwalletd6`, because on KDE
  Chromium picks KWallet itself; on Hyprland and Sway,
  `--password-store=gnome-libsecret`
  ([keyrings](system-services.md#saved-passwords-and-keyrings)).
- Data in a `~/.dotdir` (`os.homedir()`): grant it with `:create` or `--persist`
  ([permissions](../permissions.md#home-directory-dotdirs)).
- A setuid `chrome-sandbox` in a `.deb`: clear the bit (`chmod -R a-s`).
- Seeding an electron-store config (to switch the updater off, say): it merges
  with the defaults at the top level only, so `{"options":{"autoUpdates":false}}`
  replaces the whole `options` object and the app may not open. Seed the full
  block for the version shipped.
- electron-builder `.deb` vs AppImage: the `.deb` ships `resources/package-type`,
  which makes electron-updater try to install `.deb` updates. The AppImage tree
  has no such file, and with no `APPIMAGE` variable set the updater stays off,
  so prefer the AppImage when upstream offers both
  ([P3X OneNote](../../../registry/com.patrikx3.onenote/flatpark.yml)).

### Chromium-based browsers

- Same base and zypak as Electron, plus `CHROME_WRAPPER`,
  `ZYPAK_SPAWN_LATEST_ON_REEXEC=1` and `ZYPAK_EXPOSE_WIDEVINE_PATH`
  ([zypak](sandboxes-and-updaters.md#chromium-and-electron-zypak)).
- Check the profile directory name the browser really uses before pointing
  anything at it; branded builds differ from the main product.
- `StartupWMClass` measured; `CHROME_DESKTOP` is ignored by branded builds.
- User flags: read a `<name>-flags.conf` from the app's config directory in the
  wrapper, the way native packages do.

### Tauri (WebKitGTK)

- Runtime `org.gnome.Platform` (or its Sdk for [development tools](../formats/README.md#development-tools)). Keep the `.deb`'s `usr` tree whole when it has
  `usr/lib/<Name>/` ([Debian packages](../formats/deb.md#what-to-keep)).
- Rendering: `--env=WEBKIT_DISABLE_DMABUF_RENDERER=1` in `finish-args`,
  explained in the metainfo, unless the window is `transparent` or the app
  crashes on GNOME 51; then set nothing. Grep the app's startup code for
  `WEBKIT_` first: an app that sets the variable itself needs nothing from the
  package
  ([WebKitGTK](rendering-and-fonts.md#webkitgtk-tauri-wails-blank-see-through-or-crashing)).
- Name the launcher symlink after the app id, and use it as `StartupWMClass`
  ([Flow](../../../registry/io.github.aedev.flow.desktop/apply_extra.sh)).
- Tray: Tauri's own `TrayIconBuilder` needs the `ayatana-stack` prebuilt and
  `xdg-run/tray-icon:create`, only if it really has a tray; an app that draws
  its tray with `ksni` needs neither, only the name grant
  ([tray](desktop-integration.md#tray-icon-missing)).
- Clipboard plugin: `--socket=x11` ([copy and paste](system-services.md#copy-and-paste)).
- Single instance: grant `<identifier>.SingleInstance`
  ([second instance](desktop-integration.md#a-second-launch-starts-a-second-copy)).
- Updater plugin: can't be turned off from outside
  ([updaters](sandboxes-and-updaters.md#in-app-updaters)).
- Use the `identifier` in `tauri.conf.json` as the app id.

### Wails v3

- Links WebKitGTK 6 and GTK 4, so `org.gnome.Platform` even if the `.deb` says
  webkit2gtk-4.1.
- Aborts at start unless the app's `Linux.ApplicationID` is the Flatpak id
  ([WebKitGTK 6](sandboxes-and-updaters.md#webkitgtk-6-wails-v3)).
- Tray uses the unique connection name; only the watcher grant.

### GPUI and other cosmic-text or parley apps

- Check which text stack the binary carries: Zed's GPUI uses cosmic-text and
  fontdb, gpui-ce uses parley and fontique. They need different `fonts.conf`
  files: for cosmic-text, one that adds the bundled font to the runtime's
  configuration; for fontique, one without the runtime's include, with its own
  aliases and language rules ([fonts](rendering-and-fonts.md#boxes-instead-of-characters-cjk-and-other-scripts)).
- `--talk-name=org.a11y.Bus` ([accessibility](system-services.md#accessibility)).
- `--device=dri` for GPU rendering.

### Slint

- Check the Slint version in the binary first: up to 1.16 needs both the
  `fonts.conf` and `SLINT_DEFAULT_FONT=<directory>`; 1.17 and later needs only
  `SLINT_FONT_PATH=<directory>` ([fonts](rendering-and-fonts.md#boxes-instead-of-characters-cjk-and-other-scripts)).
- `SLINT_BACKEND=winit-software` as a documented override for GPUs where
  rendering fails ([meatshell](../../../registry/io.github.yituorou.meatshell/meatshell-wrapper)).

### Iced / wgpu (Rust)

- Self-contained iced + wgpu binaries use `org.freedesktop.Platform`, not
  GNOME: GPU and display libraries are loaded at run time, with no GTK or
  WebKitGTK dependency ([Open BIM Suite](../../../registry/org.openaec.Open3DViewer/org.openaec.Open3DViewer.yml),
  [Open Pointcloud Studio](../../../registry/org.openaec.OpenPointcloudStudio/org.openaec.OpenPointcloudStudio.yml)).
- `--socket=wayland`, `--socket=fallback-x11`, `--share=ipc` and
  `--device=dri`. Test winit window grouping, clipboard and fonts
  ([desktop integration](desktop-integration.md#windows-not-grouped-under-the-apps-icon),
  [fonts](rendering-and-fonts.md#boxes-instead-of-characters-cjk-and-other-scripts)).

### Godot / Redot

- Self-contained engine binaries (with a `.pck` beside them, if supplied)
  run on `org.freedesktop.Platform`, with Wayland, fallback X11, DRI and
  PulseAudio when the app plays sound. Keep the payload's relative layout
  ([Godot RE Tools](../../../registry/io.github.GDRETools.GDRE/io.github.GDRETools.GDRE.yml),
  [Redot](../../../registry/org.redotengine.Redot/org.redotengine.Redot.yml)).
- Their own file dialogs see only granted folders; test opening and saving
  projects, not just starting the engine.

### Flutter

- Usually a relocatable bundle in a tarball; the freedesktop runtime is enough.
  Tarballs often record a real uid: `--no-same-owner`
  ([Vynody](../../../registry/io.github.axel10.vynody/apply_extra.sh)).
- A compiled GApplication id different from the Flatpak id needs
  `--own-name=<compiled id>`, or the app exits silently
  ([second instance](desktop-integration.md#a-second-launch-starts-a-second-copy)).
- Tray: `--own-name=org.fluttertray.*`; MPRIS uses an app-id prefix unless
  the app hard-codes another one
  ([MPRIS](desktop-integration.md#media-controls-mpris-missing)).
- Any Dart `dbus` client on the system bus (`nm`, `upower`, `bluez` packages)
  hangs without one; see
  [system bus probes](system-services.md#apps-that-probe-the-system-bus).
- File associations: usually `%F`; many Flutter apps don't parse `file://` URIs
  ([opening files](desktop-integration.md#opening-files-from-the-file-manager)).
- Fonts work through fontconfig; no `fonts.conf` needed.
- Links that never open: `url_launcher`'s `canLaunchUrl` asks GIO for a
  default `https` handler, and the sandbox has none, so apps that check before
  `launchUrl` silently do nothing (`launchUrl` alone works through the portal).
  Ship a private `NoDisplay` handler for `x-scheme-handler/http;https` outside
  `/app/share/applications`, run `update-desktop-database` on it (GIO needs the
  `mimeinfo.cache`), and prepend its directory to `XDG_DATA_DIRS` in the
  wrapper ([Mornye](../../../registry/com.zarz.mornye/mornye-wrapper)).

### Qt

- Prefer an AppImage that carries its own Qt on the freedesktop runtime over a
  `.deb` linked to the system Qt ([choosing a format](../formats/README.md#the-qt-exception)).
- Bundled Qt with only the `xcb` plugin: `--socket=x11`,
  `--unset-env=QT_QPA_PLATFORM`, `QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-xcb}"`
  ([QtScrcpy](../../../registry/io.github.barry_ran.QtScrcpy/qtscrcpy-wrapper)).
- A bundled Qt may lack the portal platform theme; its file dialogs then see
  only the granted folders.

### .NET

- Self-contained .NET 5 and older look for OpenSSL 1.1 and abort on a runtime
  with only OpenSSL 3 ("No usable version of libssl"): the
  `openssl-1.1-compat` [prebuilt](../prebuilt.md), appended **last** to
  `LD_LIBRARY_PATH`. Check `tfm` in `<App>.runtimeconfig.json`; .NET 6 and later
  don't need it.
- Never delete a file listed in `<App>.deps.json`, even an unused native
  library: the host checks every entry at start and aborts if one is missing.
- Avalonia tray: `--own-name=org.kde.*` ([tray](desktop-integration.md#tray-icon-missing)).
- Avalonia 12 in [ILSpy](../../../registry/io.github.icsharpcode.ILSpy/io.github.icsharpcode.ILSpy.yml)
  uses X11, not Wayland: `--socket=x11` and unset `WAYLAND_DISPLAY` in the
  wrapper. If Skia aborts with `Could not create glyphTypeface` under a CJK
  locale, ILSpy sets `--env=LC_ALL=C.UTF-8` in the manifest; the metainfo
  explains that this changes the locale but still allows CJK text fallback.
- URL scheme: an app that registers it at run time (Root) needs it declared in
  the package's desktop file
  ([scheme links](desktop-integration.md#links-in-the-apps-own-scheme-dont-open-it)).

### Java

- Use the JRE upstream bundles, if it does; otherwise pin Temurin as a second
  extra-data download and point the launcher at it. Use Zulu if Temurin is
  unsuitable, for example when the app needs a JRE with JavaFX included. A JRE
  is enough unless the app needs a JDK tool; test the one you pin.
- A JRE that follows its releases is a
  [bundled download](../basics.md#bundled-downloads). Temurin publishes on
  GitHub (`adoptium/temurin<major>-binaries`): take the latest release of the
  Java major the app needs and exactly one Linux tarball per arch, of the
  variant you tested (JRE or JDK, glibc, HotSpot). Temurin's `x64` is
  `x86_64`; `aarch64` is the same in both. update-pins reads the asset's
  digest and size from the releases API, and re-pins the JRE on its own when
  the app's version stands still. [Jmol's resolver](../../../registry/net.sourceforge.jmol.Jmol/resolve-update.sh)
  follows its SourceForge binary archive and Temurin 11 JRE independently.
  [yt-dlp's Deno pins](../../../registry/io.github.yt_dlp.yt_dlp/resolve-update.sh)
  are the pattern for a GitHub lookup with one source per arch.
- An app that needs an old Java major can still follow that major's releases,
  as Jmol does. Pin one exact release only when following isn't possible or
  safe, with a comment saying why: PJe-Calc's Zulu 8
  ([resolver](../../../registry/br.jus.trt8.PJeCalc/resolve-update.sh)).
- `user.home` is the real `$HOME`, not redirected: settings in a `~/.app` or
  `~/.config/<app>` directory need `--persist` or a grant
  ([permissions](../permissions.md#home-directory-dotdirs)).
- An embedded Chromium (JxBrowser, JCEF) brings the nested-sandbox problem
  ([embedded Chromium](sandboxes-and-updaters.md#other-embedded-chromium-cef-jxbrowser)).
- HiDPI: `-Dsun.java2d.uiScale` in the app's options file, or the app's own
  setting.

### Compose Desktop (Kotlin / Java)

- Check whether the release uses a bundled JVM or a GraalVM native image.
  [Nuvio](../../../registry/com.nuvio.media.desktop/com.nuvio.media.desktop.yml)
  uses a bundled Java 17 and a native mpv/WebKitGTK bridge to AWT over X11;
  use the GNOME runtime, explicit X11 and the `mpv-stack` with X11 output.
  Java Preferences needs `--persist=.java` for sign-in to survive.
- [Metrolist](../../../registry/com.metrolist.desktop/com.metrolist.desktop.yml)
  uses a GraalVM native image since 14.1.0, with Compose WebView (wry)
  linking WebKitGTK and GTK 3: GNOME runtime, Wayland with fallback X11.
  Follow the AppDir launcher, not a hardcoded JVM layout. Test native
  Wayland scrolling, sign-in WebView and playback.

### Python

- Use the runtime's Python. Choose the [runtime](../formats/README.md#choosing-the-runtime)
  by the libraries the app needs: freedesktop when sufficient, GNOME for
  PyGObject, KDE for PySide6 (supplied by `org.kde.Platform` since 6.12).
  When the runtime's PySide6 meets upstream's requirements, no
  `io.qt.PySide.BaseApp` or separate PySide6 wheels are needed. If upstream
  pins an exact PySide6 version, use GNOME or freedesktop instead and bundle
  the pinned PySide6 and matching Shiboken6 wheels. PyQt is not provided
  by KDE; use GNOME or freedesktop with compatible PyQt, Qt and SIP wheels.
  Don't mix runtime and bundled Qt.
- Resolve the transitive dependencies missing from the payload and runtime.
  Each missing wheel is a [bundled download](../basics.md#bundled-downloads)
  per arch, unpacked by `apply_extra` into a directory the launcher puts on
  `PYTHONPATH`. Resolve stable, non-yanked PyPI wheels with URL, SHA-256 and size.
- In `resolve-update.sh`, follow upstream's locks for the app release
  ([Androidbox](../../../registry/dev.wolklaw.Androidbox/resolve-update.sh))
  and respect all version constraints, including transitive ones. Where
  upstream has no constraint, track the latest compatible stable release.
  For high-risk dependencies, allow automatic updates within the tested
  major version (2.3 to 2.5, not 2 to 3); review major bumps separately,
  even if a new upstream lock or constraint requires one
  ([Dangerzone's release-line resolver](../../../registry/press.freedom.dangerzone/resolve-update.sh)).
- Select wheels compatible with the runtime's Python and arch: pure Python,
  `abi3` or CPython-specific tags and compatible manylinux tags as applicable.
  Have `apply_extra` check the Python ABI and import native modules, so a
  runtime bump can't ship a broken import. For a single missing native wheel
  on multiple arches, see
  [Immurok Settings](../../../registry/com.immurok.Settings/apply_extra.sh).
- [YTSage](../../../registry/io.github.oop7.YTSage/io.github.oop7.YTSage.yml)
  uses KDE's PySide6 and bundles the missing dependencies. Its
  [resolver](../../../registry/io.github.oop7.YTSage/resolve-update.sh)
  automatically updates the app wheel and unconstrained upstream dependencies;
  [apply_extra](../../../registry/io.github.oop7.YTSage/apply_extra.sh)
  checks dependency metadata and imports native modules before accepting pins.
- Follow the [maintenance cost](../can-it-be-packaged.md#maintenance-cost)
  check, including the stop-and-ask rule for pins that move by hand together
  or dependencies that would have to be built.
- Wheels that only carry native libraries (AMD's ROCm SDK) keep their
  relative layout under `/app/extra`, and the launcher adds their library
  directories to `LD_LIBRARY_PATH`
  ([llama.cpp ROCm 10](../../../registry/io.github.ggml_org.LlamaCpp.ROCM10/llama-wrapper)).

### Windows apps (Wine)

- Packaged on [Cellar](../../../registry/org.flatpark.Cellar/org.flatpark.Cellar.yml):
  the vendor's Windows installer is the managed extra-data download, and
  `cellar-cli` a second, fixed one outside the managed block. Cellar runs the
  installer, unmodified, into the user's prefix on first launch.
- Keep every Wine app's `cellar-cli` on one release, bumped together with
  Cellar. Cellar finds the Wine apps installed and manages each one's prefix
  by running that app's own `cellar-cli` (v0.6.0 or later), so the app's
  settings are always read and written by the version it ships.
- Wine is not bundled: it is `org.winehq.Wine` from Flathub, one install every
  Wine app shares. Grant its install paths read-only
  (`~/.local/share/flatpak/app/org.winehq.Wine:ro` and
  `/var/lib/flatpak/app/org.winehq.Wine:ro`), keep the runtime on the
  version its branch is built on (`stable-26.08` on 26.08), and list it under
  `requires:` in `flatpark.yml`. Cellar shows the install command in a dialog
  when it is missing.
- Grant the folders the app works in (`xdg-music` for a player), not home.
- Redirect the prefix's desktop folder into the sandbox, or installers drop
  shortcuts on the host's desktop.
- Text in boxes in a WPF, CEF or Electron window while GDI text is fine: those
  go through DirectWrite, which only sees fonts registered under
  `HKLM\Software\Microsoft\Windows NT\CurrentVersion\Fonts`. Cellar registers
  the fonts it installs; a font copied into `C:\windows\Fonts` by hand isn't.
- WPF crashes in `TypefaceMap` when it finds neither the font it asks for nor
  Arial, and it reads Wine's font replacements, not `FontSubstitutes`. From
  v1.3.0 Cellar writes those for the free fonts of `font_sets`, bold and italic
  included, so a WPF app needs no Microsoft fonts; with an older `cellar-cli`
  it does (`[fonts] core = "microsoft"`). If it flickers under wined3d, set
  `HKCU\Software\Microsoft\Avalon.Graphics` `DisableHWAcceleration=1`.
- Hebrew, Thai and Sinhala drawn as boxes under a CJK UI font is a Wine
  limit, not the package: GDI shapes complex scripts against the base font only
  and falls back to font linking just when the font lacks the script.
- Every Wine command against a prefix runs with that prefix's `LC_ALL`. Wine
  started under another locale rewrites the font-link defaults when its code
  page changes; the Flatpak's `LC_CTYPE=C.UTF-8` alone means code page 1252.
