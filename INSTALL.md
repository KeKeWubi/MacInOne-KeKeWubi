# 构建说明（可可五笔 macOS 版）

面向开发者的最短路径。发行版的使用/安装说明见 [README.md](README.md)，
上游鼠须管原始构建文档见 [INSTALL-squirrel.md](INSTALL-squirrel.md)。

## 要求

- macOS 13 以上的构建机（CI 用 `macos-26`）
- **Xcode 26**：`Rime.icon` 是 Icon Composer 资源包，Xcode 26 之前不认
- 命令行工具：`xcodebuild`、`pkgbuild`、`curl`、`git`

## 一条命令

```sh
./action-build.sh archive
```

它依次做：

1. `action-install.sh`：下载 librime 1.16 与 Sparkle 2.6.2 的**预编译通用二进制**，铺到 `librime/`、`Frameworks/`；再跑 `plum/rime-install` 拿 prelude 数据（`default.yaml`、`symbols.yaml`、`essay.txt` 等）。
2. `make release`：`package/add_data_files` 把 `data/plum` 里的文件补进 Xcode 工程的 Copy Shared Support 阶段 → `xcodebuild` 出 `可可五笔.app` → `keke-bundle.sh` 合进可可配置（白名单清理 + 铺 `data/keke` + 兜底改 `schema_list` + 塞 icns 兜底 + 自检）。
3. `make package`：`pkgbuild` 出 `package/KeKeWuBi.pkg`，装到 `/Library/Input Methods`，`PackageInfo` 里声明装完要注销。
4. `make_archive`：复制成 `package/KeKeWuBi-<版本>.pkg` 并给 sha256。

版本号来自 Xcode 工程的 `CURRENT_PROJECT_VERSION`（`xcrun agvtool`）。改版本只改这一处。

## 本地装一次（调试用）

```sh
sudo make install-release
```

会覆盖 `/Library/Input Methods/可可五笔.app`，然后跑 `scripts/postinstall`（注册输入源 + 预编译 + 启用）。

## 改配置

配置不在手改的 yaml 里，而是 `data/keke` 这份快照：

```sh
tools/keke-sync.sh          # 按 data/keke/SOURCE 锁定的 commit 从上游同步
tools/keke-sync.sh <sha>    # 临时试另一个 ref（会把这个 sha 写回 SOURCE）
```

改完提交，CI 出的包就带上新配置。

## 改图标

```sh
python3 tools/gen_icon.py                # 用 tools/WeaselSetup.ico 生成 logo.svg + RimeIcon.icns
python3 tools/gen_icon.py 别的图标.ico     # 换源
```

脚本会重绘 `Rime.icon/Assets/logo.svg`（铺满画布的黄色底 + 黑色 k）和
`resources/RimeIcon.icns`（旧系统兜底），并输出 `tools/icon-preview.png` 供肉眼核对。
`Rime.icon/icon.json` 是手写的图层描述（单图层、无 glass、无系统色填充），
换颜色/圆角效果改它，别让脚本覆盖。

## 不签名的情况

不传 `DEV_ID` 就是未签名包：能装、能跑，但下载后要先在「隐私与安全性」里放行。
要签名/公证：

```sh
make package DEV_ID="你的 Developer ID 名称"
```

需要钥匙串里已有 Developer ID Application / Installer 证书，且
`xcrun notarytool` 存好了 app-specific password。
