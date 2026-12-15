#!/bin/bash
# Prints the GitHub release notes for a version: the English and the Chinese changelog sections,
# each followed by install steps, so both languages carry the same content.
#   scripts/release-notes.sh 0.1.0 > notes.md
set -euo pipefail
v=${1:?usage: release-notes.sh X.Y.Z}
cd "$(dirname "$0")/.."

section() {
  awk -v v="$v" '$0 ~ "^## \\[" v "\\]" {f=1; next} /^## \[/ {f=0} f' "$1"
}
en=$(section CHANGELOG.md)
zh=$(section CHANGELOG.zh-CN.md)
[ -n "$en" ] || { echo "CHANGELOG.md has no section for $v" >&2; exit 1; }
[ -n "$zh" ] || { echo "CHANGELOG.zh-CN.md has no section for $v" >&2; exit 1; }

cat <<EOF
**English** · [简体中文](#简体中文)

$en

### Install
Download \`BarTab-$v.zip\` below (Apple silicon + Intel, macOS 14+), unzip it, and move \`BarTab.app\` to Applications. On first launch, click "Open Anyway" in System Settings → Privacy & Security, or run \`xattr -dr com.apple.quarantine /Applications/BarTab.app\`.

---

## 简体中文

$zh

### 安装
下载下方的 \`BarTab-$v.zip\`（Apple 芯片和 Intel 通用，macOS 14 及以上），解压后把 \`BarTab.app\` 移到"应用程序"。第一次打开时，在"系统设置 → 隐私与安全性"里点"仍要打开"，或者运行 \`xattr -dr com.apple.quarantine /Applications/BarTab.app\`。
EOF
