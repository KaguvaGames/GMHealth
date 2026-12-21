#!/bin/bash
# The self-test on an Android emulator that is running already, with the real Health Connect of the emulator and made-up entries
# (tools/test_seed/android). Presses "Allow all" and "Allow" as a player would. Never on a phone: only emulator-* devices.
#     [DEVICE=emulator-5554] bash tools/android/run_emulator.sh <game.apk> <seed.apk> <output folder> [seconds]
set -u
GAME="$1"; SEED="$2"; OUT="$3"; MAX="${4:-200}"; DEVICE="${DEVICE:-emulator-5554}"
case "$DEVICE" in emulator-*) ;; *) echo "only an emulator"; exit 1;; esac
A="${ADB:-adb} -s $DEVICE"; P=com.kaguva.gmhealth; S=com.kaguva.gmhealthseed
rm -rf "${OUT:?}"; mkdir -p "$OUT"
$A shell getprop ro.build.version.release
$A uninstall $P > /dev/null 2>&1; $A uninstall $S > /dev/null 2>&1
tapon() { # the middle of the first element whose text is exactly this
    local b; b=$(tr '>' '\n' < "$OUT/ui.xml" | grep -E "text=\"$1\"" | head -1 | sed -E 's/.*bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]".*/\1 \2 \3 \4/')
    [ -n "$b" ] || return 1
    set -- $b; $A shell input tap $((($1 + $3) / 2)) $((($2 + $4) / 2)); echo "pressed at $((($1 + $3) / 2)) $((($2 + $4) / 2))"
}
N=0
answer() { # presses the permission screens until the log holds $1, $2 seconds at most
    local t0=$SECONDS all=""
    while [ $((SECONDS - t0)) -lt "$2" ]; do
        $A logcat -d > "$OUT/log.txt" 2>/dev/null
        grep -q "$1" "$OUT/log.txt" && return 0
        if $A shell dumpsys activity activities 2>/dev/null | grep "topResumedActivity" | grep -qi "health.*permission\|permissioncontroller\|healthconnect"; then
            $A exec-out uiautomator dump /dev/tty 2>/dev/null > "$OUT/ui.xml"; N=$((N + 1))
            $A exec-out screencap -p > "$OUT/permission_$N.png"
            tapon "Get started" && { sleep 1; continue; }   # Health Connect's welcome page (no terms, no account)
            if [ -z "$all" ] && tapon "Allow all"; then all=1; sleep 1; continue; fi
            tapon "Allow" || tapon "Continue"
        fi
        sleep 1
    done
    return 1
}
# Both apps ask like any app: Health Connect's totals only count apps that the player allowed on its screen
$A install -r "$SEED" | tail -1
$A logcat -c; $A shell am start -W -n $S/.MainActivity > /dev/null
answer "GMHealthSeed: SEED " 60; grep "GMHealthSeed: SEED " "$OUT/log.txt" | cut -c1-300
$A install -r "$GAME" | tail -1        # without -g: the game must ask
[ -n "${GRANT_STEPS:-}" ] && $A shell pm grant $P android.permission.ACTIVITY_RECOGNITION
$A logcat -c; $A shell monkey -p $P -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
answer "autotest\] done RESULT" "$MAX"
$A exec-out screencap -p > "$OUT/end.png"
$A logcat -d > "$OUT/log.txt"
grep -E "FATAL EXCEPTION|E AndroidRuntime|UnsatisfiedLink" "$OUT/log.txt" | head -20
grep -oE "\[GMHealth autotest\] .*" "$OUT/log.txt" | sed 's/^\[GMHealth autotest\] //' | tee "$OUT/result.txt" | cut -c1-400
$A shell am force-stop $P; $A uninstall $P > /dev/null; $A uninstall $S > /dev/null
