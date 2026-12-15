#!/bin/bash
# Installs the latest BarTab release into /Applications.
#   curl -fsSL https://raw.githubusercontent.com/shaorundev/BarTab/main/install.sh | bash
set -euo pipefail
REPO=${BARTAB_REPO:-shaorundev/BarTab}
url=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
  | grep -o '"browser_download_url": *"[^"]*\.zip"' | head -1 | cut -d'"' -f4)
[ -n "$url" ] || { echo "No release found for $REPO" >&2; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
echo "Downloading $url"
curl -fsSL "$url" -o "$tmp/BarTab.zip"
curl -fsSL "$url.sha256" -o "$tmp/sum" && (cd "$tmp" && sed "s/ .*/  BarTab.zip/" sum | shasum -a 256 -c -)
ditto -x -k "$tmp/BarTab.zip" "$tmp"
pkill -x BarTab 2>/dev/null || true
rm -rf /Applications/BarTab.app
mv "$tmp/BarTab.app" /Applications/
# Downloaded with curl, so no quarantine flag is set; clear it anyway in case.
xattr -dr com.apple.quarantine /Applications/BarTab.app 2>/dev/null || true
open /Applications/BarTab.app
echo "BarTab installed to /Applications."
