# 可可五笔（macOS 版）

基于 [鼠须管 Squirrel](https://github.com/rime/squirrel) 1.1.2 的 macOS 定制发行版：内置可可五笔方案，装完即用，不用再往用户文件夹里拷配置。

- **前端**：鼠须管 1.1.2（GPLv3）。只改了产品名、包标识、图标，并摘掉 Sparkle 更新通道——本版**不会**去下载上游鼠须管。
- **方案**：可可五笔 86 / 98 / 新世纪，外加 z 引导临时拼音。配置取自 [KeKeWubi/Rime-KeKeWuBi](https://github.com/KeKeWubi/Rime-KeKeWuBi)，锁定在 `data/keke/SOURCE` 里记的 commit。
- **样式**：内置「可可五笔默认」配色，来自配置仓库的 `squirrel.custom.yaml`。

## 安装

1. 下载 `KeKeWuBi-<版本>.pkg`（在 Releases 页）。
2. 双击安装。**本包未签名、未公证**，macOS 会先拦一下：
   - 打开「系统设置 → 隐私与安全性」，在最下面点「仍要打开」；
   - 或者右键点 pkg 选「打开」；
   - 或者命令行：`sudo installer -pkg KeKeWuBi-<版本>.pkg -target /`。
3. 安装器会提示**注销**，注销后重新登录（输入法要重新登录才会出现在列表里）。
4. 「系统设置 → 键盘 → 输入法」里添加「可可五笔」。

装的过程中安装器会预编译三套方案，会多转约一分钟，属正常现象。

## 使用

- `F4`、``Ctrl+` ``、`Ctrl+0` 打开设置菜单：切三套方案、中英标点、全角半角、生僻字。
- 默认方案已经是可可五笔，不需要手动选。
- 用户目录沿用 `~/Library/Rime`，和小狼毫版、同文等其他 Rime 前端是同一个「用户文件夹」，改配置的方式和配置仓库 README 里写的一样。

## 卸载

```sh
# 1. 先在「系统设置 → 键盘 → 输入法」里删掉「可可五笔」
sudo rm -rf "/Library/Input Methods/可可五笔.app"
# 2. 可选：清掉用户配置（注意：这会删掉所有 Rime 前端的用户配置）
rm -rf ~/Library/Rime
```

卸载后同样注销一次。

## 和官方鼠须管不要并存

包标识是 `kim.keke.InputMethod.KeKeWuBi`，跟官方的 `im.rime.inputmethod.Squirrel` 不同；两个都装会在输入法列表里出现两个源，还共用同一个 `~/Library/Rime`。建议先卸载官方鼠须管再装本版。

## 已知限制

- **未签名、未公证**：首次安装必须手动放行（见上）。要彻底去掉这一步只能买 Apple Developer ID（$99/年）做公证。
- **需要 macOS 13 或以上**：这是鼠须管 1.1.2 的底线，10.13 的老机器装不了。
- 输入源菜单里那个小图标仍是上游的 `rime.pdf`（应用图标已经是可可的了）。
- 不做自动更新；设置里的「下载新版本...」只打开本仓库的 Releases 页。

## 仓库结构

```tree
├─ sources/                 鼠须管前端源码（Swift）
├─ resources/               Info.plist、本地化、icns 兜底
├─ Rime.icon/               macOS 26 图标（logo.svg + icon.json）
├─ data/
│  ├─ squirrel.yaml         鼠须管自己的样式基座
│  └─ keke/                 可可五笔配置快照（schema/dict/lua/词典子目录/图标）
├─ plum/                    随仓库提供的 rime-install（见下）
├─ keke-bundle.sh           把 data/keke 合进 .app 的 SharedSupport
├─ scripts/postinstall      安装后：注册输入源 + 预编译 + 启用并选中
├─ package/                 pkgbuild 打包脚本
└─ tools/gen_icon.py        从 WeaselSetup.ico 重绘图标
```

**仓库是 SHA-256 对象格式**：GitHub 上这个仓库用的是 SHA-256，所以 CI 里不能用 `actions/checkout`（它会 `git init` 出 SHA-1 仓库，fetch 时直接报 `mismatched algorithms`），改成手动 `git clone`。克隆这个仓库需要 git ≥ 2.29。

**为什么不是 fork**：本仓库在鼠须管 1.1.2（`876adeb`）的历史之上直接提交，保留完整渊源，但不是 GitHub 的 fork——这样 Issues 默认可用，也不受 fork 网络的限制。要跟上游同步，加个 remote 就行：

```sh
git remote add upstream https://github.com/rime/squirrel.git
git fetch upstream && git merge upstream/master
```

**为什么把 plum 收进仓库**：上游把 plum 做成 git 子模块，只在 `rime-install` 时用；随仓库提供后，clone 下来不用 `--recurse-submodules` 也能构建。

**librime 的头文件怎么来**：Swift 桥接头要 `rime_api_stdbool.h`、`rime/key_table.h`，`MacOSKeyCodes.swift` 要 `X11/keysym.h`，这些都在 librime 源码树里，预编译包的 `dist/include` 只有 4 个 API 头。上游靠 `librime` git 子模块提供；但本仓库是 SHA-256 对象格式，索引里存不了 40 位的子模块 gitlink（`git update-index --cacheinfo 160000,...` 直接报错），所以 `action-install.sh` 就地下载同一 commit（`a251145`）的源码快照，只铺 `include/` 和 `src/` 两棵头文件树，不参与编译。

**为什么配置是快照、不在构建时拉取**：同一个 commit 出的包内容必须一致。要更新配置就跑 `tools/keke-sync.sh`（按 `data/keke/SOURCE` 锁定的 commit 同步），然后提交。

## 构建与发版

需要 macOS + Xcode 26（`Rime.icon` 是 Icon Composer 资源，Xcode 26 才认）。

```sh
./action-build.sh archive       # 下载 librime 预编译包 → 编译 → 合配置 → 打 pkg
```

CI 见 `.github/workflows/build.yml`（`macos-26`，用 runner 自带的 Xcode 26）。跑完做两段自检：

1. **包内容**：可执行文件、`Assets.car`、`RimeIcon.icns` 在；包标识 / `TISInputSourceID` / 连接名 / `CFBundleName` 是可可的；没有 `SUFeedURL`；SharedSupport 里的方案只剩 `keke_wubi_*`，且 lua、词典子目录、`default.custom.yaml`、`squirrel.custom.yaml` 齐全。
2. **真部署**：清空 `~/Library/Rime` 后跑 `可可五笔 --build`，要求编出 `keke_wubi_86.table.bin`，失败会打印 `build.log`。

**发版走 nightly，不打一堆 tag**：master 每次更新，CI 把产物覆盖到唯一的滚动预发行 `nightly`（`KeKeWuBi-nightly.pkg` + `.sha256`），下载地址固定：

```
https://github.com/KeKeWubi/MacInOne-KeKeWubi/releases/download/nightly/KeKeWuBi-nightly.pkg
```

真要出正式版本时，把版本号改 `Squirrel.xcodeproj` 里的 `CURRENT_PROJECT_VERSION`，手工发一个带 tag 的 Release 即可（workflow 目前不含这段，保持简单）。

## 许可

- 前端代码：GPLv3，见 [LICENSE.txt](LICENSE.txt)。本仓库是鼠须管 1.1.2 的衍生作品，对应源码即本仓库。
- 可可五笔配置与词库：MIT，见 [data/keke/LICENSE](data/keke/LICENSE)，作者苏轲（[keke.kim](https://keke.kim/)）。
