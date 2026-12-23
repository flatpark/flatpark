---
description: 介绍 FlatPark 是什么、相信什么，以及它与 Flatpak 和 Flathub 的关系。
order: 1
---

# 关于 FlatPark

FlatPark 是一个社区 Flatpak remote，收录提供官方 Linux 下载的应用：在稳定、公开的发布 URL 上提供安装程序、`.deb`、tarball 或 AppImage。FlatPark 用校验和与文件大小固定这份下载，把它包装成 Flatpak（[extra-data](trust.md)）并签名。你安装应用时，Flatpak 直接从开发者的服务器下载文件。FlatPark 不从源码构建应用，也不托管应用文件。

有些应用由开发者自己发布。更多的应用是社区因为用户需要而打包的：厂商只在自己官网放一个安装包，从没考虑过 Flatpak。无论哪种，文件都是厂商自己发布的那一份，上游发版后通常几分钟内就能更新。

## 宗旨

**在 Linux 上装应用，本该很简单。**

- 让每个开发者都能把应用直接交到 Linux 用户手里。
- 让每个用户想用的应用都能在 FlatPark 找到。

## 我们相信什么

1. **软件丰富是好事。** AI 让写软件变得前所未有地容易，Linux 桌面第一次迎来了应用的繁荣。其中难免有随手写、没人维护的作品，但整体利远大于弊。生态缺的从来不是软件太多。
2. **发布是开发者的权利。** 在网上发一个网页不需要谁许可，发布一个应用也一样。规模大不代表有资格替所有人决定什么软件配存在。
3. **用户需要的应用，就该装得上。** 很多应用只通过厂商自己的渠道分发，厂商不会为 Linux 商店操心，但用户确实需要它们。这时由社区替用户打包，用的仍是厂商的官方发布。
4. **选择是用户的权利。** 用户能自己判断装什么。商店的责任是把事实摆清楚，而不是替用户做决定。
5. **商店的权力用来服务，不是用来把关。** 商店天然掌握推荐和引流，这份权力应该在保障开发者和用户权利的前提下，用来带来便利、让好应用被看见，绝不能变成打压别人的工具。

FlatPark 的每条规则都由这几条出发，经过[原则](principles.md)推导而来。

## 与 Flatpak 和 Flathub 的关系

