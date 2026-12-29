#!/usr/bin/env bash
#
# 开发用：从上游配置仓库同步 data/keke（发行包里带的就是这份快照）。
#
# 用法：
#   tools/keke-sync.sh                 # 按 data/keke/SOURCE 里锁定的 commit 同步
#   tools/keke-sync.sh <sha|branch>     # 临时换一个 ref 试
#
# 只在需要更新配置时手动跑；CI 不做网络同步，保证同一 commit 出的包内容一致。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${ROOT}/data/keke/SOURCE"
REPO="$(sed -n 's/^repo=//p' "${SRC}")"
LOCKED="$(sed -n 's/^commit=//p' "${SRC}")"
REF="${1:-${LOCKED}}"

[[ -n "${REPO}" && -n "${REF}" ]] || { echo "data/keke/SOURCE 里缺 repo/commit" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

# 必须按原始字节检出：Windows 上 core.autocrlf 会把 *.dict.yaml 转成 CRLF，
# 词库字节一变，lua/keke_fuzzy_z_*.idx 头部的签名立刻失配（见配置仓库 README）。
git -c core.autocrlf=false clone --quiet "${REPO}" "${TMP}/src"
git -C "${TMP}/src" -c core.autocrlf=false checkout --quiet -f "${REF}"

DST="${ROOT}/data/keke"
rm -rf "${DST:?}/lua" "${DST:?}/keke_wubi_dict" "${DST:?}/img"
rm -f "${DST}"/*.yaml "${DST}/LICENSE"

cp -a "${TMP}/src"/default.custom.yaml "${TMP}/src"/squirrel.custom.yaml \
      "${TMP}/src"/keke_wubi_86.dict.yaml "${TMP}/src"/keke_wubi_86.schema.yaml \
      "${TMP}/src"/keke_wubi_98.dict.yaml "${TMP}/src"/keke_wubi_98.schema.yaml \
      "${TMP}/src"/keke_wubi_nc.dict.yaml "${TMP}/src"/keke_wubi_nc.schema.yaml \
      "${TMP}/src"/keke_wubi_pinyin.dict.yaml "${TMP}/src"/keke_wubi_pinyin.schema.yaml \
      "${TMP}/src"/LICENSE "${DST}/"
cp -a "${TMP}/src"/lua "${TMP}/src"/keke_wubi_dict "${TMP}/src"/img "${DST}/"

SHA="$(git -C "${TMP}/src" rev-parse HEAD)"
# 用 perl 而不是 python3：macOS 自带 perl，不保证有 python3
perl -pi -e "s/^commit=.*/commit=${SHA}/" "${SRC}"

echo "已同步 ${REPO} @ ${SHA}"
