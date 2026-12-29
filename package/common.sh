#!/bin/bash

PROJECT_ROOT="$(cd "$(dirname "$BASH_SOURCE")/.."; pwd)"

# 版本号只有一处来源：Xcode 工程里的 CURRENT_PROJECT_VERSION。
# 不用 agvtool——那玩意儿要求工程开着 apple-generic 版本系统，还依赖工程状态，
# 直接读工程文件更稳（CI 与本地行为一致）。
PBXPROJ="${PROJECT_ROOT}/Squirrel.xcodeproj/project.pbxproj"

bump_version() {
    local version="$1"
    sed -i '' "s/CURRENT_PROJECT_VERSION = [0-9.]*;/CURRENT_PROJECT_VERSION = ${version};/g" "${PBXPROJ}"
}

get_app_version() {
    sed -n 's/.*CURRENT_PROJECT_VERSION = \([0-9][0-9.]*\);.*/\1/p' "${PBXPROJ}" | head -n 1
}

# deprecated
get_bundle_version() {
    sed -n '/CFBundleVersion/{n;s/.*<string>\(.*\)<\/string>.*/\1/;p;}' "$@"
}

match_line() {
    grep --quiet --fixed-strings "$@"
}
