---
description: Open Suite 在上游更名为 OSERT Suite，FlatPark 现以 io.github.osert_org.OSERTSuite 上架；flatpak update 会把已安装的副本迁过去。
---

# Open Suite 已更名为 OSERT Suite

网页安全测试工作台 Open Suite 已被开发者更名为 OSERT Suite，项目也迁到了 [osert-org/osert-suite](https://github.com/osert-org/osert-suite)。FlatPark 现在以 `io.github.osert_org.OSERTSuite` 上架它，旧 id `io.github.open_web_security.OpenSuite` 停用。

已经装了 Open Suite 的话，运行 `flatpak update`。它会提示用 OSERT Suite 替换 Open Suite，并把数据一起迁过去。首次启动时，你的设置、证书颁发机构和项目列表会转到 OSERT Suite 的新目录和新的偏好设置里，不需要重新配置。

全新安装：

```sh
flatpak install flatpark io.github.osert_org.OSERTSuite
```

旧 id 记录在[已下架应用](../docs/reference/delisted.md#renamed)里。
