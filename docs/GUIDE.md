# GMHealth guide

GMHealth reads activity data on the player's phone (steps, distance, floors, active energy, workouts, and if you really need them
heart rate and sleep) from **Apple Health** on iOS and from **Health Connect** on Android, for games that reward moving.

- [Before you start: is your game allowed to?](#before-you-start-is-your-game-allowed-to)
- [Setup](#setup) · [Quick start](#quick-start) · [Made-up days](#made-up-days-for-building-and-testing)
- [Permissions](#permissions) · [Hidden refusals on iOS](#ios-never-tells-that-reading-was-refused) · [Typed steps](#steps-typed-in-by-hand)
- [Every function](#every-function) · [Differences between the two stores](#differences-between-the-two-stores)
- [Store rules](#store-rules) · [What a real iPhone build needs](#what-a-real-iphone-build-needs) · [Problems](#problems)

**Not a medical product.** The numbers are estimates made by phones, watches and other apps. Don't use them, or let your game use them, to
detect, treat or watch over an illness, and don't give health advice from them.

## Before you start: is your game allowed to?

Health data is the most protected data on a phone. Both stores look at every app that uses it.

| | |
|---|---|
| **Allowed** | Games where moving gives something in the game: steps hatch an egg, a walk fills an energy bar, a dance is saved as a workout. Google names "health-integrated games" as an approved use, as long as the app stays a game and is no unapproved medical tool |
| **Never** | Ads. No health data, and nothing you work out from it, may go to an ad network, an ad profile, a data broker, or into decisions about credit, insurance or jobs. Both stores forbid it |
| **Never** | Made-up entries. Save only workouts the player really did |
| **Children** | Google forbids Health Connect in apps made only for children. If children are part of your audience, read both stores' family rules first |
| **Sharing** | Leaderboards, friends' lists and your own server need the player's clear yes for exactly that, and your privacy policy must say it. The safest game keeps everything on the phone |

What GMHealth does for you: it asks only for the kinds you tick, puts only those permissions into the game, has no network code, writes no
health value to the log, and keeps nothing (except one step counter reading on Android, see
[health_pedometer_today](#health_pedometer_todaycallback-ask)). What your game does with an answer is up to you: **don't `show_debug_message`
health values, don't send them to analytics, and don't put them in a save that goes to iCloud** (Apple forbids health data in iCloud). Save
what the player earned (coins, eggs), not the health data.

## Setup

1. Copy the extensions `GMHealth` and `ExtensionCore` and the scripts `GMHealth_API`, `GMHealth_functions`, `GMHealth_pretend`,
   `ExtensionCore_api` and `ExtensionCore_exports` into your project (or import them with *Tools > Import Local Package*).
2. Open the extension `GMHealth` and tick **only what your game uses**:

| Option | Default | |
|---|---|---|
| Use the health store | on | off: nothing of Apple Health or Health Connect goes into the game |
| Steps | on | |
| Walking and running distance, Floors climbed, Active energy, Workouts, Heart rate, Sleep | off | each adds one permission on Android |
| Android: older than 30 days | off | Health Connect's extra permission for older data. Google wants a reason |
| Workouts made in the game, ... with their energy, ... with their distance | off | writing |
| Use the step counter | off | `health_pedometer_today()`, without any health store |
| iOS reasons (reading, writing, step counter) | example texts | shown on Apple's permission screen. Say what *your game* does with the data |
| Android: privacy page, address of your privacy policy | example text, empty | shown when the player taps the privacy link on Health Connect's screen. It must be true |

   These texts go into XML files: write `&amp;` for &, `&lt;` for <, and in the Android text `&quot;` for ".

3. **Android** (*Game Options > Android*): Compile SDK **36**, Android Gradle Plugin **8.9.1** or newer and Gradle **8.11.1** or newer (the Health
   Connect library asks for it), JDK 17. The minimum SDK may stay at 24: below Android 8 the extension answers `Unsupported`.
   The Internet permission is GameMaker's own option on that page, not GMHealth's: turn it off if your game doesn't need it. GameMaker's Bluetooth permissions stayed in our test build even with their option off. Turn off *Allow backup* if you save anything about the player's days.
4. **iOS**: see [What a real iPhone build needs](#what-a-real-iphone-build-needs). iOS 15 or newer.

## Quick start

```gml
/// Create: on a desktop there is no health store, so play with made-up days
if (!health_is_available() && (os_type == os_windows || os_type == os_macosx || os_type == os_linux)) health_pretend_start();
steps = 0;

show_steps = function()
{
    health_get_today(HealthKind.Steps, function(_r)
    {
        if (_r.success) steps = _r.total;
        else show_message_async(health_error_name(_r.error));
    });
};

/// when the player presses "Use my steps": ask, then read
health_request_permission([HealthKind.Steps], false, function(_r) { if (_r.success) show_steps(); });
```

How every request works:

- It returns a `HealthError` at once, and calls your callback **exactly once**, always later (never inside the call), also after an error.
- Every result has `success`, `error` (`HealthError`), `message` (for you, in English), `operation` and `pretend` (true for made-up days),
  besides the fields named below. The fields are there after an error too, with empty values.
- Use a method or a function as the callback. A method bound to an instance that was destroyed meanwhile is your risk: call `health_cancel_all()` first.
- Up to 32 requests can wait at the same time.
- Times are **Unix seconds** (`health_time_now()`, `health_day_start()`). Days are the calendar days of the phone's time zone.

Reward each day only once: keep "steps already paid today" in your save, and pay the difference. A day's number can also go **down** (the
player deletes an entry): never take a reward back.

## Made-up days, for building and testing

`health_pretend_start()` replaces the health store with made-up days, on every platform: the same seed gives the same days everywhere. The clock runs
on by itself, days go on, and you can try what is hard to try on a phone:

```gml
health_pretend_start({ steps_per_day: 9000 });
health_pretend_add(HealthKind.Steps, 500);      // the player "walks" 500 steps
health_pretend_skip_time(86400);                // tomorrow
health_pretend_start({ answers: [] });          // a player who refuses everything
health_pretend_start({ hide_refusals: true });  // ... on an iPhone
health_pretend_start({ status: HealthStatus.NeedsUpdate });
```

Every result says `pretend: true`. **Don't leave it on in a game you publish.**

## Permissions

- Ask when the player opens the feature that needs it, not when the game starts, and say why on a screen of your own first.
- `health_request_permission(kinds, write, callback)` shows the system's screen only when something is left to ask. Players can allow some kinds and
  refuse others: the game must work with any mix, and without any.
- The game must stay playable for players who refuse.
- Android: after two refusals the system shows no screen any more. `health_open_settings()` opens the place where the player can change it.
- iOS: only the player can change it, in *Settings > Health > Data Access & Devices* or in the Health app. No app may open that page.
- The same screen may have been answered, and later changed, in the settings: read what you need each time and handle the errors.

### iOS never tells that reading was refused

Apple hides it, because a refusal can itself tell something about a person's health. After the player answered, access is
`HealthAccess.Unknown`, and refused data simply looks like **no data**. So:

- Results have `maybe_refused`: true when nothing came *and* the system hides refusals.
- Show something like "No steps found. Is reading allowed in the settings?", not "You refused" and not "You did not walk".
- Never lock a part of the game until reading is "granted" on iOS: that can't be known.

The same goes for the player's choice, on newer iOS versions, to share only the last 30 days: older days then just look empty.

Refusing to *write* is not hidden.

### Steps typed in by hand

Players can type any number into Apple Health and Health Connect. Every reading function can leave those out: pass `true` as `ignore_typed`, or use
the option of `health_get_samples`. Samples carry `typed`.

This stops the simplest cheat only. Apps can write what they like without marking it as typed, and phones can be shaken. Use a sensible daily limit for
rewards, and don't base prizes of real value on steps.

## Every function

Kinds: `HealthKind.Steps, Distance (m), Floors, ActiveEnergy (kcal), Workouts (min), HeartRate (bpm), Sleep (min)`.

### What is here

| Function | |
|---|---|
| `health_is_available()` | true when health data can be read here |
| `health_get_info()` | `{ source ("healthkit", "health_connect", "pretend", "none"), status (HealthStatus), reason, platform, os_version, kinds, write_workouts, pedometer, hides_refusals, history (days, -1: no limit known), simulator, extension_version }` |
| `health_open_settings()` | the phone's page for these permissions; when Health Connect must be updated, its page in the Play Store |
| `health_get_last_error()`, `health_get_last_message()`, `health_get_version()` | |
| `health_kind_name(kind)`, `health_kind_unit(kind)`, `health_error_name(error)`, `health_access_name(access)`, `health_workout_name(workout)`, `health_sleep_name(stage)` | English texts |

`HealthStatus`: `Unsupported` (no store on this device), `NeedsUpdate` (Android: Health Connect must be installed or updated), `Available`.

### Times

| Function | |
|---|---|
| `health_time_now()` | Unix seconds (in pretend mode: the pretend clock) |
| `health_time_from_date(datetime)`, `health_time_to_date(time)` | from and to GameMaker's datetimes |
| `health_day_start([days_ago], [time])` | midnight in the phone's time zone; also right on days of 23 and 25 hours |

### Permission

| Function | result |
|---|---|
| `health_request_permission(kinds, write_workouts, callback)` | `{ read: [HealthAccess per HealthKind], write, granted, unknown, asked_now }` |
| `health_get_permission(kinds, write_workouts, callback)` | the same, without showing anything |

`HealthAccess`: `NotInBuild` (not ticked), `NotAsked`, `Refused`, `Granted`, `Unknown` (iOS: answered, but the answer is hidden).

### Reading

| Function | result |
|---|---|
| `health_get_today(kind, callback, [ignore_typed])` | today so far: `total` |
| `health_get_days(kind, count, callback, [ignore_typed])` | the last days, oldest first, today last: `totals` |
| `health_get_totals(kind, from, to, per, callback, [ignore_typed])` | `per`: `HealthPer.All`, `.Hour` or `.Day`, at most 1000 parts |
| `health_get_samples(kind, from, to, callback, [options])` | the single entries. options: `{ limit (1000, up to 5000), ignore_typed, newest_first }` |
| `health_get_changes(kinds, token, callback)` | what came or went since the last look |

Totals: `{ kind, per, from, to, totals: [{ from, to, value, has_data, lowest, highest }], total, has_data, maybe_refused }`. Phone and watch often
count the same walk: totals count it once. **Don't add up samples yourself**, they contain both.

- Heart rate: `value` is the average, with `lowest` and `highest`. `total` is the average of the parts.
- Sleep per day: the night that *ended* on that day, from 18:00 to 18:00. Time in bed and awake is not counted. Workouts: minutes.

Samples: `{ kind, from, to, samples: [...], more, maybe_refused }`, each `{ uid, kind, from, to, value, typed, mine (this game wrote it), app, workout,
title, energy, distance, stage }`. -1 means "not known" or "not for this kind".

Changes: start with the token `""`: that only gives a token. Keep the newest `result.token` in your save (it holds no health data) and pass it next
time, with the same kinds: `{ token, expired, added (samples), removed (uids), more }`. `more`: call again with the new token. `expired` (Android,
after 30 days): read the days again and go on with the new token.

### Writing

```gml
health_workout_write({ workout: HealthWorkout.Dancing, from: started, to: health_time_now(), energy: 45, title: "Song 3" }, function(_r)
{
    if (_r.success) last_workout = _r.uid;
});
```

| Function | result |
|---|---|
| `health_workout_write(workout, callback)` | `{ uid, saved_energy, saved_distance }`. `energy` (kcal), `distance` (m) and `title` may be left out |
| `health_workout_delete(uid, callback)` | deletes a workout of this game, with its energy and distance |

Write only what the player really did, and only energy you can estimate honestly. Leave it out otherwise.

### health_pedometer_today(callback, [ask])

Steps today from the phone's own step counter, without Apple Health or Health Connect, for games that need nothing else:
`{ steps, distance, floors_climbed, since, whole_day }` (-1: not known). The player is asked for motion access (iOS) or physical activity (Android).

- **iOS** remembers a week: the number covers the whole day, with distance and floors.
- **Android** only counts since the phone was started. The number covers the time since the game's first look of the day (`since`), or since the phone was
  started when that was today. Look when the game opens, and for real days use Health Connect. To do this, the counter's reading is kept in the
  game's private storage on the phone.

For steps *while the player watches* (a live step sound, a walking game) use a live sensor, such as the step counter in our GMSensors.

### The rest

| Function | |
|---|---|
| `health_cancel_all()` | answers every waiting request with `Cancelled`. Call it before a room ends |
| `health_pretend_start([options])`, `health_pretend_stop()`, `health_pretend_is_on()` | made-up days. options: `{ seed, steps_per_day, typed, kinds, write, answers, answer_write, hide_refusals, status, delay, now }`, explained in the script |
| `health_pretend_add(kind, value, [from], [to], [typed], [more])`, `health_pretend_remove(uid)` | add or take away an entry |
| `health_pretend_skip_time(seconds)`, `health_pretend_set_access(kind, allowed)`, `health_pretend_set_status(status)` | |

### Errors

| HealthError | What to do |
|---|---|
| `Unsupported` | no health store on this device: play without, or use the step counter |
| `NeedsUpdate` | Android: offer `health_open_settings()`, which opens Health Connect's store page |
| `NotInBuild` | the kind is not ticked in the extension's options |
| `NotAsked` | call `health_request_permission` first |
| `Refused` | the player said no: go on without it |
| `InvalidArgument` | `message` says which one |
| `Busy` | 32 requests are waiting, the permission screen is open already, or Health Connect wants fewer requests |
| `Cancelled` | `health_cancel_all()` was called, or the pretend source was switched |
| `MissingSetup` | iOS: a reason text or the HealthKit entitlement is missing |
| `Locked` | iOS: health data can't be read while the phone is locked: try again later |
| `TooMuch` | more entries than fit: ask for a shorter time |
| `NotFound` | no workout of this game has that uid |
| `Failed` | everything else: `message` holds the system's text |

## Differences between the two stores

| | Apple Health | Health Connect |
|---|---|---|
| Refused reading | hidden, looks like no data | told: `Refused` |
| How far back | everything, or only the last 30 days and later: newer iOS versions let the player choose (seen on iOS 27.2). The game isn't told which | 30 days before the first yes, more with the option *older than 30 days* |
| Who fills it | iPhone and Apple Watch by themselves | Android 14 and newer count steps themselves once an app may read them; everything else comes from other apps (a watch's or a fitness app), so it is often empty |
| Heart rate and sleep samples | one entry each | one entry holds many: their uids are `<uid>#<number>`, and `removed` names the part before `#` |
| Totals without typed steps | HealthKit merges phone and watch | when typed steps are in the time asked for, GMHealth adds up the rest itself: in each hour, the app that counted most |
| Whose data is in the totals | the player's list of sources | the player's list of *data sources and priority* in Health Connect: `health_get_samples` can show entries of an app that the totals leave out |
| `app` of a sample | the app's name | often only its package name: Android hides other apps' names |
| `HealthWorkout.Game` | "Fitness Gaming" | has no such kind: saved as "other workout" |
| Energy and distance of a workout sample | given | -1 (Health Connect keeps them as entries of their own) |
| Distance of a cycled, swum, rowed or skated workout | not saved (Apple Health keeps those apart from walking) | saved |
| Changes | tokens don't expire. Watched are entries that start later than 30 days before the first look; `removed` can hold uids your game never saw | tokens expire after 30 days |

GMHealth reads only while the game is open. Both systems need extra permissions for reading in the background: they are not built in.

## Store rules

Rules change: read the linked pages before you publish. This is a summary by game developers, not legal advice.

**Apple** ([App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) 2.5.1 and 5.1.3, [HealthKit design rules](https://developer.apple.com/design/human-interface-guidelines/healthkit)):

- Say in the App Store description and in the game that it uses Apple Health, and use it for something about health or fitness that the player sees.
- No ads, marketing or data mining with it, no giving it to others without the player's yes, no health data in iCloud, no false entries.
- A privacy policy is required, in the store and in the game. Fill in App Store Connect's *App Privacy* answers (Health & Fitness) if any of it leaves the phone.
- In texts for players write "Apple Health" or "the Health app", not "HealthKit". Don't copy Apple's permission screen, and don't draw Activity rings for anything else.
  The Health icon and the "Works with Apple Health" badge have their own rules; GMHealth contains no logos.

**Google Play** ([Health Connect: publish your app](https://developer.android.com/health-and-fitness/health-connect/publish), [policy](https://support.google.com/googleplay/android-developer/answer/16679511), [questions and answers](https://support.google.com/googleplay/android-developer/answer/12991134)):

- In the Play Console fill in the **Health apps declaration** (*App content*) and give a reason for every single permission. The approved use for games is
  "health-integrated games" (or "rewards"). Untick what you can't explain: each extra permission can stop the review.
- A **privacy policy** in the store listing and inside the game, which names the health data, what you do with it and how it is deleted. The privacy page of GMHealth shows your
  text and the address: use the same address.
- No ads, no selling, no credit, insurance or job decisions, no public posting without the player's yes; send it only encrypted, if at all.
- The Data safety form has to match.

## What a real iPhone build needs

GMHealth was tested in the simulator only (see the README). For a real iPhone you do this on your own Apple account:

1. A paid Apple developer account. On developer.apple.com, open your App ID (a full bundle id, not a wildcard) and tick the capability **HealthKit** (the plain one; not "clinical health
   records", and no "background delivery").
2. Make a **new provisioning profile** after that (development, and one for the App Store) and choose it in GameMaker or Xcode. An old profile doesn't hold the
   entitlement: Xcode then stops with *"provisioning profile doesn't include the com.apple.developer.healthkit entitlement"*.
3. In the extension's options: *Use the health store* on (it writes the entitlement `com.apple.developer.healthkit` into the Xcode project) and your own reason texts. Without a text
   Apple's system would stop the game, so GMHealth answers `MissingSetup` instead.
4. The step counter alone (*Use the health store* off, *Use the step counter* on) needs no capability, only its reason text.
5. For the App Store: the privacy policy, the description that names Apple Health, and the App Privacy answers.

## Problems

| | |
|---|---|
| Android build: *requires Android Gradle plugin 8.9.1 or higher* or *compileSdk 36* | *Game Options > Android*: see [Setup](#setup) |
| Android build: *uses-sdk:minSdkVersion 24 cannot be smaller than version 26* | the extension's manifest part is missing: is GMHealth on for Android? |
| Android: the permission screen closes at once | the player refused twice (use `health_open_settings()`), or the privacy page is missing in the manifest |
| Android: no steps although the player walked | nothing has written any. On Android 14 and newer the phone starts counting after the first permission; on older ones a fitness app must write them |
| iOS: `MissingSetup` | the message names the text; or the entitlement is not in the build |
| iOS: always empty | the player refused (hidden), or there is no data. In the simulator there is never any, unless you type it into its Health app |
| Desktop: `Unsupported` | that is right: use `health_pretend_start()` |