**Flatpak。** FlatPark 就是一个普通的 [Flatpak](https://flatpak.org/) remote：应用的安装、更新和沙盒运行，用原版 `flatpak` 以及基于它的各种工具都可以。[rpak](../users/rpak.zh-Hans.md) 是 `flatpak` 的包装器，接受所有 flatpak 命令，补上了原版 Flatpak 没有的能力：并行下载安装包、释放 Flatpak 留下的安装包副本、让其他 remote 的应用跑在更新的 runtime 上。

**Flathub。** FlatPark 和 [Flathub](https://flathub.org/) 一样是一个 remote，**但与 Flathub 没有关联**。FlatPark 的应用使用 Flathub 上的 freedesktop、GNOME 和 KDE runtime，所以需要同时添加 Flathub。应用以 extra-data 的方式发布，Flathub 上也有很多应用是这样发布的：包里固定官方下载，安装时由 Flatpak 从厂商那里下载。FlatPark 的不同之处在于每个应用都保持在最新的 runtime 上：新的 runtime 出来后，用它的应用会一起升级并测试。

开发者自己在 Flathub 上发布的应用（在 Flathub 上有认证），FlatPark 不会重复打包，除非开发者要求。Flathub 上的包由别人维护、并且缺少功能、更新滞后或已经不能用时，FlatPark 可以提供这个应用，并在应用描述里写明两者的区别。

## 在 FlatPark 上还能安装哪些软件？

Flathub 有自己的[提交要求](https://docs.flathub.org/docs/for-app-authors/requirements)。FlatPark 对它的补充，是让更多类型的软件也能享受统一的安装和更新体验。以下都是 FlatPark 目录中的实际应用，并不表示它们逐个被 Flathub 拒绝过。

- **IDE、AI 编程 agent、终端和文件管理器。** Flathub 通常要求通用开发工具、终端和文件管理器由上游提交或明确承诺支持 Flatpak。FlatPark 可以由社区直接打包官方发布产物，不要求开发者自己维护 Flatpak，例如 [Cursor](/apps/co.anysphere.cursor/)、[Claude Desktop](/apps/com.anthropic.ClaudeDesktop/)、[Google Antigravity](/apps/com.google.Antigravity/)、[Tabby](/apps/org.tabby.Tabby/)、[Sigma File Manager](/apps/com.sigmafilemanager.app/) 和 [Ghostty](/apps/com.mitchellh.ghostty/) 
- **命令行工具和本地 Web 应用。** Flathub 通常不收录纯命令行软件。FlatPark 也提供 [FFmpeg](/apps/org.ffmpeg.FFmpeg/)、[7-Zip](/apps/io.github.ip7z.SevenZip/)、[yt-dlp](/apps/io.github.yt_dlp.yt_dlp/) 和 [Ollama](/apps/com.ollama.Ollama/) 等 CLI 工具；同时也提供 [llama.cpp](/apps/io.github.ggml_org.LlamaCpp.CPU/) 等本地 Web 应用，可以通过浏览器界面与模型对话。
- **从源码构建比较麻烦的应用。** Flathub 通常要求源码可获取的软件从源码离线构建。复现复杂的上游构建流程，例如整理 Electron 应用的 npm 依赖、编译多媒体和 GPU 相关库，可能带来很大的维护成本。FlatPark 直接使用官方预构建发布产物，例如基于 Electron 的 [AnythingLLM](/apps/com.useanything.AnythingLLMDesktop/)、结合 Tauri 前端与 Java 后端的 [Stirling PDF](/apps/com.stirlingpdf.StirlingPDF/)，以及自带 Python 和 Qt 技术栈的 [calibre](/apps/com.calibre_ebook.calibre/)。这样更容易保留上游功能，并及时跟进新版本。
- **Windows 软件。** Flathub 对使用兼容层运行的应用要求由上游官方提交并维护。FlatPark 可以直接用厂商发布的 Windows 安装程序打包 [LTspice](/apps/com.analog.LTspice/) 和 [foobar2000](/apps/com.foobar2000.Foobar2000/) 等应用，让它们在 Wine 下运行。更多软件见 [Wine 应用合集](/collections/wine-apps/)。
- **系统工具和确实需要高权限的应用。** Flathub 对宿主机依赖、特定环境的应用和系统工具有收录限制。FlatPark 根据实际功能判断权限是否有必要。例如 [Dangerzone](/apps/press.freedom.dangerzone/) 需要在宿主机执行命令，才能通过 rootless Podman 启动文档转换器；[bottom](/apps/io.github.ClementTsang.bottom/) 需要在宿主机运行才能监视和管理真实的系统进程；[Visual Studio Code](/apps/com.visualstudio.code/) 可以在宿主机运行集成终端和系统工具链。高权限本身不是拒绝应用的理由：主要功能确实需要的权限可以经过审核后默认授予，并在应用页面明确说明风险；可选权限仍由用户决定。执行宿主机命令可以绕过沙箱隔离，而且 Flatpak 本身无法提供所有能力。
- **开发历史较短的新应用。** Flathub 通常要求项目有一定的开发历史。FlatPark 不设置最低项目年龄或 Star 数量。
- **AI 辅助开发的应用。** FlatPark 不会因为使用 AI 辅助开发而拒绝应用，也允许借助 AI 打包和审核，所有提交适用同一套质量要求。

所有软件包仍须遵守[收录政策](policies.md)并接受审核：发布来源必须可验证，主要功能必须可以使用，权限及打包改动必须如实说明。FlatPark 尊重开发者的决定，并遵循[已在 Flathub 上架的应用的收录规则](../packagers/can-it-be-packaged.md)。

## 谁在运营 FlatPark

FlatPark 是一个独立、由社区运营的项目。FlatPark 自身的代码采用 MIT 许可证；所打包应用的所有权仍归各自厂商所有，并在安装时从官方来源下载。
