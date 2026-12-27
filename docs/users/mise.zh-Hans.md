---
description: 用 mise 在 IDE 和编程 agent 里安装 node、python、go、uv 等开发工具：按应用、按项目，怎么关掉，以及它做不到什么。
order: 4.5
---

# 用 mise 在应用里装工具

IDE 和编程 agent 要运行你用到的一切：node、python、go、uv、gh、语言服务器，而且每个项目要的版本不一样。在沙箱里，它们看不到你系统上装的工具。FlatPark 给这些应用提供了 [mise](https://mise.jdx.dev/)，你可以自己在应用里装需要的工具，用法和系统上的 mise 一样。带 mise 的应用会在页面上注明。

- **每个应用各有一套。**你在一个应用里装的东西保存在它自己的文件夹 `~/.var/app/<app-id>/` 里，别的应用看不到；用 `--delete-data` 卸载应用时会一起删掉。
- **随应用安装。**第一个用到 mise 的应用会让 Flatpak 顺带装上它（`org.flatpark.Mise`，约 36 MB），其他应用共用这一份。
- **不需要额外权限。**工具通过应用自己的网络权限下载，以应用的权限运行。

## 使用

在应用的终端里，mise 的用法和它的[文档](https://mise.jdx.dev/getting-started.html)一致：

```sh
mise use -g node@24          # 给这个应用装 node 24
mise use python@3.13         # 在项目里：写进项目的 mise.toml
mise ls                      # 装了什么、给谁用
mise install                 # 安装配置里要求的工具
mise unuse -g node           # 再删掉
```

在系统上，用 `flatpak run --command=mise <app-id>` 在应用里执行同样的命令，例如 `flatpak run --command=mise ai.l0ng.openidea ls`。没有自带终端的应用也用这个办法。

编程 agent 自己会执行命令，所以缺工具时它可以用 mise 自己装。在给它的指令里告诉它（项目里的 `AGENTS.md`，或应用自带的自定义指令设置），例如："缺少命令行工具时，用 `mise use -g <tool>` 安装。"

有的应用会推荐它要用的工具，比如 OpenIDEA 的 uv。mise 第一次在应用里运行时，推荐的工具会加进它的 mise 配置；`mise install` 就会装上，之后它们和你自己装的工具一样，可以随意修改或删除。

## 项目

项目里的 `mise.toml`（或 `.tool-versions`）在应用里和在系统上一样生效，只是沙箱带来三点不同：

- **应用要能看到这个文件夹。**大多数 IDE 能看到你的文档文件夹，编程 agent 默认能访问你的主目录。如果项目不在应用已有权限的目录里，用 `flatpak override --user --filesystem=/path/to/projects <app-id>` 授予访问权限（见 [flatpak override](override.md)）。
- **在应用里重新信任一次。**mise 使用项目配置前会先确认信任，并且按应用分别记住：你在系统上信任过的项目，对应用来说是新的。在项目里运行 `mise trust`。
- **在应用里装项目的工具。**系统上装的工具在沙箱里看不到。在项目里运行一次 `mise install`；在那之前，应用从没装过的工具会提示 "command not found"。

## 关掉

想让应用像没有 mise 一样运行，就关掉它并重启应用；已经装的工具会保留：

```sh
flatpak override --user --env=FLATPARK_MISE=off <app-id>
flatpak override --user --env=FLATPARK_MISE=on <app-id>    # 重新打开
flatpak run --env=FLATPARK_MISE=off <app-id>               # 只这一次关掉
```

关掉后，调用一个工具时如果应用或 runtime 自己带有同名程序，就用那个，否则提示找不到。应用里依赖 mise 工具的功能会停止，直到重新打开（OpenIDEA 安装 Python 语言服务器需要 uv）。

要删除 mise 在一个应用里装的全部东西，先关掉 mise 或退出应用，然后删除 `~/.var/app/<app-id>/data/mise` 和 `~/.var/app/<app-id>/config/mise`。

## mise 做不到的

mise 装的是工具：编译器、运行环境、命令行程序。它不装编译某些代码所需的系统库和头文件，也就是发行版里的 `-dev` 包：Rust crate 要的 `openssl`、Python 数据库驱动要的 `libpq`、GUI 项目要的 `gtk4`。这些可以这样解决：

- **应用自带的 SDK。**FlatPark 上大多数 IDE 和 agent 运行在 Flatpak SDK（freedesktop、GNOME 或 KDE）上，自带 C 编译器、`make`、`pkg-config` 和许多常用库的头文件，很多需要编译的东西因此能直接成功。
- **Flatpak SDK 扩展。**有些工具链是这个 SDK 的扩展（Flathub 上的 `org.freedesktop.Sdk.Extension.*`：llvm、openjdk、rust 等）。页面上提到 `FLATPAK_ENABLE_SDK_EXT` 的应用可以加载它们。请在与应用相同的 Flatpak 安装中安装匹配 SDK 分支的扩展。用 `flatpak run --env=FLATPAK_ENABLE_SDK_EXT=vala <app-id>` 在本次启动启用已安装的 Vala 扩展，或用 `flatpak override --user --env=FLATPAK_ENABLE_SDK_EXT=vala <app-id>` 为以后启动启用。多个扩展用逗号分隔，`*` 表示全部；用 `flatpak override --user --unset-env=FLATPAK_ENABLE_SDK_EXT <app-id>` 撤销。启动脚本不会安装扩展。

## 给 agent

打包这一侧见[用 mise 提供工具链](../packagers/toolchains.md)：软件包怎么声明这个扩展、设置的 `PATH`、推荐工具，以及每次 mise 和工具调用都会经过的包装脚本。它的数据在沙箱里的 `/var/data/mise`（即 `~/.var/app/<app-id>/data/mise`），配置在 `~/.var/app/<app-id>/config/mise/`，软件包的推荐在其中的 `conf.d/flatpark.toml`，已复制过的标记是 `data/mise/.flatpark-seeded`。
