#!/bin/bash
# Runs the app of ios_build.sh sim in an iOS simulator of its own and waits for the self-test. With STORE=1 it also puts made-up
# entries into the simulator's Apple Health and allows everything on the permission screens (tools/test_seed/ios), so that the
# self-test's [store] checks run on the real HealthKit. Without it, those checks end after 90 seconds as not allowed.
#     [STORE=1] [KEEP=1] bash tools/mac/run_simulator.sh [app] [output folder] [seconds]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP="${1:-/tmp/gmhealth_ios_sim/GMHealth.app}"; OUT="${2:-/tmp/gmhealth_ios_out}"; MAX="${3:-240}"
SIM_NAME=gmhealth_autotest_sim; B=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")
case "$B" in com.kaguva.*) ;; *) echo "refusing bundle id $B"; exit 1;; esac
rm -rf "${OUT:?}"; mkdir -p "$OUT"
UDID=$(xcrun simctl list devices | grep " $SIM_NAME (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
if [ -z "$UDID" ]; then
    RUNTIME=$(xcrun simctl list runtimes | grep -E "^iOS " | grep -v unavailable | tail -1 | sed -E 's/.* - (com\.apple\.[^ ]+).*/\1/')
    TYPE=$(xcrun simctl list devicetypes | grep -E "^iPhone 1[0-9] \(" | tail -1 | sed -E 's/.*\((com\.apple\.[^)]+)\).*/\1/')
    UDID=$(xcrun simctl create "$SIM_NAME" "$TYPE" "$RUNTIME")
fi
trap 'xcrun simctl shutdown "$UDID" 2>/dev/null; [ -n "${KEEP:-}" ] || xcrun simctl delete "$UDID" 2>/dev/null' EXIT
xcrun simctl boot "$UDID" 2>/dev/null; xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1
xcrun simctl uninstall "$UDID" "$B" 2>/dev/null
xcrun simctl install "$UDID" "$APP" || { echo "INSTALL FAILED"; exit 1; }
if [ -n "${STORE:-}" ]; then
    [ -d "$HOME/tools/cocoapods" ] && export GEM_HOME="$HOME/tools/cocoapods"; export LANG=en_US.UTF-8
    mkdir -p "$OUT/seed"
    ruby "$ROOT/tools/test_seed/ios/make_project.rb" "$OUT/seed" || exit 1
    (cd "$OUT/seed" && xcodebuild test -project GMHealthSeed.xcodeproj -scheme GMHealthSeed -destination "id=$UDID" -derivedDataPath dd -resultBundlePath result.xcresult > "$OUT/xctest.log" 2>&1) & LPID=$!
else
    xcrun simctl launch --console-pty "$UDID" "$B" > "$OUT/console.log" 2>&1 & LPID=$!
fi
DATA=""; S=0; LOG=""
while [ $S -lt "$MAX" ]; do
    sleep 2; S=$((S + 2))
    [ -z "$DATA" ] && DATA=$(xcrun simctl get_app_container "$UDID" "$B" data 2>/dev/null)
    LOG=$(find "$DATA" -name gmhealth_autotest_log.txt 2>/dev/null | head -1)
    [ -n "$LOG" ] && grep -q "RESULT=" "$LOG" && break
    kill -0 $LPID 2>/dev/null || { echo "app or test ended"; break; }
done
sleep 2; xcrun simctl io "$UDID" screenshot "$OUT/end.png" >/dev/null 2>&1
if [ -n "${STORE:-}" ]; then
    for _ in $(seq 60); do kill -0 $LPID 2>/dev/null || break; sleep 1; done
    grep -E "^SEED|^GAME|^PRESSED|^SCREEN|error:|Test Case|TEST" "$OUT/xctest.log" | cut -c1-400 | head -40
fi
xcrun simctl terminate "$UDID" "$B" 2>/dev/null; kill $LPID 2>/dev/null
find "$DATA" -name "gmhealth_autotest_*.png" -exec cp {} "$OUT/" \; 2>/dev/null
if [ -n "$LOG" ]; then cp "$LOG" "$OUT/"; cut -c1-400 "$LOG"; else echo "NO LOG after ${S}s"; tail -30 "$OUT"/console.log "$OUT"/xctest.log 2>/dev/null; fi
