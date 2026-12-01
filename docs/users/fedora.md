---
description: Add Fedora Flatpaks as a complement to Flathub, with a filter for 81 apps and their runtimes.
order: 2
---

# Using Fedora Flatpaks

Fedora Flatpaks is a separate remote maintained by the Fedora Project. FlatPark
is not affiliated with it. You can use it on other Linux distributions, alongside
Flathub and FlatPark, for apps not found on Flathub when this list was compiled.

## Set up the remote

You need [Flatpak](https://flatpak.org/setup/) and `curl`. For yourself
(recommended, no admin rights):

```sh
curl -fsSL https://flatpark.org/fedora/setup-fedora.sh | sh -s -- --user
```

For everyone on the computer (may ask for an admin password):

```sh
curl -fsSL https://flatpark.org/fedora/setup-fedora.sh | sh
```

The script adds the official `fedora` remote with the filter below. It installs
no apps. If you already use Fedora Flatpaks, keep your existing setup; the script
will not silently replace a different or unfiltered Fedora remote.

To list apps and install one (drop `--user` for a system-wide setup):

```sh
flatpak --user remote-ls --app fedora
flatpak --user install fedora org.qutebrowser.qutebrowser
```

You can also browse the remote in a Flatpak-enabled software centre. Apps update
through Flatpak as usual.

## What the filter does

Our [filter](https://flatpark.org/fedora/fedora.filter) allows the 81 app IDs
listed below and all runtimes and extensions. It hides other Fedora apps locally
to reduce overlap with Flathub. Fedora's remote is unchanged: apps, runtimes and
updates come directly from Fedora. FlatPark does not build, host, mirror or
maintain these packages.

Run the setup command again to refresh the local filter; it does not update
itself. The filter is not a review or endorsement of the apps.

## Reporting a problem

Check the app's origin with `flatpak list --app --columns=application,origin`.
For apps from `fedora`, report installation failures, crashes and other package
or app problems to [Fedora Flatpaks](https://forge.fedoraproject.org/flatpak/tickets/issues)
([Fedora Flatpak SIG](https://fedoraproject.org/wiki/SIGs/Flatpak)), not FlatPark
or the app's upstream project. Fedora's maintainers can triage and forward bugs
as needed.

Report problems with our filter, setup script or website to
[FlatPark](https://github.com/flatpark/flatpark/issues).

## Apps in the filter (81)

The full allowlist, based on the 29 November 2026 catalog comparison. Availability
may vary by architecture and over time. Some apps are older or development builds.
Karp and Kolorfill are development snapshots.

### KDE Apps

| App | App ID |
| --- | --- |
| Calligra Plan | `org.kde.calligraplan` |
| Arca | `org.kde.arca` |
| KMix | `org.kde.kmix` |
| Sweeper | `org.kde.sweeper` |
| Step | `org.kde.step` |
| KAppTemplate | `org.kde.kapptemplate` |
| Kirigami Gallery | `org.kde.kirigami2.gallery` |
| KMouth | `org.kde.kmouth` |
| Kajongg | `org.kde.kajongg` |
| Skladnik | `org.kde.skladnik` |
| KSpaceDuel | `org.kde.kspaceduel` |
| Karp | `org.kde.karp` |
| Kolorfill | `org.kde.kolorfill` |

### COSMIC Apps

| App | App ID |
| --- | --- |
| COSMIC Edit | `com.system76.CosmicEdit` |
| COSMIC Player | `com.system76.CosmicPlayer` |

### Other highlights

| App | App ID |
| --- | --- |
| qutebrowser | `org.qutebrowser.qutebrowser` |
| Fritzing | `org.fritzing.Fritzing` |
| Dia | `org.gnome.dia` |
| KeePass | `info.keepass.keepass` |
| aMule | `org.amule.aMule` |
| GNOME Cheese | `org.gnome.Cheese` |
| XSane | `org.sane_project.xsane` |
| Sonic Visualiser | `org.sonicvisualiser.SonicVisualiser` |
| QjackCtl | `org.rncbc.qjackctl` |
| PyChess | `io.github.pychess.pychess` |
| FeatherPad | `com.github.FeatherPad` |
| GNU IceCat | `org.gnu.icecat` |
| Firewall Config | `org.fedoraproject.FirewallConfig` |

### Office and productivity

| App | App ID |
| --- | --- |
| AnyMeal | `de.wedesoft.anymeal` |
| Cool Reader | `org.coolreader.cr3` |
| Elokab Books | `org.elokab.books` |
| Galculator | `org.mnim.galculator` |
| GNOME Dictionary | `org.gnome.Dictionary` |
| J-Pilot | `org.jpilot.JPilot` |
| KEXI | `org.kde.kexi` |
| qpdfview | `net.launchpad.qpdfview` |
| xCHM | `com.github.xchm` |

### Internet and communication

| App | App ID |
| --- | --- |
| GNOME Feeds | `org.gabmus.gfeeds` |
| HexChat | `io.github.Hexchat` |
| Psi+ | `com.psi_plus.Psi_plus` |
| Ricochet | `im.ricochet.Ricochet` |
| Trojitá | `org.kde.trojita` |
| ZoiteChat | `net.zoite.Zoitechat` |

### Graphics and multimedia

| App | App ID |
| --- | --- |
| Aqualung | `net.jeremyevans.aqualung` |
| Fotocx | `net.kornelix.fotocx` |
| Gnofract 4D | `io.github.fract4d` |
| GNOME Screenshot | `org.gnome.Screenshot` |
| guvcview | `net.sourceforge.guvcview` |
| qimgv | `com.github.easymodo.qimgv` |
| SoundKonverter | `org.kde.soundkonverter` |
| Subtitle Editor | `org.kitone.subtitleeditor` |
| xine | `net.sourceforge.xine` |

### Science and engineering

| App | App ID |
| --- | --- |
| Atomes | `fr.ipcms.atomes` |
| Free42 | `com.thomasokken.free42` |
| FreeRouting | `org.freerouting.freerouting` |
| GChem3D | `org.gnome.gchemutils._3d` |
| GChemCalc | `org.gnome.gchemutils.calc` |
| GChemPaint | `org.gnome.gchemutils.paint` |
| GChemTable | `org.gnome.gchemutils.table` |
| GCrystal | `org.gnome.gchemutils.crystal` |
| GSpectrum | `org.gnome.gchemutils.spectra` |
| XEphem | `io.github.xephem` |
| XMaxima | `net.sourceforge.maxima.xmaxima` |

### Development

| App | App ID |
| --- | --- |
| D-Feet | `org.gnome.dfeet` |
| Fielding | `org.kde.fielding` |
| GNOME Devhelp | `org.gnome.Devhelp` |
| GNOME Glade | `org.gnome.Glade` |

### System and utilities

| App | App ID |
| --- | --- |
| Firewall Applet | `org.fedoraproject.FirewallApplet` |
| Gucharmap | `org.gnome.Charmap` |
| Quearcode | `org.esrum.Quearcode` |
| USBView | `com.kroah.usbview` |

### Security

| App | App ID |
| --- | --- |
| Hash-o-Matic | `org.kde.hashomatic` |

### Games

| App | App ID |
| --- | --- |
| Berusky | `org.anakreon.Berusky` |
| Colossus | `net.sourceforge.colossus` |
| DreamChess | `org.dreamchess.dreamchess` |
| FooBillard | `dk.sunsite.foobillard` |
| gbrainy | `org.gnome.gbrainy` |
| Gravity Beams and Evaporating Stars (LD30) | `com.github.dextero.LD30` |
| Gweled | `org.gweled.gweled` |
| LBreakout2 | `net.sourceforge.lgames.LBrickBuster2` |
| Pingus | `org.seul.pingus` |
