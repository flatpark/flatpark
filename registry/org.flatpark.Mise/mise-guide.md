# Development tools in this app: mise

This app runs in a Flatpak sandbox, so it doesn't see the tools installed on
your system. It comes with [mise](https://mise.jdx.dev/) instead: install the
tools and versions you need inside the app, the same way as with mise on your
system. What you install stays in this app (`~/.var/app/<app-id>/`).

This page opens once, on the first start. Full guide:
https://flatpark.org/docs/users/mise/

## In the app's terminal

```sh
mise use -g node@24          # install node 24 for this app
mise use python@3.13         # in a project: pinned in its mise.toml
mise install                 # install what the configs ask for
mise ls                      # what is installed
mise unuse -g node           # remove it
```

If the app suggests tools it uses, `mise install` installs them; after that
they are yours to change or remove.

From your system: `flatpak run --command=mise <app-id> <command>`.

## Projects

A project's `mise.toml` or `.tool-versions` works here too:

- The app has to see the folder; give it others with
  `flatpak override --user --filesystem=/path/to/projects <app-id>`.
- Run `mise trust` in the project: trust is remembered per app.
- Run `mise install` in the project: tools on your system aren't visible here.

## Switching it off

```sh
flatpak override --user --env=FLATPARK_MISE=off <app-id>    # then restart the app
flatpak override --user --env=FLATPARK_MISE=on <app-id>
```

## What mise doesn't do

mise installs tools, not the system libraries and headers some builds need
(a distribution's `-dev` packages). The app's Flatpak SDK has a compiler,
`pkg-config` and many common headers; more toolchains come as Flatpak SDK
extensions (`org.freedesktop.Sdk.Extension.*` on Flathub).
