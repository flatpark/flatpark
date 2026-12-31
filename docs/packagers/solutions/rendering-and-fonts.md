---
description: Blank or see-through windows, web views that crash, an interface that is too small, and boxes instead of characters.
order: 2
---

# Rendering and fonts

Drawing problems inside the sandbox mostly come from three places: WebKitGTK's
rendering paths, apps that work out the screen's size themselves, and toolkits
that look for fonts their own way instead of asking fontconfig. The fixes are
environment variables and a fonts configuration shipped with the package; check
which toolkit the app uses before copying a fix from another one.

## For agents

### WebKitGTK (Tauri, Wails): blank, see-through, or crashing

| Symptom | Cause | Fix |
|---|---|---|
| The window opens blank or white on some GPUs | WebKitGTK's DMABUF renderer fails in the sandbox with many drivers | `--env=WEBKIT_DISABLE_DMABUF_RENDERER=1` in `finish-args`, explained in an optional override ([workaround variables](../basics.md#workaround-variables-are-explained-in-an-override)) |
| On GNOME 51 a `transparent: true` window shows the desktop through it, all of it or only the parts that haven't changed; content only flashes while scrolling | Most likely WebKitGTK 2.54's compositor, which redraws only each frame's damaged regions: a transparent window shows the desktop wherever nothing was redrawn (Rayburst's upstream traced it there). How often depends on the app and on the acceleration setting; see below | Lowers the odds, doesn't fix it: keep acceleration on by setting neither `WEBKIT_DISABLE_DMABUF_RENDERER` nor `WEBKIT_DISABLE_COMPOSITING_MODE` |
| On GNOME 51 an opaque window's web content dies when switching views; afterwards every start shows an empty window | The same unaccelerated path crashes `WebKitWebProcess`; the crash leaves IndexedDB in a state that kills it on every start | Same fix. To recover a user, delete `~/.var/app/<id>/data/<tauri identifier>/databases` |

- Check the app's `src-tauri/tauri.conf.json` for `transparent` before choosing
  between the first two rows. An opaque window takes the first row, even if a
  similar app uses the second.
