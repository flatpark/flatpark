---
description: 应用装不上、打不开或记不住设置时查什么，以及怎么报告问题。
order: 7
---

# 排查问题

- **找不到应用：**用 `flatpak remotes` 确认 remote 在，并确认 app id 和应用页面上的完全一致。按用户添加的 remote 和系统级安装互相看不见（反过来也一样），见[配置](setup.md)。
- **签名或 GPG 错误：**用[配置](setup.md)里的命令重新添加 remote，它带着签名密钥。
- **安装时报"Wrong size"或下载失败：**应用文件是安装时从开发者服务器下载的。如果开发者替换了文件，在我们更新校验和之前（通常一天内）会对不上。稍后再试，一直不行就报告。
- **应用打不开：**在终端里运行看原因：`flatpak run <app-id>`。
- **应用从目录里消失了或改了名：**下架的应用在你卸载之前都能继续用，但不会再更新。改名的应用是一个新 id：从它的页面用新 id 安装，再卸载旧的。设置不会自动迁过去。
- **没有托盘图标、媒体控制或记不住登录，`flatpak run` 输出 `Invalid message header read`：**发行版的 `xdg-dbus-proxy`（用 `xdg-dbus-proxy --version` 查看）低于 0.1.6，会断开按 libsystemd 方式连接 D-Bus 的应用。Ubuntu 24.04 及基于它的发行版带的是 0.1.5。升级这个包就好；在那之前可以用 `flatpak override --user --socket=session-bus <app-id>` 让应用绕过代理，代价是它能和会话总线上的所有服务通信（见 [flatpak override](override.md)）。
- **重启后设置没了：**先确认你没有关掉它的某个文件夹（见 [flatpak override](override.md#常见情况)）。如果没有，那是打包问题，请报告。

## 报告问题

点击应用页面上的「报告问题」，打开已填好应用 id 的 FlatPark **App problem** 表单。如果是安装或更新的通用问题，直接打开 [App problem 表单](https://github.com/flatpark/flatpark/issues/new?template=1-bug.yml)，在应用 id 一栏填 `none`。表单要两段输出：

- `rpak doctor <app-id>`：发行版、桌面、flatpak 配置、override 和应用的下载地址，一次收齐。它不改动任何东西，也不会带上 home 路径和用户名。没装 [rpak](rpak.md) 的话，下载下来直接运行一次就行，表单里有命令。
- 在终端运行 `flatpak run <app-id>` 并复现问题时的输出：崩溃信息只有这里有。

打包方式的问题由我们修；应用本身的问题我们会转给开发者。
