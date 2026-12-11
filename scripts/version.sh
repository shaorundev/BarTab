#!/bin/bash
# Prints the version of the current checkout as shell assignments.
#
#   VERSION file   the next public release, e.g. 0.1.0 (bumped right after each release)
#   tag v0.1.0     a public release            -> DISPLAY_VERSION=0.1.0
#   tag v0.1.0-beta.1                          -> DISPLAY_VERSION=0.1.0-beta.1
#   anything else  an internal build           -> DISPLAY_VERSION=0.1.0-dev.<commits since last tag>+<sha>
#
# MARKETING_VERSION (CFBundleShortVersionString) is always the plain X.Y.Z;
# BUILD_NUMBER (CFBundleVersion) is the commit count, so it only ever goes up.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
base=$(tr -d ' \n' < "$root/VERSION")
git=(git -C "$root")

if "${git[@]}" rev-parse --verify -q HEAD >/dev/null 2>&1; then
  build=$("${git[@]}" rev-list --count HEAD)
  sha=$("${git[@]}" rev-parse --short=7 HEAD)
  tag=$("${git[@]}" describe --tags --exact-match --match 'v[0-9]*' 2>/dev/null || true)
  dirty=$("${git[@]}" status --porcelain --untracked-files=no | head -1)
  last=$("${git[@]}" describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)
  since=$([ -n "$last" ] && "${git[@]}" rev-list --count "$last"..HEAD || echo "$build")
else
  build=0; sha=nogit; tag=""; dirty=""; since=0
fi

if [ -n "$tag" ] && [ -z "$dirty" ]; then
  display=${tag#v}
  if [ "${display%%-*}" != "$base" ]; then
    echo "error: tag $tag does not match VERSION ($base)" >&2
    exit 1
  fi
else
  display="$base-dev.$since+$sha${dirty:+.dirty}"
fi

echo "MARKETING_VERSION=$base"
echo "BUILD_NUMBER=$build"
echo "DISPLAY_VERSION=$display"
