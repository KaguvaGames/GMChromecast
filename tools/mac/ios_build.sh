#!/bin/bash
# Builds GMChromecast.zip (the iOS xcframework) and links the demo for a real device and for the simulator, without signing.
#     bash tools/mac/ios_build.sh [work folder]
# The Mac needs no CocoaPods: instead of the pod google-cast-sdk the app links the same SDK from third_party/cast_ios
# (tools/mac/fetch_cast_ios.sh). It proves that everything compiles and links; casting needs a device and a TV (TESTING.md).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="${1:-/tmp/gmchromecast_x/ios}"
export PATH="$HOME/tools/bin:$PATH"
RT=$(ls -d /Users/Shared/GameMakerStudio2/Cache/runtimes/runtime-* | sort -V | tail -1)
IGOR="$RT/bin/igor/osx/arm64/Igor"
UF=$(dirname "$(ls -t "$HOME/Library/Application Support/GameMakerStudio2"/*/licence.plist | head -1)")
OUT="$WORK/out"
rm -rf "$WORK"; mkdir -p "$WORK/proj" "$OUT"

echo "== xcframework"
EXT="$ROOT/source/GMChromecast_gml/extensions/GMChromecast/source"
SDK="$EXT/third_party/cast_ios/GoogleCast.xcframework"
[ -d "$SDK" ] || bash "$ROOT/tools/mac/fetch_cast_ios.sh" || exit 1
(cd "$EXT" && cmake --preset ios-xcframework-native-release > "$OUT/cmake.log" 2>&1 \
    && cmake --build --preset gmchromecast-ios-xcframework-native-release >> "$OUT/cmake.log" 2>&1) \
    || { echo "XCFRAMEWORK BUILD FAILED"; grep -E "error" "$OUT/cmake.log" | head -20; exit 1; }
grep -E "warning:" "$OUT/cmake.log" | grep -v "has no symbols" | sort -u | head -10

echo "== igor ($(basename "$RT"))"
# build a copy of the project, never the repo folder (Igor writes beside it)
cp -R "$ROOT/source/GMChromecast_gml/." "$WORK/proj/"
rm -rf "$WORK/proj/extensions/GMChromecast/source"
(cd "$WORK" && "$IGOR" -j=8 "--project=$WORK/proj/GMChromecast.yyp" --config="${CONFIG:-Default}" "--rp=$RT" "--uf=$UF" \
    "--cache=$WORK/cache" "--temp=$WORK/temp" "--of=$WORK/bin/game.ios" "--tf=$WORK/bin/GMChromecast.ipa" -r=VM -- ios Package \
    > "$OUT/igor.log" 2>&1)
XP="$WORK/bin/GMChromecast"
[ -d "$XP/GMChromecast.xcodeproj" ] || { echo "IGOR MADE NO XCODE PROJECT"; grep -iE "error" "$OUT/igor.log" | head -20; exit 1; }
# Igor leaves Fw/ empty when it runs on the Mac itself (the IDE unzips the framework when it builds remotely)
unzip -q -o "$WORK/proj/extensions/GMChromecast/iOSSourceFromMac/GMChromecast.zip" -d "$XP/Fw"
echo "-- Podfile"; cat "$XP/Podfile" 2>/dev/null; rm -f "$XP/Podfile"

for TARGET in ${TARGETS:-iphoneos iphonesimulator}; do
    echo "== xcodebuild $TARGET (no signing)"
    PLATFORM="iOS"; SLICE=ios-arm64
    [ $TARGET = iphonesimulator ] && PLATFORM="iOS Simulator" && SLICE=ios-arm64_x86_64-simulator
    # the pod's dependency GTMSessionFetcher, as a static library
    GTM="$WORK/gtm_$TARGET"; mkdir -p "$GTM"
    ARCHS="-arch arm64"; MIN=-miphoneos-version-min=16.0
    [ $TARGET = iphonesimulator ] && ARCHS="-arch arm64 -arch x86_64" && MIN=-mios-simulator-version-min=16.0
    (cd "$GTM" && for F in "$EXT"/third_party/cast_ios/gtm-session-fetcher/Sources/{Core,Full}/*.m; do
        xcrun -sdk $TARGET clang $ARCHS $MIN -fobjc-arc -O2 -w -I"$EXT/third_party/cast_ios/gtm-session-fetcher/Sources/Core/Public" \
            -I"$EXT/third_party/cast_ios/gtm-session-fetcher/Sources/Full/Public" -c "$F" || exit 1
    done && xcrun libtool -static -o libGTMSessionFetcher.a *.o) > "$OUT/gtm_$TARGET.log" 2>&1 || { echo "GTMSessionFetcher FAILED"; tail -5 "$OUT/gtm_$TARGET.log"; exit 1; }
    (cd "$XP" && xcodebuild -project GMChromecast.xcodeproj -scheme GMChromecast -configuration Release -sdk $TARGET \
        -destination "generic/platform=$PLATFORM" -derivedDataPath "$WORK/dd" CODE_SIGNING_ALLOWED=NO \
        IPHONEOS_DEPLOYMENT_TARGET=16.0 "FRAMEWORK_SEARCH_PATHS=\$(inherited) $SDK/$SLICE" \
        "OTHER_LDFLAGS=\$(inherited) -ObjC -lc++ -lz $GTM/libGTMSessionFetcher.a -framework GoogleCast -framework CoreImage -framework AVKit -framework AVRouting -framework CFNetwork -framework Accelerate -framework AudioToolbox -framework AVFoundation -framework CoreBluetooth -framework CoreData -framework CoreFoundation -framework CoreGraphics -framework CoreMedia -framework CoreText -framework Foundation -framework MediaAccessibility -framework MediaPlayer -framework Network -framework QuartzCore -framework Security -framework SystemConfiguration -framework UIKit" build > "$OUT/xcodebuild_$TARGET.log" 2>&1)
    if ! grep -q "BUILD SUCCEEDED" "$OUT/xcodebuild_$TARGET.log"; then
        echo "FAILED"; grep -E "error:|Undefined symbols|referenced from" "$OUT/xcodebuild_$TARGET.log" | sort -u | head -30; exit 1
    fi
    APP="$WORK/dd/Build/Products/Release-$TARGET/GMChromecast.app"
    echo "ok: $APP ($(lipo -archs "$APP/GMChromecast"))"
    plutil -p "$APP/Info.plist" | grep -A4 -E "LocalNetwork|Bonjour|MinimumOS"
    # without the framework in GMChromecast.yy the app links too, but has no GMChromecast in it
    nm "$APP/GMChromecast" 2>/dev/null | grep -q "OBJC_CLASS_\$_GMChromecastBridge" || { echo "FAILED: GMChromecast is not in the app"; exit 1; }
    echo "Cast classes in the app: $(nm "$APP/GMChromecast" 2>/dev/null | grep -c "OBJC_CLASS_\$_GCK")"
done
