# GMHealth

Games that reward moving, made with GameMaker. GMHealth reads the player's activity from **Apple Health** (iOS) and **Health Connect** (Android), only what
the player allows, and can save a workout done in the game.

**For use with Apple Health and Health Connect. Not made, endorsed or supported by Apple or Google. Not a medical product:** the numbers are estimates, not for
finding, treating or watching over an illness.

- Steps, distance, floors climbed, active energy, workouts, and if you need them heart rate and sleep: totals per hour, per day or for any time, and the single entries.
- What changed since the last look, permission for each kind of data, saving workouts made in the game, leaving out steps typed in by hand.
- Steps today from the phone's own step counter, without any health store.
- **Made-up days** on every platform: build and test the whole game on a desktop or in a browser, refusals and missing stores included.
- **Private by design:** only the kinds you tick are in the build, nothing is sent anywhere by the extension, no health values in the log.

```gml
if (os_type == os_windows) health_pretend_start();          // no health store on a desktop: made-up days
health_request_permission([HealthKind.Steps], false, function(_r)
{
    if (!_r.success) return;                                 // the player said no: the game goes on without it
    health_get_today(HealthKind.Steps, function(_day) { if (_day.success) egg.warmth = _day.total; });
});
```

**[Guide](docs/GUIDE.md)**: setup, every function, the rules of both stores, what a real iPhone build needs.

![The demo: steps hatch an egg (made-up days)](docs/pictures/demo.png)

## When to use it

**A good choice for:**

- Phone games that reward the day's steps, distance or workouts, read from Apple Health or Health Connect with the player's permission.
- Building the whole game on a computer first: made-up days work on every platform, refusals and missing stores included.

**Better with something else:**

- Counting steps only while the game is open: GMSensors has a live step sensor and needs no health store.
- Medical use of any kind: the numbers are estimates for play, not for finding, treating or watching over an illness.
- A release with no time for testing: it has only run in the iOS simulator and the Android emulator, never on a real phone or watch.

## Read this first

- **Never for ads.** Both stores forbid using health data for advertising, marketing or profiles, and selling or passing it on.
- **Google Play** wants a declaration for Health Connect with a reason for each kind, and a privacy policy. **Apple** wants the HealthKit capability, honest reason texts and a
  privacy policy. The guide explains both.
- **iOS never says that reading was refused:** it looks like "no data". Results carry `maybe_refused`.

## Platforms

| Platform | What works |
|---|---|
| iOS / iPadOS 15 or later | Apple Health (HealthKit), step counter (CoreMotion) |
| Android 8 or later | Health Connect: part of the system from Android 14; on Android 9 to 13 an app from the Play Store. Step counter: Android 8 or later |
| Windows, macOS, Linux, HTML5 | no health store: made-up days, or a clean `Unsupported` |

## Test results

On 2026-12-20 and 21, GameMaker runtime 2024.14.4.268. The made-up days are the same on every platform (30 days, one checksum).

| Where | Checks | What ran |
|---|---|---|
| Windows 10 | 282 passed, 0 failed | made-up days, every function, arguments, the `Unsupported` answers |
| macOS 27.2.1 | 282 passed, 0 failed | the same, in GameMaker's runner |
| Linux (Ubuntu 24.04) | 282 passed, 0 failed | the same |
| HTML5 (Edge) | 282 passed, 0 failed | the same |
| **iOS 27.2 simulator** | **325 passed, 0 failed** | the same, and **the real Apple Health of the simulator**: Apple's permission screen, a second app's made-up entries (steps, typed steps, floors, heart rate, sleep), totals per hour and day, changes, a workout saved and deleted |
| **Android 15 emulator** | **325 passed, 0 failed** | the same with **the emulator's real Health Connect** and its permission screen |
| iPhone build, unsigned | builds | the HealthKit entitlement and the reason texts are in the Xcode project and the app; never run |
| Android build with the default options | checked | *Steps* is the only health permission in the finished app |

Only made-up data was used: no test read anybody's own health data.

### Never tried

- **A real phone or watch.** No real iPhone build was signed: that needs the HealthKit capability on your own Apple account (see the guide). No data from an Apple Watch or a fitness app.
- The step counter with real steps: the simulator and the emulator have none, so only its `Unsupported` answer was seen there.
- A player who refuses, or allows only some kinds, on the real permission screens (tried with made-up days only); a locked phone.
- Health Connect as an app from the Play Store (Android 9 to 13), and `health_open_settings()` on a phone.
- Data older than 30 days, and a changes token that expired.
- Both stores' reviews: no game with GMHealth has been sent in.
- An iPad; iOS 15 to 26.

## The demo

`source/GMHealth_gml`: an egg that hatches with the day's steps, the last seven days, all kinds, and a page for the permissions. The extension's own default is *Steps* only; the demo
project ticks everything (`options/extensions/GMHealth.json`).

## What else exists

Looked up on 2026-12-20:

- YoYo Games publishes no extension for HealthKit, Health Connect or step counting (its public repositories on GitHub), and searching the web and GitHub for one for GameMaker found
  nothing. Other engines have some, for example a HealthKit plugin for Godot.
- Our own GMSensors has a live step sensor that counts only while the game listens. GMHealth's `health_pedometer_today()` asks for the steps of the day so far.
- **Names:** the extension is called GMHealth, not after either store. "Apple Health", "HealthKit" and "Health Connect" are used only to say what it works with, and it contains none of
  their logos or badges, which have rules of their own. Apple asks apps to write "Apple Health", not "HealthKit", in texts for players.

## Support

GMHealth is free, also in games that you sell (see the licence). If it helps your game, you can support Kaguva Games
on Ko-fi: https://ko-fi.com/kaguva. Tips pay for new extensions and test devices. They are never required.

## Licence

Free, also in games you sell, with this line in your credits: **Uses GMHealth by Kaguva Games**. See [LICENSE](LICENSE) and
[LICENSE-THIRD-PARTY.txt](LICENSE-THIRD-PARTY.txt). [HANDOFF.md](HANDOFF.md) is for whoever works on the extension.
