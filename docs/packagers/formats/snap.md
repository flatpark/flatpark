---
description: Unpacking an upstream Snap without snapd.
order: 4
---

# Snaps

A Snap is a SquashFS image starting at byte zero. Unpack it with the same
`appimage-tools` stack used for [AppImages](appimage.md), then run the
app itself on the Flatpak runtime, without snapd.

## For agents

### Unpacking and running

Follow the [AppImage manifest pattern](appimage.md#the-manifest), keeping
the extractor outside the managed extra-data block and the Snap inside it.
Unpack with `unsquashfs` directly, without `appimage-offset` or `-o`:

```sh
./appimage-tools/bin/unsquashfs -quiet -no-progress -no-xattrs -d app app.snap
chmod 755 app
```

Check for the app's executable and resources, then remove the downloaded
Snap and extractor. Keep the app's directory layout; extract only the
needed files if it carries Snap launchers or system libraries
([AirDash](../../../registry/io.flown.airdash/apply_extra.sh),
[NordPass](../../../registry/com.nordpass.NordPass/apply_extra.sh)).
Read the command, command chain, environment, base and content plugs in
`meta/snap.yaml`. Start the real executable, adapting the paths it needs
instead of relying on `$SNAP` or content mounts. Choose the
[runtime](README.md#choosing-the-runtime) by the app's dependencies, not
the Snap base.

### Resolve updates

Resolve the actual download source:

- **GitHub Releases:** use the [usual resolver](../basics.md#resolve-updatesh)
  and match the exact Snap asset for the target arch
  ([Image Optimizer](../../../registry/com.antonreshetov.image-optimizer/resolve-update.sh)).
- **Snap Store:** fetch `https://api.snapcraft.io/v2/snaps/info/<name>` with
  the header `Snap-Device-Series: 16`. Select exactly one `channel-map`
  entry for the intended stable track and arch (e.g. `latest/stable`,
  `amd64` for `x86_64`). Return `.version`, the date from
  `.channel."released-at"`, `.download.url` and `.download.size`, using
  the manifest's fixed filename
  ([AirDash](../../../registry/io.flown.airdash/resolve-update.sh),
  [NordPass](../../../registry/com.nordpass.NordPass/resolve-update.sh)).
  Reporting the size lets the updater detect a changed URL or size even
  when the version stays the same. The updater computes the SHA-256 pin;
  the Store's SHA3-384 is not a SHA-256 digest.
