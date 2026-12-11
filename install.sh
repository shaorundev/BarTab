#!/bin/bash
# Installs the latest UsageBar release into /Applications.
#   curl -fsSL https://raw.githubusercontent.com/OWNER/usagebar/main/install.sh | bash
set -euo pipefail
REPO=${USAGEBAR_REPO:-OWNER/usagebar}
url=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
  | grep -o '"browser_download_url": *"[^"]*\.zip"' | head -1 | cut -d'"' -f4)
[ -n "$url" ] || { echo "No release found for $REPO" >&2; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
echo "Downloading $url"
curl -fsSL "$url" -o "$tmp/UsageBar.zip"
curl -fsSL "$url.sha256" -o "$tmp/sum" && (cd "$tmp" && sed "s/ .*/  UsageBar.zip/" sum | shasum -a 256 -c -)
ditto -x -k "$tmp/UsageBar.zip" "$tmp"
pkill -x UsageBar 2>/dev/null || true
rm -rf /Applications/UsageBar.app
mv "$tmp/UsageBar.app" /Applications/
# Downloaded with curl, so no quarantine flag is set; clear it anyway in case.
xattr -dr com.apple.quarantine /Applications/UsageBar.app 2>/dev/null || true
open /Applications/UsageBar.app
echo "UsageBar installed to /Applications."
