#!/bin/bash
# Downloads Google's Cast SDK for iOS (static, 4.8.6) into third_party/cast_ios. It is Google's, under Google's terms
# (https://developers.google.com/cast/docs/terms), and stays out of this repository: .gitignore has it.
#     bash tools/mac/fetch_cast_ios.sh
# Only for building GMChromecast.zip: a game gets the same SDK from the pod google-cast-sdk.
set -e
URL=https://dl.google.com/dl/chromecast/sdk/ios/GoogleCastSDK-ios-4.8.6_static.zip
SHA=e1fe7fd6f2bf4b58e830d378fafc435d159bd755f7ee20fd3033aa1ce313cd6e
DEST="$(cd "$(dirname "$0")/../.." && pwd)/source/GMChromecast_gml/extensions/GMChromecast/source/third_party/cast_ios"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
curl -fL --silent --show-error -o "$TMP/cast.zip" "$URL"
echo "$SHA  $TMP/cast.zip" | shasum -a 256 -c -
unzip -q "$TMP/cast.zip" -d "$TMP/x"
rm -rf "$DEST"; mkdir -p "$DEST"
mv "$(find "$TMP/x" -name GoogleCast.xcframework -maxdepth 3 | head -1)" "$DEST/"
# The SDK needs Google's GTMSessionFetcher (open source, Apache 2.0); the pod brings it into a game by itself
git clone -q --depth 1 --branch v5.3.1 https://github.com/google/gtm-session-fetcher.git "$DEST/gtm-session-fetcher"
rm -rf "$DEST/gtm-session-fetcher/.git"
echo "ok: $DEST"
