#!/usr/bin/env bash
#
# 把 data/keke 里的可可五笔配置合进 .app 的 SharedSupport。
#
# 做四件事：
#   1) 白名单清理：上游随包的注音、仓颉、全拼等方案一律删掉，只留 keke_wubi_*
#      （按自建前缀判断，不按方案名逐个枚举——上游方案名会变）
#   2) 铺可可配置：根目录 yaml + lua/ + keke_wubi_dict/ + img/
#   3) 兜底改 default.yaml 的 schema_list：万一 *_ .custom.yaml 没生效，
#      方案选单也不会是空的或者别人的
#   4) 自检：清单里的文件都在、且没有漏网的非可可方案
#
# 用法：keke-bundle.sh <path/to/可可五笔.app>
set -euo pipefail

APP="${1:?用法: keke-bundle.sh <可可五笔.app 路径>}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KEKE="${ROOT}/data/keke"
SS="${APP}/Contents/SharedSupport"

[[ -d "${SS}" ]] || { echo "找不到 SharedSupport: ${SS}" >&2; exit 1; }
[[ -d "${KEKE}" ]] || { echo "找不到配置目录: ${KEKE}" >&2; exit 1; }

shopt -s nullglob

# 1) 白名单清理 ------------------------------------------------------------
for f in "${SS}"/*.schema.yaml; do
    case "$(basename "${f}")" in
        keke_wubi_*) ;;
        *) rm -f "${f}" ;;
    esac
done
for f in "${SS}"/*.dict.yaml; do
    case "$(basename "${f}")" in
        keke_wubi_*) ;;
        *) rm -f "${f}" ;;
    esac
done
rm -f "${SS}"/*.custom.yaml

# 2) 铺可可配置 ------------------------------------------------------------
cp "${KEKE}"/*.yaml "${SS}"/
rm -f "${SS}/weasel.custom.yaml"  # 小狼毫专用，Mac 包里没有意义
for d in lua keke_wubi_dict img; do
    rm -rf "${SS:?}/${d}"
    cp -R "${KEKE}/${d}" "${SS}/${d}"
done

# 3) 兜底方案清单 ----------------------------------------------------------
#    prelude 的 default.yaml 列的是明月拼音之类的方案，那些 schema 已被删掉；
#    万一 default.custom.yaml 没被应用，方案选单就会是空的。这里直接改基座。
awk -v schemas="keke_wubi_86 keke_wubi_98 keke_wubi_nc" '
    { lines[NR] = $0 }
    END {
        n = split(schemas, S, " ")
        for (i = 1; i <= NR; i++) if (lines[i] == "schema_list:") found = 1
        if (!found) {
            print "schema_list:"
            for (j = 1; j <= n; j++) printf "  - schema: %s\n", S[j]
            print ""
        }
        for (i = 1; i <= NR; i++) {
            if (lines[i] == "schema_list:") {
                print "schema_list:"
                for (j = 1; j <= n; j++) printf "  - schema: %s\n", S[j]
                i++
                while (i <= NR && (lines[i] ~ /^[ \t]/ || lines[i] == "")) i++
                i--
                continue
            }
            print lines[i]
        }
    }
' "${SS}/default.yaml" > "${SS}/default.yaml.tmp"
mv "${SS}/default.yaml.tmp" "${SS}/default.yaml"

# 4) 旧系统图标兜底（Info.plist 的 CFBundleIconFile 指向它） ----------------
if [[ -f "${ROOT}/resources/RimeIcon.icns" ]]; then
    cp "${ROOT}/resources/RimeIcon.icns" "${APP}/Contents/Resources/RimeIcon.icns"
fi

# 5) 自检 ------------------------------------------------------------------
# 4.5) 清掉 AppleDouble 垃圾 + 重做签名 -------------------------------------
#  xcodebuild 签完之后我们又往 bundle 里灌了大量文件，签名（seal）必然失效；
#  签名不完整的输入法在 macOS 上会登记失败（表现为输入法列表里没有）。
#  这里清掉 ._* 残留、抹掉 xattr，然后重新做一次 ad-hoc 签名。
find "${APP}" -name '._*' -delete 2>/dev/null || true
xattr -cr "${APP}" 2>/dev/null || true
codesign --force --deep --sign - "${APP}"
codesign --verify --deep --strict "${APP}" && echo "签名校验通过（ad-hoc）"

# 5) 自检 ------------------------------------------------------------------
failed=0
for need in \
    default.yaml squirrel.yaml default.custom.yaml squirrel.custom.yaml \
    keke_wubi_86.schema.yaml keke_wubi_98.schema.yaml keke_wubi_nc.schema.yaml \
    keke_wubi_pinyin.schema.yaml \
    lua/keke_wubi_fuzzy_z.lua lua/keke_fuzzy_z_86.idx \
    keke_wubi_dict/keke_wubi_86_common.dict.yaml; do
    if [[ ! -e "${SS}/${need}" ]]; then
        echo "缺少文件: ${need}" >&2
        failed=1
    fi
done

leftover="$(cd "${SS}" && ls *.schema.yaml 2>/dev/null | grep -v '^keke_wubi_' || true)"
if [[ -n "${leftover}" ]]; then
    echo "仍有非可可方案: ${leftover}" >&2
    failed=1
fi

[[ ${failed} -eq 0 ]] || exit 1

echo "SharedSupport 就绪: $(cd "${SS}" && ls *.schema.yaml | tr '\n' ' ')"
