---
description: 添加一次 FlatPark remote，就能安装任意应用，可以只给自己装，也可以给整台电脑装。
order: 1
---

# 配置 FlatPark

FlatPark 是一个已签名的 Flatpak remote。添加一次，再添加提供运行时的 Flathub，目录里的每个应用都能用一条命令安装，或者在应用页面点"安装"按钮。

你需要先有 Flatpak 本身；大多数发行版自带，或者装一个包就有（[flatpak.org/setup](https://flatpak.org/setup/)）。

## 只给自己装（推荐）

装在你的主目录里，不需要管理员权限。

```sh
flatpak --user remote-add --if-not-exists flatpark https://dl.flatpark.org/flatpark.flatpakrepo
flatpak --user remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak --user install flatpark <app-id>
```

## 给整台电脑装

同样的命令去掉 `--user`，Flatpak 会要求输入管理员密码。

```sh
flatpak remote-add --if-not-exists flatpark https://dl.flatpark.org/flatpark.flatpakrepo
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install flatpark <app-id>
```

两种方式选一种用到底：系统级安装的应用，remote 也要按系统级添加。如果已经配过 Flathub，第二条命令什么也不会做。

## 从应用页面安装

应用页面会显示应用 id。点击「安装」会复制命令并打开对话框。如果你用 `--user` 添加了软件源，请选择「仅当前用户」。切换时，对话框会重新复制命令，并记住你的选择。如果还没添加软件源，展开「第一次使用？」并先运行配置命令。把安装命令粘贴到终端并运行。

「安装」菜单里也可以下载 `.flatpakref` 文件，用软件中心（GNOME Software、KDE Discover）打开。如果应用页面列出了「必要的宿主机设置」，请一并完成。

整个 remote 用同一把密钥签名，客户端会用它校验每一次下载。[信任与安全](../project/trust.md)说明了这能保证什么。
