#!/usr/bin/env bash

set -e

rime_version=1.16.0
rime_git_hash="a251145"

rime_archive="rime-${rime_git_hash}-macOS-universal.tar.bz2"
rime_download_url="https://github.com/rime/librime/releases/download/${rime_version}/${rime_archive}"

rime_deps_archive="rime-deps-${rime_git_hash}-macOS-universal.tar.bz2"
rime_deps_download_url="https://github.com/rime/librime/releases/download/${rime_version}/${rime_deps_archive}"

mkdir -p download && (
    cd download
    [ -z "${no_download}" ] && curl -LO "${rime_download_url}"
    tar --bzip2 -xf "${rime_archive}"
    [ -z "${no_download}" ] && curl -LO "${rime_deps_download_url}"
    tar --bzip2 -xf "${rime_deps_archive}"
)

mkdir -p librime/share
cp -R download/dist librime/
cp -R download/share/opencc librime/share/

# Swift 桥接头（sources/Squirrel-Bridging-Header.h）里的 <rime_api_stdbool.h>、
# <rime/key_table.h>，以及 MacOSKeyCodes.swift 用到的 XK_* 键值，都来自 librime
# 源码树（src/rime_api*.h、src/rime/key_table.h、include/X11/keysym.h），
# 预编译包的 dist/include 里只有 4 个 API 头，不够用。上游靠 librime git 子模块提供；但本仓库是
# SHA-256 对象格式，git 索引存不了 40 位的子模块 gitlink（update-index 直接报错），
# 所以改为下载同一 commit 的源码快照，只解出头文件，不参与编译。
if [ ! -f librime/src/rime/key_table.h ]; then
    librime_src_archive="librime-src.tar.gz"
    librime_src_url="https://github.com/rime/librime/archive/${rime_git_hash}.tar.gz"
    mkdir -p download/librime-src
    [ -z "${no_download}" ] && curl -L --fail -o "download/${librime_src_archive}" "${librime_src_url}"
    tar -xzf "download/${librime_src_archive}" -C download/librime-src
    # 只铺源码树里的 include/ 与 src/（含 src/rime_api*.h、src/rime/key_table.h、
    # include/X11/keysym.h）；不含根目录的 Makefile/CMakeLists，避免误触发源码编译
    cp -R download/librime-src/librime-*/include librime/
    cp -R download/librime-src/librime-*/src librime/
fi

# skip building librime and opencc-data; use downloaded artifacts
make copy-rime-binaries copy-opencc-data

echo "SQUIRREL_BUNDLED_RECIPES=${SQUIRREL_BUNDLED_RECIPES}"

# plum 已随仓库提供（见 README「为什么把 plum 收进仓库」）
# install Rime recipes
rime_dir=plum/output bash plum/rime-install ${SQUIRREL_BUNDLED_RECIPES}
make copy-plum-data
