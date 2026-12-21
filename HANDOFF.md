# GMHealth: notes for whoever works on it

## Layout

- The public functions are GML: `scripts/GMHealth_functions`. `scripts/GMHealth_pretend` is the made-up source: the same requests, answered from
  made-up days. Every answer goes through one place that calls the callback exactly once.
- `extensions/GMHealth/source/spec.gmidl`: the 11 private native functions (`__health_native_*`). Answers come back through extgen's `func` callbacks.
- iOS: `extensions/GMHealth/source/src/ios/GMHealth_ios.mm` (HealthKit, CMPedometer). Android: `AndroidSource/Java/GMHealthKotlin.kt` (Health Connect, the step
  counter) and `GMHealthPrivacyActivity.java` (the page behind Health Connect's privacy link). Other platforms have no native code.
- `extensions/GMHealth/GMHealth.yy` is **written by `tools/make_ext_yy.py`**: options, manifest, Gradle, plist and entitlement injections. Each option adds
  only its own permission. The same script writes `options/extensions/GMHealth.json`, which ticks everything for the demo project only: the
  extension's own defaults stay at "Steps".
- `scripts/scr_gh_tests`: the self-test. `[any]` everywhere, `[none]` where there is no store, `[pretend]` the made-up days, `[native]` phones, `[store]` the real
  store with the made-up entries of `tools/test_seed`.

## Build and test

| What | Command |
|---|---|
| extgen (after changing spec.gmidl) | `bash tools/extgen_on_mac.sh` |
| iOS library | on the Mac: `bash tools/mac/build_native.sh`, then copy `iOSSourceFromMac/GMHealth.zip` back |
| Windows | `bash tools/windows/on_windowspc.sh` |
| HTML5 | `bash tools/web/run_web_pc.sh <output folder>` |
| macOS | on the Mac: `bash tools/mac/run_mac.sh` |
| iOS simulator | on the Mac: `bash tools/mac/ios_build.sh sim`, then `STORE=1 bash tools/mac/run_simulator.sh` |
| Android | `tools/android/build_android.ps1` (see its parameters), the seed app with Gradle in `tools/test_seed/android`, then `bash tools/android/run_emulator.sh game.apk seed.apk out` |

The Windows and HTML5 scripts run on a second PC reached as `ssh windowspc` (work folder `C:\gmhealth_test`); the HTML5 one also needs `tools/html5_check/build_html5.ps1` of our
GameNetworkingSockets project next to this repository.

**Only made-up data.** The seed apps refuse to run outside the simulator, and `run_emulator.sh` only takes `emulator-*` devices. Keep it so: nobody's own health data belongs in a test.

## Things learned

- A simulator build needs the HealthKit entitlement *in the program*: `ios_build.sh sim` signs with the identity "-", which needs no Apple account.
- Apple's permission screen belongs to the process `com.apple.HealthPrivacyService`; its "select all" row is `UIA.Health.AuthSheet.AllCategoryButton`. iOS 27.2 has a second page, "How much data", whose
  "Allow" stays grey until one of the two rows is chosen.
- An `HKAnchoredObjectQuery` that matches nothing gives an anchor at the *beginning*, not at now. The changes token therefore keeps a fixed start date.
- The Health Connect library wants minimum SDK 26, Android Gradle Plugin 8.9.1, compile SDK 36. GameMaker's minimum is lower: the manifest has
  `tools:overrideLibrary`, and the code checks the version before it touches the library.
- Health Connect's totals only count apps on the player's list of data sources. An app gets on it through the permission screen, not through `adb install -g`:
  with -g the entries can be read, but the totals are 0.
- Health Connect's totals can't leave out typed steps: when there are any, GMHealth adds the entries up itself (per hour, the app that counted most).
- GML: `date_create_datetime` and friends stop the game for dates before 1970 (also in the time zone's favour): `health_day_start` holds its input above 2 January 1970.
- GML: on HTML5 a script function is a *number* (typeof), and `is_callable(5.5)` can be true. The callback check allows whole numbers only.
- GML: `options/extensions/<Extension>.json` holds a project's own option values; `extension_get_option_value` and the injections use them.
