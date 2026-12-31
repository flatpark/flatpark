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
  `home` ([command-line tools](solutions/command-line-tools.md)). AI agent apps
  are the other exception ([below](#ai-agent-apps)). Check where the app saves
  *without* a dialog, too: a quick-save or export default (one screenshot tool
  writes to `~/Desktop`) needs that directory, or the file lands in the sandbox and is
  lost.
- **GPU acceleration:** grant `--device=dri` by default for GUI apps (or a
  justified broader device grant that already includes it). CLI tools need it
  only when their features use the GPU.
- **The app's own `~/.something`:** Flatpak only redirects the XDG directories.
  An app that writes a dotdir in your home loses it on every restart unless the
  package grants it.
- **High-risk permissions** (running commands outside the sandbox, all devices,
  direct PipeWire access) are declared in `flatpark.yml`, argued for in the
  PR and reviewed by a maintainer. They are granted when the app's main feature
  needs them, or when leaving them out would take more overrides than a user
  can be expected to manage. The app page marks them with a warning.
  The whole home directory and writable access to the entire XDG configuration
  or data directory are medium-risk but must also be declared.
- **Notifications:** try the Notification portal before granting direct access
  to `org.freedesktop.Notifications`. Keep the direct grant when a notification
  the app needs fails through the portal, with a manifest comment above it
  saying what fails. For existing packages,
  remove the grant individually after verifying delivery and any required
  actions with the [notification test](../reviewers/testing-playbook.md#notifications-through-the-portal).
- **Printing and idle inhibition:** do not grant CUPS by default unless upstream
  grants it or printing is core to the app. Use the Inhibit portal wherever
  the app supports it. CUPS and ScreenSaver services are routine permissions.
- **Camera, network status and desktop preferences:** try the Camera,
  NetworkMonitor and Settings portals before granting direct access. Use
  [Camera testing](../reviewers/testing-playbook.md#camera-testing) or the
  [app portal tests](../reviewers/testing-playbook.md#app-portal-tests) before
  removing an existing grant. If direct access is needed, say what fails in a
  manifest comment.
- **Autostart:** test the Background portal when the app itself requests
  autostart through it. If the app writes its own autostart entry, block that
  write with `--nofilesystem=xdg-config/autostart` when a broader grant would
  otherwise allow it.
- **The developer decides for their own app.** When upstream says how they want
  the package to behave, we follow it, and declare what it needs.

## For agents

### Optional capabilities as overrides

Offer them as [`catalog.optional_overrides`](basics.md#app-detail-metadata) in
`flatpark.yml`. The app page shows each as a switch, with what it grants, the
command that turns it on and the one that restores the default; Parkland can
toggle it. The metainfo doesn't mention them.

```yaml
catalog:
  optional_overrides:
    - id: ssh-keys
      title:
        en: Use your host SSH keys
      detail:
        en: Lets saved sessions sign in with the keys in ~/.ssh.
      args: ["--filesystem=~/.ssh:ro"]
    - id: serial-ports
      title:
        en: Serial ports
      detail:
        en: Gives Electerm every device, which serial connections need.
      args: ["--device=all"]
```

Adapted from [Electerm](../../registry/org.electerm.Electerm/flatpark.yml).
That other apps on Flathub grant `home` makes a broad grant acceptable, not
necessary; ship the narrow one.

### AI agent apps

AI agent apps get `--filesystem=home` by default: AI IDEs, coding agents, and
general agent workspaces that do tasks on the user's files. The agent decides at
run time which files a task needs; the user can't name them in advance, and a
sandbox that shows it only a few folders breaks the tasks it exists for. The
same grant shares the agent CLIs' own directories (`~/.claude`, `~/.codex`,
`~/.pi`) with the host, so sessions and sign-ins persist and match a native
install.

- Declare it under `policy.dangerous_permissions` with the reason: an AI agent
  works on whatever in your home folder a task needs, so the app can read and
  change any file there, SSH keys and shell startup files included.
- Don't add grants that `home` already covers (`~/.app:create`), nor `--persist`,
  which Flatpak ignores once `home` is granted.
- Don't point an agent CLI's config directory into the sandbox
  (`CLAUDE_CONFIG_DIR`, `CODEX_HOME`): let it use the real one. The app's own
  state can stay in `XDG_DATA_HOME`.
- Offer the override that narrows it, keeping the agent's own directories and
  letting the user pick the rest (the app page lists the home grant itself,
  with its reason):

  ```yaml
  - id: limit-home
    title: {en: Only your project folders}
    detail: {en: Replaces access to your whole home folder with ~/.claude and the folders you choose.}
    args: ["--nofilesystem=home", "--filesystem=~/.claude:create"]
    input: folders
  ```

A plain chat client, which only attaches the files the user picks, is not an
agent app: it gets no file grant.

### USB and input devices

Flatpak 1.16 or later supports `--device=usb` for raw USB (`/dev/bus/usb`)
and `--device=input` for input devices (`/dev/input`). Neither exposes serial
ports, hidraw or video device nodes; use the USB or Camera portal when the app
supports it. These grants still expose a whole class of devices.

To avoid installation failures on older Flatpak versions that do not
recognize `usb` or `input`, keep `--device=all` without adding these newer
device types to the manifest when broad access is retained for compatibility.
Offer a narrower [optional override](#optional-capabilities-as-overrides) where applicable. Retain
`--device=dri` for GUI apps when narrowing device access. For example, on
Flatpak 1.16+:

```sh
flatpak override --user --nodevice=all --device=usb --device=dri <app-id>
flatpak override --user --nodevice=all --device=input --device=dri <app-id>
flatpak override --user --device=all <app-id> # restore broad access if needed
```

Choose only the grants the app needs. Explain the version requirement and
restoration command; describe untested alternatives as options to try, not as
verified replacements. In `dangerous_permissions`, explain why broad access is
retained rather than claiming no narrower grant exists when one does.

### GPU compute

CUDA-only packages use `--device=dri`: it exposes the NVIDIA compute device
nodes as well as the graphics devices. Offer `--device=all` as an
[optional override](#optional-capabilities-as-overrides), a compatibility
fallback whose detail explains the extra device access.
For ROCm and mixed CUDA/ROCm packages, keep `--device=all` where needed for
older Flatpak versions: only since Flatpak 1.18 does `--device=dri` also expose
`/dev/kfd`. Declare the broad grant as a high-risk permission as usual.

For a new CUDA package, follow the manifest and `flatpark.yml` of `com.ollama.Ollama`.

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

This is the most common severe bug in our history.

### Single files

Don't grant a single file (`--filesystem=~/.app.json`) that the app rewrites by
saving a temporary file and renaming it over the original. The grant is a bind
mount on that file, and the rename fails with `EBUSY`. Grant the directory
instead.

### Declaring high-risk permissions

Colours on the app page are review hints, not a safety rating:

- **Red:** reaches outside the sandbox, directly or indirectly. Always declared.
- **Amber:** broad access to files, devices or host services. The whole home
  folder (`home` or `~`, read-only included) and writable access to the whole
  `xdg-config` or `xdg-data` are declared too; other amber grants are not.
- **Grey / green:** routine grants, CUPS and the ScreenSaver service among them.

[`scripts/lib/permission-levels.mjs`](../../scripts/lib/permission-levels.mjs) is the
exact list; the site and the descriptor audit both read it. Red covers:

- **Host commands:** the sandbox escapes below, the full session or system bus,
  container and virtualisation sockets (Docker, Podman, libvirt), and bus
  services that run host code or install software (systemd, the desktop shell
  and its extensions, the window manager, dconf, package managers). A `:ro`
  mount of a socket doesn't make its API read-only, and a root-run daemon can
  be root-equivalent.
- **Code the host loads later:** write access to autostart entries, user
  services, desktop launchers, shell extension directories and configuration
  that names modules or commands to run (GTK, PKCS#11, office suite profiles).
  Read-only access to these is not red.
- **Other apps' permissions:** the portal permission store and writable Flatpak
  override files.
- **Credentials:** paths that hold keys, saved passwords or login sessions
  (`~/.ssh`, `~/.gnupg`, browser profiles, other apps' data under `~/.var/app`
  or `~/snap`), the keyring's bus names and online accounts. Reading is the
  risk, so `:ro` still counts.
- **The whole system:** `--device=all`, `--filesystem=host`, `/`, `host-os`,
  `host-etc` and the [PipeWire socket](#the-pipewire-socket).

How grants are matched:

- Aliases are the same grant: `~` and `home`, `xdg-config` and `~/.config`,
  `xdg-data` and `~/.local/share`, `/var/run` and `/run`.
- A parent directory counts as the sensitive path inside it. The whole home
  folder and the whole XDG directories are the exception: they stay amber,
  declared as above, and a writable grant's reason says the app could change
  startup files.
- A bus-name wildcard covers its base name and every subname, and owning a name
  also lets the app talk to it. `--own-name=org.kde.*` for a tray icon is
  therefore red; say in the reason that it is for the tray.

```yaml
policy:
  dangerous_permissions:
    - permission: --device=all
      reason: >-
        Talks to USB security keys directly over hidraw; Flatpak has no
        narrower grant for them.
```

The app page shows the declared reason beside each permission. Write it for a
user deciding whether to install: one or two
sentences, in English, on what the app does with the permission, not that it
"needs" it. A `:ro`, `:rw` or `:create` suffix doesn't matter: a declaration of
`--filesystem=home` covers `--filesystem=home:ro`. Argue the permission in the
PR as well.

The descriptor audit fails a permission requiring a declaration that isn't
declared, an entry without a `reason:` (or written as a bare string), and an
entry the manifest doesn't grant.

Reaching outside the sandbox (`--filesystem=host`, `--filesystem=/`,
`--talk-name=org.freedesktop.Flatpak`, and write access to Flatpak's override
files: `xdg-data/flatpak[/overrides]`, `~/.local/share/flatpak[/overrides]`,
`/var/lib/flatpak[/overrides]`, since an app that can write them can grant
itself any permission) is granted only when it is declared, argued in the PR,
needed by the app's feature, and reviewed by a maintainer. Read-only access to
those directories is not an escape.

See [running commands on the host](#running-commands-on-the-host) for when
`--talk-name=org.freedesktop.Flatpak` applies.

### Running commands on the host

Some apps are crippled without command-line tools: editors, IDEs, and above
all AI agent apps, which run `git`, `ssh`, `node`, language servers and
whatever the user has installed. The Platform runtimes have none of the
development tools. In order of preference:

1. **The Sdk runtime.** When what the app runs is `git`, `ssh`, `python3`,
   `make` or a compiler, take the Sdk matching its Platform
   ([development tools](formats/README.md#development-tools)). The tools are in
   the sandbox, the same on every host, and nothing leaves it. This is the
   default for IDEs, editors and coding agents.
2. **mise.** For the tools that differ from user to user and project to
   project (node, python, go and their versions), give the app
   [mise](toolchains.md): users install them inside the sandbox themselves.
3. **A script for one or two host tools.** When the feature needs a specific
   program only the host can have (`lsof` on host processes, a CLI the app
   manages), put a small script on `PATH` for each of those commands that runs
   it through `flatpak-spawn --host`, as
   [Enpass](../../registry/io.enpass.Enpass/io.enpass.Enpass.yml) does. An app
   that calls `flatpak-spawn` itself needs no script. The package then needs
   `--talk-name=org.freedesktop.Flatpak`, declared in
   `policy.dangerous_permissions`, argued for in the PR, with a `host-command`
   entry in `packaging:`. Forward only what the feature needs: not every command
   on the host's `PATH`.

A few agent packages forward every host command through a script of their own.
That was a shortcut: the ones moved to the Sdk keep it only as a fallback
after the sandbox tools, and the rest will follow. Don't copy it into a new
package.

### The PipeWire socket

Sound needs only `--socket=pulseaudio`: playback, the microphone and recording
what other apps play all go through it, on PipeWire desktops too. An app
with its own Pulse client that reads the authentication cookie itself also
needs `--filesystem=xdg-config/pulse:ro`
([Serein](../../registry/cz.viceverse.serein/cz.viceverse.serein.yml), whose
cpal uses a pure-Rust client). Cameras and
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
(the descriptor audit fails otherwise), and grant it only when the app's main
feature connects to the default socket itself rather than to the fd a portal
returns. [XerahS](../../registry/com.xerahs.XerahS/com.xerahs.XerahS.yml) is the
case: it records a ScreenCast node by passing `path=<node>` to a
`gst-launch-1.0 pipewiresrc` child, which can only use the default socket. A
feature that merely works better with direct access (a PipeWire output plugin,
a device watcher, sharing an app's audio with a screen share) is an
[override](#optional-capabilities-as-overrides) whose detail says what else it
opens.

To find out whether an app needs it, look in its binaries for
`pw_context_connect` (the default socket) as opposed to `pw_context_connect_fd`
(a portal's fd), then run the feature with
`flatpak run --nofilesystem=xdg-run/pipewire-0 <app-id>`. Chromium-based browsers
and Electron apps reach cameras and screen sharing through portal fds and don't
need it.

### Declaring changes to how the app runs

Declare packaging changes and reduced isolation under `packaging:` in
`flatpark.yml`, one entry per change, with a sentence in English and Chinese.
The site shows the resulting [packaging level](../project/trust.md#packaging-changes)
and flags **Reduced isolation** separately.

| Kind | When | Shown as | Allowed for |
|---|---|---|---|
| `support-files` | Libraries or tools added next to the app (prebuilt stacks, a second download) | Adapted | All; derived from the manifest, not declared |
| `seeded-config` | Settings written before first launch, e.g. turning off an updater that can't work | Adapted | All |
| `injected-code` | An `LD_PRELOAD` library or other code in the app's process (not the base app's stock `zypak-wrapper`, which every Chromium and Electron app uses) | Modified | Closed source only |
| `file-change` | Files in the vendor's build added, removed or changed | Modified | Closed source only |
| `runtime-install` | The vendor's installer runs at first launch with parts stood in for or its result changed (running it unmodified is not a change) | Modified | Closed source only |
| `host-command` | The app can run commands on the host (`flatpak-spawn --host`) | Reduced isolation | All, declared |
| `sandbox-off` | The app's own sandbox is turned off (`--no-sandbox`, `WEBKIT_DISABLE_SANDBOX`) | Reduced isolation | All, declared |

`audit-descriptor.mjs` fails a package whose scripts show one of these without
the matching entry. A wrapper that only sets environment variables or flags is
Unmodified. Declare flags or variables that turn off the app's sandbox as
`sandbox-off` even when the package is Unmodified. Leaving out parts of the
vendor package that can't work in Flatpak (a setuid `chrome-sandbox`, a
`pkexec` updater, a file-manager extension) is not a change.

**Automating upstream's documented install steps is not a change either.** Some
upstreams ship no ready-to-run Linux package, only a guide of manual steps:
install prerequisites, install a second official package, run the setup script
inside the download. `apply_extra` may carry out those steps with official
downloads. Running the vendor's own setup script unmodified is not a
`file-change`, even when it replaces or writes files in the vendor's tree,
because the guide tells every user to run it. The extra downloads count as
`support-files` (derived from the manifest; declare the entry too when a
sentence saying what they are helps), and what the setup records (a Java path, a
config line) as `seeded-config`. The package is Adapted, also for an open-source
app ([Autopsy](../../registry/org.sleuthkit.Autopsy/org.sleuthkit.Autopsy.yml)).

The limit is what the guide says. Getting a prerequisite from another official
source (a vendor JDK instead of the distribution's, a Debian package instead of
`apt install`) is fine, since it is a support file chosen in
[the usual order](prebuilt.md#when-to-use-one). Editing a file the guide doesn't
tell you to change, patching the setup script, or changing what it produces is
`file-change` (or `runtime-install`) as before. Name the guide and script in a
comment next to `packaging:` so a reviewer can check each step against it.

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
```

`manifest` is a path (`.yml` or `.json`) in the repository at `source_url`, which has to be an
`https://github.com/owner/repo` URL. The update sweep fetches that file
from the default branch twice a day and opens an issue when the finish-args,
the module names, or a shared module's archive URL differ.
`scripts/update/check-upstream-manifests.mjs` does the comparison. It never edits a
manifest, and the pin refresh still merges: the issue is the whole process.

Two ways to close it, both a pull request:

- Grant what a feature needs. A new permission is not always enough: a tool the
  feature runs may have to come with it, from a [prebuilt stack](prebuilt.md) if
  there is one.
- Differ on purpose, and say so where the difference is: in the package
  manifest's `finish-args` for a permission, in `flatpark.yml` for a module.

A permission upstream grants and the package does not stays in `finish-args`,
commented out under `FLATPARK_DROP:` and the reason. One the package grants
and upstream does not has `FLATPARK_ADD:` and the reason on the lines above
it. Metrolist ([flatpark#1821](https://github.com/flatpark/flatpark/issues/1821))
does both:

```yaml
finish-args:
  # FLATPARK_DROP: Upstream grants the full x11 socket, which sets DISPLAY
  # in a Wayland session too and keeps the app on XWayland: touchpad scrolling
  # in steps and no fractional scaling (flatpark#1821).
  # - --socket=x11
  # FLATPARK_ADD: X11 (AWT, and the wry sign-in window parented to it) only
  # in an X11 session; native Wayland everywhere else.
  - --socket=fallback-x11
```

The reason follows the colon and may run on over more comment lines. A
`FLATPARK_DROP` covers the `# - --arg` lines under its reason, one or more; a
`FLATPARK_ADD` covers the one `- --arg` line under its reason, so two added
permissions take two. `audit-descriptor` fails a directive with no reason or
no finish-arg under it, a commented-out finish-arg with no `FLATPARK_DROP`
above it, any other spelling of the keywords, and a directive in a package
with no `upstream.manifest`. When upstream catches up (it stops granting what
was dropped, or grants what was added) the check reports the directive as
stale, so delete it then.

A module upstream builds and the package does not goes in
`accept_missing_modules` in `upstream:`, with a comment saying why; one only
the package builds goes in `accept_extra_modules`.

A permission FlatPark never follows upstream on, across a family of packages or
all of them, goes in
[`config/upstream-manifest-filter.yml`](../../config/upstream-manifest-filter.yml)
instead of a directive in every package: under `missing_permissions` or
`extra_permissions`, with `apps:` app-id globs to scope it and a comment saying
why. A `*` in the permission matches any text: `--env=*` under
`extra_permissions` keeps the variables a package sets out of the diff, since
they point into the `/app/extra` layout or work around a bug and are [explained
in the manifest and
metainfo](basics.md#environment-variables-go-in-the-manifest). A variable
upstream sets and the package does not is still reported, and so is a different
value for one both set.

Only a module that is an archive on both sides has its URL compared. The app's
own module is a directory upstream and an extra-data tarball here, and that
tarball's URL moves on every release. A helper that upstream builds and this
package takes from a prebuilt stack as extra-data, such as `cups-client`, is
skipped too, so a new release of it upstream raises no issue; the stack's
manifest is where to bump it.
