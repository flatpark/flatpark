---
description: The checks every new listing and every change we make to a package goes through before it ships, and how to run each one.
order: 2
---

# Testing playbook

FlatPark doesn't put a human review on every listing and update; it tests
instead. Every **new listing**, and every **change we make to a package**
(permissions, runtime, wrapper, build steps, prebuilt stacks), goes through the
checks below before its PR merges. A version bump from upstream only goes
through the first one, automatically.

Most checks come from past failures; the
[incident list](../reference/incidents.md) names which. The record shows that
fixing is fast and finding is slow: data loss appears only after a restart, a
crash only after pressing play. So the checks are about doing those things
before users do.

| Check | Catches |
|---|---|
| [It unpacks as a system install](#it-unpacks-as-a-system-install) | Wrong size, `chown` as root, renamed files, dead pins |
| [It starts and draws](#it-starts-and-draws) | Crash at start, blank or see-through windows, a Qt platform that isn't there |
| [Data survives a restart](#data-survives-a-restart) | Settings and data written to a folder that vanishes |
| [Nothing new in the home folder](#nothing-new-in-the-home-folder) | Folders created where they shouldn't be, files leaking to the host desktop |
| [Window class](#window-class) | Windows not grouped under the app's icon |
| [Bus names: tray, media, second launch](#bus-names-tray-media-second-launch) | No tray icon, dead media controls, a second instance |
| [Notifications through the portal](#notifications-through-the-portal) | Unneeded direct access, missing notices or actions |
| [The main feature](#the-main-feature) | Everything the others miss |

If the main feature can't be tested here (it needs an account, a login or
hardware we don't have), the app isn't listed until someone who can has tested
it, or its developer confirms it works.

For apps where a packaging failure could cause irreversible data loss, loss
of access to credentials or financial loss, run the additional
[failure-scenario tests](#applications-with-irreversible-failure-consequences)
on new listings and significant packaging changes (including submissions
from upstream).

**Batch changes** (a runtime upgrade, a prebuilt re-cut) run the first check on
every affected app and the whole list on one app of each stack; see
[batch changes](batch-changes.md).

## For agents

Run every check on a build installed from a local repository
([submitting an app](../packagers/submitting.md#test)), never on the host, and
never with `FLATPAK_USER_DIR`. Running a downloaded binary on the host "just to
check" can register handlers and rewrite the user's `mimeapps.list`; use `ldd`
on it, or the sandbox. Don't launch an app the user really uses with their own
data: `--env=XDG_DATA_HOME=…` doesn't redirect every app (tdesktop-based
clients read and wrote a logged-in profile that way), so test with a separate
install or a data directory you have checked is the one in use. Before launching from an IDE terminal, strip
`ELECTRON_RUN_AS_NODE` and `ELECTRON_NO_ATTACH_CONSOLE`
(`env -u … flatpak run`). Check `~/.local/share/flatpak/overrides/global`
first: a global override can make a permission look granted when the package
doesn't grant it. When done, `flatpak kill <app-id>`, but leave the install and
its data for the person to try the app themselves; clean up as in
[cleaning up after a run](../packagers/cleanup.md) only after the PR is open
and they agree (step 4 of the [packaging playbook](../packagers/playbook.md)).

In the PR, say honestly what you tested and what you couldn't; a line per
check is enough. Problems a reviewer finds come up in review.

### It unpacks as a system install

```sh
./scripts/check-apply-extra.sh <app-id>
```

Downloads the real pinned files, checks `sha256` and `size`, and runs
`apply_extra.sh` as root without capabilities, offline, with only the runtime
and `/app/extra` visible: what a system-wide install does and a `--user`
install never shows. CI runs it on every PR that changes a pin and before every
automatic update. Then install with `publish.sh --verify`, or from a build
[in the CI image](../packagers/submitting.md#in-the-ci-image).

### It starts and draws

Launch on a private display so nothing lands on the user's desktop, and look at
the window:

```sh
Xwayland :99 -hidpi -geometry 1400x900 &
DISPLAY=:99 flatpak run <app-id> &
sleep 8; ffmpeg -loglevel error -f x11grab -video_size 1400x900 -i :99 -frames:v 1 /tmp/shot.png
flatpak kill <app-id>; kill %1
```

- Set `DISPLAY=:99` in the **host** environment. `--env=DISPLAY=:99` still binds
  the real display's socket and the window opens on the user's screen.
- Electron: add `--nosocket=wayland --socket=x11 --env=XDG_SESSION_TYPE=x11`.
  Tauri: `--env=GDK_BACKEND=x11`. GTK apps whose manifest has only
  `fallback-x11` need `--socket=x11` too.
- A rootful `Xwayland :99` accepts XTEST input: click about 0.3 s after moving
  the pointer, type slowly (about 0.12 s a key), and expect the first click on a
  new dialog only to focus it. A host input method can grab XTEST keys.
- Look at the screenshot: a blank, black or see-through window is a failure
  even if the process runs. For WebKit apps, check the web process is alive
  (`cat /proc/<pid>/task/*/children`).
- Close the display as soon as the test ends; an idle rootful Xwayland shows as
  a black window on the user's desktop.

### Notifications through the portal

For an app that sends desktop notifications, start on a session with a working
[Notification portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.Notification.html).
With the app stopped, run it without direct access for this launch:

```sh
flatpak run --no-talk-name=org.freedesktop.Notifications <app-id>
```

Trigger a notification from the app. Check the desktop's notification history
if the banner is hidden, and try any required click or button action. To see
which API the app uses, start this monitor before triggering the event:

```sh
dbus-monitor --session --profile \
  "type='method_call',interface='org.freedesktop.portal.Notification',member='AddNotification'" \
  "type='method_call',interface='org.freedesktop.Notifications',member='Notify'"
```

`--profile` prints one line per call with its sender and member, enough to see
the route; drop it to see the title and body and match the call to the event.
A portal backend calls `Notify` itself after receiving `AddNotification`, so a
`Notify` right after the portal call is the backend, not the app. A call alone
establishes the route; verify delivery and actions separately. If the app
should open from a notification after it was closed, try that too: whether the
portal launches it depends on the backend. If the event fails, repeat it with
the original grant and record what changed. If the portal backend is
unavailable, the event needs an account you lack, or delivery or actions can't
be checked, record that limitation and leave an existing grant in place.
Once the test passes, remove the grant and repeat the event on a local build
without it.

### App portal tests

Stop the app before launching with the direct grant denied. Start this monitor
on the desktop session before launch:

```sh
dbus-monitor --session --profile \
  "interface='org.freedesktop.portal.NetworkMonitor'" \
  "interface='org.freedesktop.portal.Settings'" \
  "interface='org.freedesktop.portal.Background'"
```

For Background, drop `--profile` and add these match expressions to see the
request arguments, returned handle and response:

- `"type='method_return',sender='org.freedesktop.portal.Desktop'"`
- `"interface='org.freedesktop.portal.Request',member='Response'"`

Match the response to the request handle.

- **NetworkMonitor:** launch with `--system-no-talk-name=org.freedesktop.NetworkManager`
  and keep `--share=network`. Look for `GetStatus` or individual
  status reads. Check that the app reports the right state and, if it reacts
  to network changes, test `changed` on a disposable connection.
- **Settings:** deny the relevant host settings grant, such as a dconf or
  settings-file grant. Set the app to follow the desktop, then check the
  setting it uses and its reaction to a change. Look for `Read`, `ReadOne` or
  `ReadAll` and, for live updates, `SettingChanged`.
- **Background:** first check whether the app calls `RequestBackground` when
  you turn on its background or launch-at-login option. For launch at login,
  check that the request sets `autostart`. If the app writes to
  `~/.config/autostart` directly, block that write with
  `--nofilesystem=xdg-config/autostart` where needed and skip the portal test.
  For apps that call the portal, deny direct autostart directory access and
  check the portal response. Close the window and check that background work
  continues. For autostart, check the entry the portal creates and launch on
  the next login in a test session. Disable the option afterwards.

Match a call to the app and check the result separately. If a feature fails,
compare with its original grant. Record missing hardware, backend or consent
as a test limitation. Keep existing grants where the replacement or another
use of the grant still needs verification.

### Data survives a restart

1. Start the app and change something it keeps: a setting, a note, a login.
2. Quit, `flatpak kill <app-id>`, and start it again. The change must be there.
3. Repeat from a **fresh first run** with no `~/.var/app/<app-id>` and no
   granted dotdir on the host: `:create` and `--persist` behave differently
   when the folder doesn't exist yet.
4. For an Electron or Chromium app that keeps a login, repeat on a KDE session
   too, or check `flatpak info --show-permissions <app-id>`: `org.kde.kwalletd5`
   and `org.kde.kwalletd6` must sit beside `org.freedesktop.secrets`. Chromium
   picks KWallet on KDE, and without the grant the login is lost on quit
   ([keyrings](../packagers/solutions/system-services.md#saved-passwords-and-keyrings)).

Then look where it wrote: `~/.var/app/<app-id>/` and any dotdir the package
grants. An app that writes into `$HOME/.something` without a grant writes into
a folder that vanishes on exit
([permissions](../packagers/permissions.md#home-directory-dotdirs)).

### Nothing new in the home folder

```sh
ls -A ~ > /tmp/home-before; ls -A ~/.config/autostart ~/.local/share/applications >> /tmp/home-before
# … run the app, use it, quit …
ls -A ~ > /tmp/home-after;  ls -A ~/.config/autostart ~/.local/share/applications >> /tmp/home-after
diff /tmp/home-before /tmp/home-after
```

Anything new must be the app's own data in a granted folder. Folders for tools
the user doesn't have, desktop entries or autostart files with
`Exec=/app/extra/…`, and shortcuts on the desktop are failures.

### Window class

Measure the class of the app's main window and compare it with
`StartupWMClass` in the desktop file:

- X11 (on `:99`): walk every window with `XQueryTree` and read
  `XGetClassHint`. Don't filter on `XFetchName`; Electron main windows set only
  `_NET_WM_NAME`.
- Wayland compositors: the client list (`hyprctl clients -j`, the compositor's
  equivalent).

They must be equal.

### Bus names: tray, media, second launch

```sh
DISPLAY=:99 flatpak run --log-session-bus <app-id> 2>&1 | grep -E 'Filtering|RequestName|ownership'
busctl --user list | grep -E 'StatusNotifierItem|org.mpris|<app-id>'
```

- **Any `Filtering …` line for a name the app tries to own is a failure.**
- **Tray:** if the app has one, a `StatusNotifierItem` name or registration
  appears. If it can start minimized, try that on Wayland too: the busy cursor
  must clear without waiting for a window to open.
- **Media:** if the app plays audio or video, play something and check an
  `org.mpris.MediaPlayer2.*` name appears. Chromium registers it only during
  playback: start the app with `--remote-debugging-port=9333` and play a
  generated tone over CDP with `new Audio(<blob URL of a WAV>)`. On a machine
  with no audio device, load a null sink first
  (`pactl load-module module-null-sink`).
- **Second launch:** for a single-instance app, start it again; the second must
  exit at once and leave one owner on the bus.

### The main feature

Do what the app is for, as stated in the PR: play a track, open and save a
document, connect to a server, take a screenshot, sync. Use the paths a user
would use:

- **Desktop integration:** try any advertised URI scheme from another app,
  and document search or thumbnail helpers from the desktop if provided upstream.
- **File dialogs:** apps that call the file chooser portal open the dialog on
  the real desktop, out of reach of `:99`. A fake portal on a private session bus
  can answer it, but a private bus can start a second document portal and,
  when closed, unmount `/run/user/$UID/doc`; check the mount afterwards and
  `systemctl --user restart xdg-document-portal` if it's gone. For an app that
  downloads or saves files, save twice in a row on the real desktop: the second
  dialog must open in a real folder, not a `/run/flatpak/doc/<id>` path the
  host file chooser can't find.
- **Sound, cameras and screen capture:** play and record through the
  PulseAudio socket (with no audio device, load the null sink above).
  See [Camera testing](#camera-testing) for camera access. A screen share
  needs someone at the desktop to pick a screen; if nobody did, say so in the
  PR. A package that grants `xdg-run/pipewire-0` runs the feature that needs
  it again with `--nofilesystem=xdg-run/pipewire-0`, and the PR says what
  broke; if nothing did, the grant goes
  ([the PipeWire socket](../packagers/permissions.md#the-pipewire-socket)).
- **GPU compute:** run a real workload (e.g. inference or image generation)
  with the package's default device permissions, without broader overrides.
  Check the backend's logs or GPU monitoring during the workload to confirm
  that computation actually runs on the intended GPU. Startup or GPU detection
  alone is not enough; silent CPU fallback is a failed GPU test. Record the GPU,
  Flatpak version, backend and result in the PR. If suitable hardware is
  unavailable, report it as untested
  ([GPU compute permissions](../packagers/permissions.md#gpu-compute)).
- **USB and input devices:** test the actual hardware feature, not just launch
  or device detection. When offering narrower device access, test the metainfo's
  device flags with `flatpak run` instead of a persistent override. Record the
  hardware, Flatpak version and result. If the
  optional override was not tested, say so; don't claim it works
  ([USB and input devices](../packagers/permissions.md#usb-and-input-devices)).
- **Saved passwords:** check an item was created over Secret Service, and delete
  test items afterwards.
- **Helpers the app shells out to** (`ffmpeg`, `gs`, `git`): run the feature
  that uses them. An app that only checks a command exists reports it
  available even when it can't run.
- **Can't test it:** say exactly what and why in the PR. Hold the listing until
  a tester or the developer confirms; don't merge on the hope it works. Add
  the `needs-testers` label to the PR: once pr-checks passes, the PR gets a
  test repository at `https://test.flatpark.org/pr/<N>/` and a comment with
  the install commands ([testing a PR build](../users/testing.md)). The label
  only finds testers; the listing is still held until one confirms in the PR.
  Don't hand a tester a `.flatpak` bundle: installing an extra-data app from a
  bundle always fails with "Extra data missing in detached metadata", because
  only a repository pull fetches extra-data.

### Camera testing

A person at the real desktop must approve the camera access dialog and
confirm a live preview from a real or portal-visible test camera. Deny raw
camera access and any direct PipeWire socket grant. For example, use
`--nodevice=all --device=dri` if the package grants all devices.

The tester can use this monitor to check for `AccessCamera` and
`OpenPipeWireRemote`:

```sh
dbus-monitor --session --profile "interface='org.freedesktop.portal.Camera'"
```

The test passes only when the tester sees a live preview. If nobody verified
it, say so in the PR and add `needs-testers` as described under **Can't test
it** in [The main feature](#the-main-feature).

### Applications with irreversible failure consequences

Test the failure paths that matter to the app, not just its normal operation.
This includes file sync and backup, credential and key management, wallets,
trading and digital signatures. Significant packaging changes include changes
to permissions, persistent data paths, wrappers, runtimes or dependencies that
could affect those functions. Use an isolated profile, disposable accounts
and test data only (a demo account or testnet for financial apps); never use
real funds, production credentials or files the tester cannot afford to lose.

- **File sync and backup:** with the package's actual permissions, sync or
  back up test files (including changes and deliberate deletions where
  supported), and verify their contents on both sides; test restore where
  applicable. Then make part of the tree and, separately, the whole
  sync folder inaccessible from the sandbox (e.g. revoke the relevant
  filesystem grant or make a mount unavailable). Verify that the files still
  exist on the host but are inaccessible to the app. Check that the app does
  not treat them as deletions or propagate unintended deletes or overwrites.
  Check the remote contents and any trash or pending deletion queue, not just
  the app's status. Restore access and check again after sync completes.
- **Interrupted operation and existing data:** where relevant, interrupt the
  operation (restart or lose the network) and check recovery. For a packaging
  change, check that an existing test profile, its data and sync state survive
  the upgrade. For credential or key management, verify that test credentials
  remain usable and test recovery or restore where supported.

Record the scenarios and results, including what could not be tested, in the
PR. If a necessary test needs an account or setup the packager lacks, use
`needs-testers` as above; wait for someone (including upstream) to confirm the
relevant tests on the packaged build before merging. A successful launch or
upstream approval alone is not that confirmation.

### What CI does and doesn't

`pr-checks` covers the mechanical part: it validates descriptors, audits
packaging declarations, checks links, builds the changed apps, and runs the
unpack check on changed pins. A check that inspects files or a build without
running the app can be added there.

Running the app is not CI's job. Launching, drawing, data across restarts, the
home-folder diff, bus names and the main feature are tested as above, by the
packager, and recorded in the PR.
