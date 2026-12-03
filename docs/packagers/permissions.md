---
description: Which sandbox permissions a package grants, which it leaves to the user, and what has to be declared.
order: 5
---

# Permissions

A package grants the **smallest set of permissions that lets the app's main
feature work**, with a comment on each. Everything the app can do beyond that is
left off and documented as a `flatpak override` command in the app's
description, so each user decides. Permissions show on every app's page.

- **Files:** grant the directory the app works in by default (`xdg-pictures`
  for a screenshot tool, `xdg-music` for a player), not `home`. Files opened
  through the file chooser need no grant at all. A command-line tool is the
  exception: it is given files by path, with no file chooser, so it gets
  `home` ([command-line tools](solutions/command-line-tools.md)). Check where the app saves
  *without* a dialog, too: a quick-save or export default (one screenshot tool
  writes to `~/Desktop`) needs that directory, or the file lands in the sandbox and is
  lost.
- **The app's own `~/.something`:** Flatpak only redirects the XDG directories.
  An app that writes a dotdir in your home loses it on every restart unless the
  package grants it.
- **High-risk permissions** (running commands outside the sandbox, devices,
  direct PipeWire access, the whole home directory) are declared in `flatpark.yml`, argued for in the
  PR and reviewed by a maintainer. They are granted when the app's main feature
  needs them, or when leaving them out would take more overrides than a user
  can be expected to manage. The app page marks them with a warning.
- **The developer decides for their own app.** When upstream says how they want
  the package to behave, we follow it, and declare what it needs.

## For agents

### Optional capabilities as overrides

Put them in the metainfo description, where the app page shows them, with a line
that undoes them:

```xml
<p>A few optional capabilities are not granted by default; enable the ones you
   need with "flatpak override":</p>
<ul>
  <li>Reuse your host SSH keys: <code>flatpak override --user --filesystem=~/.ssh:ro org.electerm.Electerm</code></li>
  <li>Serial ports: <code>flatpak override --user --device=all org.electerm.Electerm</code></li>
  <li>Undo all of these: <code>flatpak override --user --reset org.electerm.Electerm</code></li>
</ul>
```

Adapted from [Electerm](../../registry/org.electerm.Electerm/org.electerm.Electerm.metainfo.xml).
That other apps on Flathub grant `home` makes a broad grant acceptable, not
necessary; ship the narrow one.

### Home-directory dotdirs