- The transparent-window fault is intermittent, so one clean start proves
  nothing; launch each setting several times. Measured on WebKitGTK 2.54.1
  (GNOME 51, Intel, Hyprland), as see-through starts out of the total:

  | App | Acceleration on | Off (`DMABUF=1`) |
  |---|---|---|
  | ArtCraft | 0/4 | 4/4 |
  | mDNS Browser | 0/3 | 2/3 |
  | Sigma File Manager, Cockpit Tools | 0/5 | 1/5 |
  | Lap 0.3.3 (opaque on Linux since 0.4.1) | 2/3 | 0/3 |

  No environment variable fixes it. The app has to turn off WebKit's
  `UseDamagingInformationForCompositing` feature through `WebKitSettings`, as
  Rayburst does (`src-tauri/src/webkit.rs`; rayburst#650, #705), or use an
  opaque window. Point upstream at that.
- WebKit reads these variables by value, so `0` means "don't disable". A
  value in `finish-args` still leaves `flatpak override --env=VAR=…` to the
  user; an `export` in the wrapper does not.
- To see whether the web process is alive: `cat /proc/<app pid>/task/*/children`.
  Only a `WebKitNetworkProcess` left means the content process died.
- Forcing X11 (`GDK_BACKEND=x11`) doesn't help with any of these; they are not
  Wayland problems.
- Some apps set these variables themselves before GTK starts, and then a
  wrapper export is overwritten. Rayburst 4.1.2 removes
  `WEBKIT_DISABLE_DMABUF_RENDERER`, forces DMA-BUF in shared-memory mode and
  paints on the CPU unless its own "hardware rendering" setting is on
  (`src-tauri/src/webkit.rs`). Grep the app's startup code for `WEBKIT_`
  before setting a variable, and test with none set
  (`flatpak run --command=<binary>`) as well.

### The interface is tiny on a HiDPI screen

- **GTK apps:** `GDK_SCALE=2` (integer) or the desktop's scaling.
- **Qt apps:** `QT_SCALE_FACTOR`; a Qt build with only the `xcb` plugin runs
  through XWayland and follows `Xft.dpi`.
- **Java apps:** `-Dsun.java2d.uiScale=<n>` in the app's options, or the app's
  own variable.
- **Apps that compute DPI from the screen's size in millimetres** (X11 only)
  ignore all of the above: XWayland always reports a size that works out to
  96 dpi. An app-specific setting is the fix when one exists; an `LD_PRELOAD`
  library that answers `XDisplayWidthMM` from `Xft.dpi` works, but injects code
  and is for closed-source apps only, declared.
- Offer the variable as an [optional override](../basics.md#app-detail-metadata)
  (`--env=…`); don't set a fixed scale for everyone.

### Boxes instead of characters (CJK and other scripts)

The runtime has no CJK fonts. The host's fonts reach the sandbox under
`/run/host/fonts`, and the runtime's `/etc/fonts/fonts.conf` points there
through `conf.d/50-flatpak.conf`. Libfontconfig follows that, and so does
fontdb's own parser (0.16 and 0.23 tested on GNOME 51: both find the host's
CJK faces with the runtime's configuration alone). A shipped `fonts.conf` is
needed for three things: a font the package bundles under `/app/extra`, a
toolkit with a font database of its own (Slint), and an app that a user's own
fontconfig rules break (fontique).

Find the text stack first. Rust binaries keep their crates' source paths:

```sh
grep -a -o -E '(fontique|parley|cosmic-text|fontdb|slint|swash|font-kit)-[0-9]+\.[0-9]+\.[0-9]+' <binary> | sort -u
```

"GPUI" alone doesn't settle it: Zed's GPUI draws with cosmic-text, gpui-ce
with parley and fontique.

| Toolkit | Behaviour | Fix |
|---|---|---|
| GTK, Qt, Electron, Flutter | Real fontconfig, follows includes | Nothing; host fonts work |
| cosmic-text / fontdb: GPUI (Zed, Longbridge), iced, winit apps | fontdb reads `FONTCONFIG_FILE`, or the user's `fonts.conf` and then `/etc/fonts/fonts.conf`, follows includes, and takes the `<dir>` entries; it ignores `<match>` rules | Only for a bundled font: a `fonts.conf` with `<include ignore_missing="yes">/etc/fonts/fonts.conf</include>` and the bundled directory, `export FONTCONFIG_FILE` to it unconditionally ([Navop](../../../registry/dev.navop.Navop/navop-wrapper)). Listing the host's directories as well, as the existing packages do, is harmless |
| parley / fontique: GPUI on gpui-ce (Hydra 5) | Real fontconfig, but a fallback family is looked up by name and only fonts whose first family is that name are kept. A rule that prepends another family to a CJK family (the common "Latin letters from Noto Sans" recipe in a user's `~/.config/fontconfig/fonts.conf`) returns Noto Sans for "Noto Sans CJK SC", and every CJK glyph is a box | A `fonts.conf` that lists the directories itself and does **not** include `/etc/fonts/fonts.conf` (its `conf.d/50-user.conf` loads the user's rules), plus `<cachedir prefix="xdg">fontconfig</cachedir>`, strong aliases for `sans-serif`, `serif`, `monospace` and `system-ui`, and language rules for the CJK face; in the wrapper, `FC_LANG` from the interface language ([Hydra](../../../registry/gg.hydralauncher.Hydra/fonts.conf), [wrapper](../../../registry/gg.hydralauncher.Hydra/hydra-wrapper)) |
| Slint up to 1.16 | Two font databases: the app's fontdb (as above) and Slint's own, which scans only `/usr/share/fonts` and `~/.fonts` | Both: the `fonts.conf` above, and `SLINT_DEFAULT_FONT=<directory with a CJK font>` ([meatshell](../../../registry/io.github.yituorou.meatshell/meatshell-wrapper)) |
| Slint 1.17 and later | Uses real fontconfig, but its fallback chain needs a directory | `SLINT_FONT_PATH=<directory>`; `SLINT_DEFAULT_FONT` now takes a single file and silently ignores a directory |

- **The tester's own fontconfig is part of the test.** The user's
  `~/.config/fontconfig` reaches a sandbox only when it is shared
  (`flatpak override --user --show` lists `xdg-config/fontconfig:ro`), and then
  the runtime's configuration loads it. A package that works on one machine
  and draws boxes on another often differs only there. Test both:
  `XDG_CONFIG_HOME=/nonexistent` in front of a command inside the sandbox
  leaves the user's rules out.
- **For real-fontconfig toolkits, `fc-match` in the sandbox predicts the
  result**, with the app's `FONTCONFIG_FILE` and `FC_LANG` set:
  `fc-match "Noto Sans CJK SC"` must answer with that family (fontique), and
  `fc-match ':charset=4e2d'` shows the Han fallback. For fontdb and Slint,
  `fc-list` proves nothing; look at the rendered window.
- **A `fonts.conf` without the runtime's include starts from nothing.**
  Without aliases fontconfig answers `sans-serif` and `monospace` with an
  arbitrary font (FreeMono). Make the aliases `binding="strong"`: a weak
  family loses to the language, and in a CJK locale `monospace` becomes
  Noto Sans CJK. Every rule there should only append families, so that a
  lookup by name still answers with that name.
- **Chinese in Japanese glyph forms.** Every Noto Sans CJK face covers Han,
  and with no language preference fontconfig picks the JP face. Append the
  locale's face per language (`zh-cn`/`zh-sg` SC, `zh-tw` TC, `zh-hk`/`zh-mo`
  HK, `ja` JP, `ko` KR). fontconfig takes the language from `FC_LANG`,
  `LC_ALL`, `LC_CTYPE` and `LANG`, in that order, and `LC_CTYPE=C.UTF-8` is
  common, which means `en`; the wrapper sets `FC_LANG` from `LC_ALL`,
  `LC_MESSAGES` or `LANG` when the user hasn't.
- If a CJK font must ship with the package, pin the `noto-fonts`
  [prebuilt stack](../prebuilt.md) as extra-data, never a font CDN (a jsDelivr
  pin went 404 and broke every app using it, [#1316](https://github.com/flatpark/flatpark/issues/1316)). `apply_extra.sh` unpacks
  it with `bsdtar --no-same-owner -xf noto-fonts.tar.xz`, and `fonts.conf` or
  the Slint variable names `/app/extra/noto-fonts/share/fonts`
  ([FluxDown](../../../registry/com.fluxdown.app/apply_extra.sh)). List it last
  so it is only a fallback behind the host's fonts. A `fonts.conf` that lists
  only the bundled directory ([Longbridge](../../../registry/com.longbridge.Longbridge/fonts.conf))
  gives the app the same fonts on every machine and none of the user's. A face
  the stack lacks is added to it under a new tag.
- Override `FONTCONFIG_FILE` unconditionally: a user's own value is exactly what
  breaks it. Offer an app-specific escape (`NAVOP_FONTCONFIG_FILE`).
- The app's log often says which font it chose (`RUST_LOG=<crate>=debug`);
  a correct family name with boxes on screen means the second database (Slint)
  is the problem.

### Crash at start inside fontconfig

A SIGSEGV before any window, with `FT_Set_Var_Design_Coordinates` and
`tt_apply_mvar` in the stack: the binary carries its own FreeType
(`nm -D --defined-only <binary> | grep -c ' FT_'` is non-zero), and the
runtime's fontconfig ends up mixing two FreeTypes. Ordinary fonts work;
variable fonts crash.

The same mix can also crash later, inside cairo or pango while the window
draws text, once the desktop's font is variable.

Give the app only static fonts: pin the `noto-fonts` [prebuilt stack](../prebuilt.md),
ship a `fonts.conf` that lists only `/app/extra/noto-fonts/share/fonts` (no
include of `/etc/fonts/fonts.conf`), with `<cachedir prefix="xdg">fontconfig</cachedir>`
and strong generic aliases, point `FONTCONFIG_FILE` at it, and run the
runtime's `fc-cache` before the app starts so the app never scans a font file
itself ([CrealityPrint](../../../registry/io.github.crealityofficial.CrealityPrint/fonts.conf)).
Rejecting variable fonts by file name (`<rejectfont>` globs such as `*-VF.*`)
is not enough: GNOME's default Adwaita Sans is variable with a plain file name
([CrealityPrint#629](https://github.com/CrealityOfficial/CrealityPrint/issues/629)).
