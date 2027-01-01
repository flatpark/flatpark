---
description: Open Suite was renamed OSERT Suite upstream and is now listed as io.github.osert_org.OSERTSuite; flatpak update moves installed copies over.
kind: rename
authors: [jing2uo]
apps: [io.github.osert_org.OSERTSuite]
pinUntil: 2027-01-14
---

# Open Suite is now OSERT Suite

Open Suite, the web security testing workspace, was renamed OSERT Suite by its
developers, and its project moved to
[osert-org/osert-suite](https://github.com/osert-org/osert-suite). FlatPark now
lists it as `io.github.osert_org.OSERTSuite`; the old id
`io.github.open_web_security.OpenSuite` is retired.

If you have Open Suite installed, run `flatpak update`. It offers to replace
Open Suite with OSERT Suite and moves your data with it. On first launch your
settings, certificate authority and projects list are carried over to OSERT
Suite's new folder and preferences, so nothing needs to be set up again.

To install it fresh:

```sh
flatpak install flatpark io.github.osert_org.OSERTSuite
```

The old id is recorded under [de-listed apps](../docs/reference/delisted.md#renamed).
