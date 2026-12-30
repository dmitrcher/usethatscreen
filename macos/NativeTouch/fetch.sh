#!/bin/bash
# Downloads the libraries the experimental native touch build needs into macos/NativeTouch/deps.
# Both repositories are pinned to a commit; marionette.patch holds our changes. See docs/NATIVE-TOUCH.md.
set -euo pipefail
cd "$(dirname "$0")"

MARIONETTE=46c05fa68e665b038f155c40d884f731fa794669
LIBSRTP=448c27f9d976330f42f000000d6a0719b63dd073
PACKAGES=(AppleScreenSharing RemoteDesktopCore RemoteDesktopDecode SwiftSRTP)

STAMP="$MARIONETTE $LIBSRTP $(shasum -a 256 marionette.patch | cut -d' ' -f1)"
if [ -f deps/.stamp ] && [ "$(cat deps/.stamp)" = "$STAMP" ]; then exit 0; fi

checkout() { # url commit directory [path...]
    local url=$1 commit=$2 dir=$3
    shift 3
    git init -q "$dir"
    git -C "$dir" remote add origin "$url"
    if [ $# -gt 0 ]; then git -C "$dir" sparse-checkout set --no-cone "$@"; fi
    git -C "$dir" fetch -q --depth 1 --filter=blob:none origin "$commit"
    git -C "$dir" checkout -q FETCH_HEAD
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
echo "fetching Marionette ${MARIONETTE:0:7} and libsrtp ${LIBSRTP:0:7}"
checkout https://github.com/TuringSoftware/Marionette.git "$MARIONETTE" "$TMP/marionette" \
    "${PACKAGES[@]/#//Packages/}" /LICENSE-APACHE /NOTICE
checkout https://github.com/cisco/libsrtp.git "$LIBSRTP" "$TMP/libsrtp"
git -C "$TMP/marionette" apply "$PWD/marionette.patch"

mkdir "$TMP/deps" "$TMP/deps/licenses"
for p in "${PACKAGES[@]}"; do mv "$TMP/marionette/Packages/$p" "$TMP/deps/$p"; done
rm -rf "$TMP/libsrtp/.git" "$TMP/deps/SwiftSRTP/Sources/CLibSRTP/libsrtp"
mv "$TMP/libsrtp" "$TMP/deps/SwiftSRTP/Sources/CLibSRTP/libsrtp"
cp "$TMP/marionette/LICENSE-APACHE" "$TMP/marionette/NOTICE" "$TMP/deps/licenses/"
cp "$TMP/deps/SwiftSRTP/Sources/CLibSRTP/libsrtp/LICENSE" "$TMP/deps/licenses/LICENSE-libsrtp"
echo "$STAMP" > "$TMP/deps/.stamp"
rm -rf deps
mv "$TMP/deps" deps
