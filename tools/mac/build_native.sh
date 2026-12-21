#!/bin/bash
# Builds GMHealth.xcframework (iPhone + simulator, packed as iOSSourceFromMac/GMHealth.zip). Android is Kotlin, built with the
# game; every other platform is GML. Run on a Mac:  bash tools/mac/build_native.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; export PATH="$HOME/tools/bin:/opt/homebrew/bin:$PATH"
E="$ROOT/source/GMHealth_gml/extensions/GMHealth/source"; cd "$E" || exit 1
mkdir -p out
perl "$ROOT/tools/mac/patch_ios_min.pl" cmake/apple_mobile/extgen_xcframework_package.cmake || exit 1
P=$(cmake --list-presets | grep -oE "ios-xcframework(-native|-objc)?-release" | head -1)
(cmake --preset "$P" > out/ios.log 2>&1 && cmake --build "out/build/$P" --config Release --target package_ios_xcframework >> out/ios.log 2>&1) \
    || { echo "XCFRAMEWORK BUILD FAILED"; grep -E "error" out/ios.log | head -30; tail -5 out/ios.log; exit 1; }
grep -E "warning:" out/ios.log | grep -v "has no symbols" | sort -u | head -20
Z="$E/../iOSSourceFromMac/GMHealth.zip"; ls -l "$Z"; unzip -l "$Z" | tail -12
T=$(mktemp -d); unzip -q "$Z" -d "$T"
find "$T" -type f | while read -r f; do strings "$f" | grep -qE "/Users/|/home/" && echo "USER PATH IN $(basename "$f")"; done; echo "path check done"
rm -rf "$T"
