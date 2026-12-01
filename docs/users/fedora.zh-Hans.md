---
description: 将 Fedora Flatpaks 作为 Flathub 的补充软件源，通过 filter 保留 81 个应用及运行时。
order: 2
---

# 使用 Fedora Flatpaks

Fedora Flatpaks 是 Fedora 项目独立维护的 remote，与 FlatPark 没有隶属关系。其他 Linux 发行版也可以使用它，与 Flathub 和 FlatPark 并存，安装整理这份清单时 Flathub 尚未提供的应用。

## 配置 remote

你需要先安装 [Flatpak](https://flatpak.org/setup/) 和 `curl`。只给自己装（推荐，不需要管理员权限）：

```sh
curl -fsSL https://flatpark.org/fedora/setup-fedora.sh | sh -s -- --user
```

给整台电脑装（可能需要管理员密码）：

```sh
curl -fsSL https://flatpark.org/fedora/setup-fedora.sh | sh
```

脚本会添加 Fedora 官方的 `fedora` remote，并应用下文的 filter，不会自动安装任何应用。如果你已经在使用 Fedora Flatpaks，保留原有配置即可；脚本不会擅自替换已有的其他 filter 或未过滤的 Fedora remote。

查看应用列表，或者安装一个应用（系统级配置去掉 `--user`）：

```sh
flatpak --user remote-ls --app fedora
flatpak --user install fedora org.qutebrowser.qutebrowser
```

也可以在支持 Flatpak 的软件中心浏览这个 remote。应用仍通过 Flatpak 正常更新。

## Filter 的作用

我们的 [filter](https://flatpark.org/fedora/fedora.filter) 只放行下文列出的 81 个 App ID，以及所有运行时和扩展。其他 Fedora 应用会在本地被过滤，以减少与 Flathub 的重叠。Fedora 官方 remote 不受影响，应用、运行时和更新仍由 Fedora 直接提供。FlatPark 不构建、托管、镜像或维护这些软件包。

重新执行配置命令即可更新本地 filter，它不会自动同步。列入 filter 不代表 FlatPark 对应用进行了审核或背书。

## 反馈问题

用 `flatpak list --app --columns=application,origin` 确认应用来自哪个 remote。来自 `fedora` 的应用，如果遇到安装失败、崩溃或其他软件包及应用问题，请先反馈给 [Fedora Flatpaks](https://forge.fedoraproject.org/flatpak/tickets/issues)（[Fedora Flatpak SIG](https://fedoraproject.org/wiki/SIGs/Flatpak)），而不是 FlatPark 或应用本身的上游项目，由 Fedora 的维护者排查并按需转交。

如果是我们的 filter、配置脚本或网站有问题，请反馈给 [FlatPark](https://github.com/flatpark/flatpark/issues)。

## Filter 内的全部应用（81 个）

完整 allowlist，基于 2026 年 11 月 29 日的软件目录对比。实际可用应用可能随架构和时间变化。部分应用版本较旧或仍在开发中，Karp 和 Kolorfill 为开发快照。

### KDE Apps

| 应用 | App ID |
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

| 应用 | App ID |
| --- | --- |
| COSMIC Edit | `com.system76.CosmicEdit` |
| COSMIC Player | `com.system76.CosmicPlayer` |

### 其他精选

| 应用 | App ID |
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

### 办公与效率

| 应用 | App ID |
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

### 网络与通信

| 应用 | App ID |
| --- | --- |
| GNOME Feeds | `org.gabmus.gfeeds` |
| HexChat | `io.github.Hexchat` |
| Psi+ | `com.psi_plus.Psi_plus` |
| Ricochet | `im.ricochet.Ricochet` |
| Trojitá | `org.kde.trojita` |
| ZoiteChat | `net.zoite.Zoitechat` |

### 图形与多媒体

| 应用 | App ID |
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

### 科学与工程

| 应用 | App ID |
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

### 开发工具

| 应用 | App ID |
| --- | --- |
| D-Feet | `org.gnome.dfeet` |
| Fielding | `org.kde.fielding` |
| GNOME Devhelp | `org.gnome.Devhelp` |
| GNOME Glade | `org.gnome.Glade` |

### 系统与实用工具

| 应用 | App ID |
| --- | --- |
| Firewall Applet | `org.fedoraproject.FirewallApplet` |
| Gucharmap | `org.gnome.Charmap` |
| Quearcode | `org.esrum.Quearcode` |
| USBView | `com.kroah.usbview` |

### 安全

| 应用 | App ID |
| --- | --- |
| Hash-o-Matic | `org.kde.hashomatic` |

### 游戏

| 应用 | App ID |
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