Inside the sandbox `$HOME` is still `/home/<user>`, an almost empty overlay;
only `XDG_CONFIG_HOME`, `XDG_DATA_HOME` and `XDG_CACHE_HOME` point into
`~/.var/app/<id>/`. An app that writes `$HOME/.app` (Java's `user.home`, Node's
`os.homedir()`, Go's `UserHomeDir`) writes into a tmpfs that disappears on exit.
Check with `flatpak run --command=sh <id> -c 'echo $HOME; ls -la $HOME'`, and
after a restart.

- **The app's own directory:** `--filesystem=~/.app:create`. It lives in the
  real home, so it is shared with a native install and the user can find it.
  Or `--persist=.app`, which keeps it under `~/.var/app/<id>/` instead.
  `--persist` is ignored when `home` or `host` is also granted.
- **Another tool's directory** the app reads (an editor reading CLI configs):
  grant it **without** `:create`. With it, every tool the user never installed
  gets an empty directory in their home, and apps that take "the directory
  exists" to mean "the tool is installed" get it wrong.
- **A lock file in that directory:** apps that keep their single-instance lock
  there start a second copy when it is lost, which then fails on a port the
  first one holds.
- **Look for the app's own setting first.** An environment variable that moves
  a directory (`PI_DESKTOP_DATA_DIR`) set in the wrapper
  needs no grant. A tool that finds its store through `XDG_DATA_HOME` (OpenCode,
  Goose) is never read through a grant alone, since Flatpak points that variable
  into the sandbox; set the tool's own variable to the real path instead.

This is the most common severe bug in our history: four apps lost settings or
data on every restart for this reason before it was understood.

### Single files

Don't grant a single file (`--filesystem=~/.app.json`) that the app rewrites by
saving a temporary file and renaming it over the original. The grant is a bind
mount on that file, and the rename fails with `EBUSY`. Grant the directory
instead.

### Declaring high-risk permissions

List them under `policy.dangerous_permissions` in `flatpark.yml` and explain each
in the PR. Reaching outside the sandbox (`--filesystem=host`, `--filesystem=/`,
`--talk-name=org.freedesktop.Flatpak`, and write access to Flatpak's override
files: `xdg-data/flatpak[/overrides]`, `~/.local/share/flatpak[/overrides]`,
`/var/lib/flatpak[/overrides]`, since an app that can write them can grant
itself any permission) is granted only when it is declared, argued in the PR,
needed by the app's feature, and reviewed by a maintainer. Read-only access to
those directories is not an escape.

[Enpass](../../registry/io.enpass.Enpass/io.enpass.Enpass.yml) is the example.
It checks which browser is behind its extension's local connection by running
`lsof` and reading `/proc`, which can't work in the sandbox. Instead of
patching Enpass, the package puts small `lsof`, `readlink` and `cat` scripts on
`PATH` that run the real commands on the host through `flatpak-spawn --host`.
Nothing is injected into Enpass, but the package needs
`--talk-name=org.freedesktop.Flatpak`, which lets the app run any host command:
it declares that, and its page says so. Enpass's scripts predate
flatpark-spawn; a new package whose app needs host commands uses
[flatpark-spawn](#running-commands-on-the-host) instead of scripts of its own.

### Running commands on the host

Some apps are crippled without the host's command-line tools: editors, IDEs,
and above all AI agent apps, which run `git`, `node`, `gh`, language servers and
whatever the user has installed. In the sandbox those are missing or the wrong
versions. For these apps FlatPark has
[flatpark-spawn](../../registry/org.flatpark.Spawn/flatpark.yml), a
[shared extension](extensions.md#shared-extensions): when the app runs a
command the host has, it runs on the host, in the user's login-shell `PATH`, and
its exit code, output and signals come back as if it had run in the sandbox.
The app itself is not changed. What runs where, and its limits, are in its
[README](https://github.com/flatpark/flatpark-spawn#what-runs-where).

Use it rather than writing `flatpak-spawn --host` scripts or bundling another
host bridge: it is one piece of code, open source and maintained here, and the
audit below holds every app that uses it to the same rules.

**It is off until the user switches it on.** The package only makes
flatpark-spawn available. The app ships without
`--talk-name=org.freedesktop.Flatpak`, the permission flatpark-spawn needs, so
it runs in its sandbox like any other app and flatpark-spawn does nothing at
all. A user who wants the host's tools in the app switches it on for that app,
and chooses how much of the app's work goes to the host: its
[level](https://github.com/flatpark/flatpark-spawn#levels).

| Level | What the app's normal operation runs on the host |
|---|---|
| `off` | nothing (without the permission, every app is here) |
| `explicit` | only what is asked for explicitly: `flatpark-spawn CMD`, `host-spawn`, a terminal's host shell, and shims |
| `listed` | the above, and the commands listed under `forward` |
| `fallback` (the default once switched on) | what the sandbox lacks (`git`, `node`, `gh`), and what `forward` lists; the sandbox's own `sh`, `cat`, `python3` stay there |
| `full` | everything the host has, the host's copy first |

The levels narrow what the app's ordinary work puts on the host. They are not a
security boundary: an app holding the permission can reach the host itself.
Only `off` together with removing the permission is one.

**How users switch it on**, with VS Code as the example. The first time, the
app doesn't have the permission yet, so the command gets it for that one run;
setting a level then gives the app the permission for good, with
`flatpak override --user`:

```sh
flatpak run --talk-name=org.freedesktop.Flatpak --command=flatpark-spawn com.visualstudio.code set com.visualstudio.code level=fallback shims+=git
```

After that, without `--talk-name`:

```sh
flatpak run --command=flatpark-spawn com.visualstudio.code check com.visualstudio.code
flatpak run --command=flatpark-spawn com.visualstudio.code set com.visualstudio.code level=listed forward+=node
flatpak run --command=flatpark-spawn com.visualstudio.code set com.visualstudio.code level=off
```

`set` writes the host's `~/.config/flatpark-spawn/config.yaml`, keeping its
comments, and `level=off` also takes the permission away again. Granting
`--talk-name=org.freedesktop.Flatpak` in Flatseal or with
`flatpak override --user --talk-name=org.freedesktop.Flatpak <app-id>` works
too: the app then runs at the default level, `fallback`, or the one
config.yaml gives it. Taking it away (`flatpak override --user
--no-talk-name=org.freedesktop.Flatpak <app-id>`) switches flatpark-spawn off.

**The package** has these, and nothing else for flatpark-spawn:

- the extension point and its mount point, as in
  [using a shared extension](extensions.md#using-a-shared-extension);
- the command in the app's `PATH`, which the `flatpak run --command=flatpark-spawn`
  above needs:

  ```yaml
  build-commands:
    - mkdir -p /app/lib/flatpark-spawn
    - ln -s /app/lib/flatpark-spawn/bin/flatpark-spawn /app/bin/flatpark-spawn
  ```

- one line in the launcher, before it starts the app:

  ```sh
  [ -r /app/lib/flatpark-spawn/enable.sh ] && . /app/lib/flatpark-spawn/enable.sh
  exec /app/extra/vendor/app "$@"
  ```

  It does nothing when the extension or the permission is missing, and works
  under `set -eu`. A command the app has to keep running from its own sandbox
  although the host has one of the same name goes in `FLATPARK_SPAWN_LOCAL`,
  set in the launcher (`export FLATPARK_SPAWN_LOCAL=python3:ssh`);
- a `packaging:` entry of kind `host-command`, so its page shows that the app
  can be switched on to run commands on the host
  ([declaring changes](#declaring-changes-to-how-the-app-runs));
- **no** `--talk-name=org.freedesktop.Flatpak` in `finish-args` (nor a `.*`
  name that covers it, nor `--socket=session-bus`): the user grants it, the
  package can't.

**The metainfo** tells users, in the description:

- that the app runs in its sandbox, and flatpark-spawn is off, until they
  switch it on;
- what switching it on gives this app, and the command to do it, with the
  level (and lists) you recommend below;
- how to switch it off again.

For VS Code:

```xml
<p>
  The app runs in its sandbox and can't use the tools installed on your
  system. To let it run them (git, node, language servers), switch on
  flatpark-spawn for it:
</p>
<p>
  flatpak run --talk-name=org.freedesktop.Flatpak --command=flatpark-spawn com.visualstudio.code set com.visualstudio.code level=fallback shims+=git
</p>
<p>
  Commands it then runs on the host run as you, outside the sandbox. To switch
  it off again: flatpak run --command=flatpark-spawn com.visualstudio.code set com.visualstudio.code level=off
</p>
```

#### Recommended levels

The level and lists to put in the metainfo's command, by kind of app. An app
can differ from its row; say why in the PR.

| Kind of app | Level | Lists | Why |
|---|---|---|---|
| AI agent desktop apps | `fallback` | as the app needs | The sandbox's own tools (the runtime's `sh`, coreutils) stay in the sandbox, and what it lacks (`git`, `node`, `mise`, `gh`) comes from the host: less goes to the host by accident than with `full` |
| IDEs and editors | `fallback` | VS Code and its forks (VS Code, Cursor, Trae, Qoder, Kiro, CodeBuddy, AntigravityIDE): `shims+=git` | Their extension host has no preload library, so the `git` an extension runs reaches the host only through a shim |
| Terminals and SSH clients | `explicit` | none | They only need to open a shell on the host (an explicit call), not to forward commands on their own |
| Apps that call one or two host tools | `listed` | `forward+=` those commands, e.g. Enpass `lsof`, `readlink`, `cat`; Aptakube `kubectl`, `aws`, `az`, `gcloud`; tavern `brew` | The smallest surface that covers what the app needs |

#### What the audit checks for flatpark-spawn

`audit-descriptor.mjs` takes an app as using flatpark-spawn when its manifest
declares `org.flatpark.Spawn` under `add-extensions`, or when any of its files
(manifest, launcher, scripts; comments, the metainfo and `flatpark.yml` aside)
mentions `flatpark-spawn`. It then fails the app, saying which, when:

- the manifest doesn't declare `org.flatpark.Spawn` (it bundles or reaches for
  flatpark-spawn some other way);
- the extension point's `version` isn't `'1'`, its `directory` isn't
  `lib/flatpark-spawn`, it has `autodelete: true` or `no-autodownload: true`, or
  no build command runs `mkdir -p /app/lib/flatpark-spawn`;
- no build command links the command into `PATH`: a symbolic `ln` (`-s`,
  `-sf`, `--symbolic`) from `/app/lib/flatpark-spawn/bin/flatpark-spawn`
  (or `${FLATPAK_DEST}/lib/...`, or `../lib/...`) to
  `/app/bin/flatpark-spawn` or the directory `/app/bin`
  (or `${FLATPAK_DEST}/bin`). It looks where it looks for the `mkdir`: the
  manifest and the package's scripts, comments aside. A copy doesn't count:
  the mount point is empty when the app is built;
- `finish-args` give the app `org.freedesktop.Flatpak`:
  `--talk-name=org.freedesktop.Flatpak`, a `--talk-name` or `--own-name`
  ending in `.*` that covers it, or `--socket=session-bus`. Declaring it in
  `policy.dangerous_permissions` doesn't change that;
- `packaging:` has no `host-command` entry.

There is no allow-list of apps: with the permission out of the package, the
user decides per app, and the review checks the package like any other.

### The PipeWire socket

Sound needs only `--socket=pulseaudio`: playback, the microphone and recording
what other apps play all go through it, on PipeWire desktops too. Cameras and
screen sharing go through the Camera and ScreenCast portals, which ask the user
and hand the app a PipeWire connection that sees only what was shared. Neither
needs `--filesystem=xdg-run/pipewire-0`.

That grant puts the PipeWire daemon's own socket in the sandbox, and WirePlumber
gives a Flatpak client read and use rights on every object in the graph.
Measured with PipeWire 1.6 and WirePlumber 0.5, an app holding it can:

- open any camera, with no `--device` grant and no portal asking;
- record any other app's video stream, including the streams the ScreenCast
  portal creates for another app's screen share;
- see every device and stream and link any output to any input; the links stay
  after the app exits.

It can't change settings: its writes to PipeWire's metadata (the default
devices) are refused. `:ro` changes nothing, since a read-only bind of a socket
can still be connected to.

So it is a high-risk permission. Declare it in `policy.dangerous_permissions`
(the descriptor audit warns otherwise), and grant it only when the app's main
feature connects to the default socket itself rather than to the fd a portal
returns. [XerahS](../../registry/com.xerahs.XerahS/com.xerahs.XerahS.yml) is the
case: it records a ScreenCast node by passing `path=<node>` to a
`gst-launch-1.0 pipewiresrc` child, which can only use the default socket. A
feature that merely works better with direct access (a PipeWire output plugin,
a device watcher, sharing an app's audio with a screen share) is an
[override](#optional-capabilities-as-overrides) whose line says what else it
opens, as in [DeaDBeeF](../../registry/io.sourceforge.deadbeef/io.sourceforge.deadbeef.metainfo.xml).

To find out whether an app needs it, look in its binaries for
`pw_context_connect` (the default socket) as opposed to `pw_context_connect_fd`
(a portal's fd), then run the feature with
`flatpak run --nofilesystem=xdg-run/pipewire-0 <app-id>`. Chromium-based browsers
and Electron apps reach cameras and screen sharing through portal fds and don't
need it.

### Declaring changes to how the app runs

Anything a package does beyond starting the vendor's build goes under
`packaging:` in `flatpark.yml`, one entry per change, with a sentence in English
and Chinese. The site shows the resulting
[packaging level](../project/trust.md#packaging-changes).

| Kind | When | Level | Allowed for |
|---|---|---|---|
| `support-files` | Libraries or tools added next to the app (prebuilt stacks, a second download) | Adapted | All; derived from the manifest, not declared |
| `seeded-config` | Settings written before first launch, e.g. turning off an updater that can't work | Adapted | All |
| `injected-code` | An `LD_PRELOAD` library or other code in the app's process | Modified | Closed source only |
| `file-change` | Files in the vendor's build added, removed or changed | Modified | Closed source only |
| `runtime-install` | The vendor's installer runs at first launch with parts stood in for or its result changed (running it unmodified is not a change) | Modified | Closed source only |
| `host-command` | The app can run commands on the host (`flatpak-spawn --host`), or can be switched on to ([flatpark-spawn](#running-commands-on-the-host)) | Reduced isolation | All, declared |
| `sandbox-off` | The app's own sandbox is turned off (`--no-sandbox`, `WEBKIT_DISABLE_SANDBOX`) | Reduced isolation | All, declared |

`audit-descriptor.mjs` fails a package whose scripts show one of these without
the matching entry. A wrapper that only sets environment variables or flags is
Unmodified and declares nothing. Leaving out parts of the vendor package that
can't work in Flatpak (a setuid `chrome-sandbox`, a `pkexec` updater, a
file-manager extension) is not a change.

An open-source app that can't work without injected code or changed files is not
listed; the fix belongs upstream.

### When the developer has asked

If upstream states what they want — more permissions, fewer, a different
default — apply it in its own PR, declare what needs declaring, and link their
request. The narrow default above is for when they haven't said.

### When upstream's Flatpak manifest changes

The pin sweep rewrites the download and nothing else. Finish-args and modules
stay as they were the day the package was written. A package whose upstream
publishes a Flatpak manifest opts into a diff, in `flatpark.yml`:

```yaml
upstream:
  manifest: packaging/linux/flatpak/com.example.App.yml
  accept_missing_permissions:
    # Update checks stay opt-in; the metainfo documents the override.
    - --share=network
```

`manifest` is a path (`.yml` or `.json`) in the repository at `source_url`, which has to be an
`https://github.com/owner/repo` URL. The update sweep fetches that file
from the default branch twice a day and opens an issue when the finish-args,
the module names, or a shared module's archive URL differ.
`scripts/check-upstream-manifests.mjs` does the comparison. It never edits a
manifest, and the pin refresh still merges: the issue is the whole process.

Two ways to close it, both a pull request:

- Grant what a feature needs. A new permission is not always enough. WordCraft's
  print dialog runs `lpstat` and `lp`, which the runtime does not ship, so the
  CUPS socket comes with the tools. Upstream builds them in a module; here they
  come from the prebuilt `cups-client` stack, in a module of the same name
  ([prebuilt stacks](prebuilt.md)).
- Leave it out on purpose, and add the finish-arg to
  `accept_missing_permissions` or the module name to `accept_missing_modules`,
  with a comment saying why. A permission this package grants and upstream
  does not goes in `accept_extra_permissions`.

A permission FlatPark never follows upstream on, across a family of packages
or all of them, goes in [`config/upstream-manifest-filter.yml`](../../config/upstream-manifest-filter.yml)
instead of every package's accept list: under `missing_permissions` or
`extra_permissions`, with `apps:` app-id globs to scope it and a comment saying
why. ArtCraft's self-updater grants (`--talk-name=org.freedesktop.Flatpak` and
its versions folder) are recorded there for `ai.storyteller.*` and
`ai.artcraft.*`.

Only a module that is an archive on both sides has its URL compared. The app's
own module is a directory upstream and an extra-data tarball here, and that
tarball's URL moves on every release. A helper that upstream builds and this
package takes from a prebuilt stack as extra-data, such as `cups-client`, is
skipped too, so a new release of it upstream raises no issue; the stack's
manifest is where to bump it.
