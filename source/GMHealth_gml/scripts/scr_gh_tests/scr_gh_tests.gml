// The self-test: every check of GMHealth that a program can do. new HealthTests(), then step() once per frame until it
// returns true. list holds { name, pass, detail }, info holds lines of text. Marked in each name:
//   [any]      the same on every platform: names, times, arguments
//   [none]     desktops and browsers without the pretend source: every request is answered "Unsupported"
//   [pretend]  the made-up days, the same on every platform
//   [native]   phones: what the native code says before anything was asked
//   [store]    only on Android's emulator and Apple's simulator, never on a real phone: the real Health Connect / HealthKit with
//              made-up entries. Somebody (or tools/) must allow everything on the permission screen within 90 seconds.

function HealthTests() constructor
{
    list = [];
    info = [];
    steps = [];
    index = -1;
    limit = 0;
    in_call = false;
    answers = {};
    native = __health_native();
    fixed = health_day_start(0, 1781100000) + 54000; // 15:00 on 2026-06-10, wherever this runs
    token = "";
    uid = "";
    store = false;
    everything = [0, 1, 2, 3, 4, 5, 6];

    static check = function(_name, _pass, _detail = "")
    {
        array_push(list, { name: _name, pass: bool(_pass), detail: string(_detail) });
        return _pass;
    };
    static equal = function(_name, _got, _want)
    {
        var _a = string(_got);
        var _b = string(_want);
        return check(_name, _a == _b, (_a == _b) ? string_copy(_a, 1, 60) : $"got {string_copy(_a, 1, 300)}, want {string_copy(_b, 1, 300)}");
    };
    static near = function(_name, _got, _want, _off = 0.001) { return check(_name, is_numeric(_got) && abs(_got - _want) <= _off, $"got {_got}, want {_want}"); };
    static say = function(_text) { array_push(info, _text); };
    static failed = function()
    {
        var _n = 0;
        for (var _i = 0; _i < array_length(list); _i++) if (!list[_i].pass) _n++;
        return _n;
    };
    static now_name = function() { return (index >= 0 && index < array_length(steps)) ? steps[index].name : ""; };
    static add = function(_name, _run, _until = undefined, _seconds = 20) { array_push(steps, { name: _name, seconds: _seconds, run: _run, until: _until }); };

    /// A callback that keeps its results under a name, and notes a call that comes inside the request itself
    static answer = function(_name)
    {
        answers[$ _name] = [];
        var _t = self;
        return method({ t: _t, n: _name }, function(_result)
        {
            if (t.in_call) t.check($"{n}: not called inside the request itself", false);
            array_push(t.answers[$ n], _result);
        });
    };
    static answered = function(_name) { return is_undefined(answers[$ _name]) ? 0 : array_length(answers[$ _name]); };
    static first = function(_name) { return (answered(_name) > 0) ? answers[$ _name][0] : { success: false, error: -999, message: "no answer", operation: "", pretend: false }; };
    /// Every request made since the last forget() has its answer
    static all_answered = function()
    {
        var _keys = struct_get_names(answers);
        for (var _i = 0; _i < array_length(_keys); _i++) if (array_length(answers[$ _keys[_i]]) == 0) return false;
        return true;
    };
    static forget = function() { answers = {}; };
    /// One answer, with this error and the common fields
    static one = function(_name, _error)
    {
        var _r = first(_name);
        check($"{_name}: exactly one answer", answered(_name) == 1, answered(_name));
        check($"{_name}: the common fields", struct_exists(_r, "success") && struct_exists(_r, "message") && struct_exists(_r, "operation") && struct_exists(_r, "pretend")
            && _r.success == (_r.error == HealthError.Ok));
        return check($"{_name}: {health_error_name(_error)}", _r.error == _error, $"{health_error_name(_r.error)} {_r.message}");
    };
    static good = function(_name)
    {
        var _r = first(_name);
        return check($"{_name}: one good answer", answered(_name) == 1 && _r.success, $"{answered(_name)} {health_error_name(_r.error)} {_r.message}");
    };

    static step = function()
    {
        if (index >= 0 && index < array_length(steps))
        {
            var _s = steps[index];
            if (!is_undefined(_s.until) && !_s.until())
            {
                if (current_time < limit) return false;
                check(_s.name + ": in time", false, $"waited {_s.seconds} s");
            }
        }
        index++;
        if (index >= array_length(steps)) return true;
        limit = current_time + steps[index].seconds * 1000;
        in_call = true;
        steps[index].run();
        in_call = false;
        return false;
    };

    // -------------------------------------------------------------------------------------------------------- [any]
    static names_and_times = function()
    {
        equal("[any] version", health_get_version(), "1.0.0");
        equal("[any] kind names", health_kind_name(0) + health_kind_name(6) + health_kind_name(7) + health_kind_name("x"), "stepssleepunknownunknown");
        equal("[any] units", health_kind_unit(HealthKind.Distance) + health_kind_unit(HealthKind.HeartRate) + health_kind_unit(-1), "mbpm");
        equal("[any] error names", health_error_name(HealthError.NeedsUpdate) + health_error_name(5), "NeedsUpdateerror 5");
        equal("[any] workout names", health_workout_name(HealthWorkout.Skating) + health_workout_name(20), "skatingunknown");
        equal("[any] sleep names", health_sleep_name(HealthSleep.Rem) + health_sleep_name(-1), "REM sleepunknown");
        equal("[any] access names", health_access_name(HealthAccess.Unknown), "answered (hidden)");

        near("[any] datetime to Unix seconds", health_time_from_date(25569 + 1781100000 / 86400), 1781100000);
        near("[any] and back", health_time_from_date(health_time_to_date(1781100123.456)), 1781100123.456);
        var _tz = date_get_timezone();
        date_set_timezone(timezone_local);
        var _bad = "";
        var _t = fixed - 800 * 86400;
        for (var _i = 0; _i < 1600; _i += 7) // more than four years, summer time included
        {
            var _x = _t + _i * 86400 + (_i * 3767) % 86400;
            var _a = health_day_start(0, _x);
            var _d = health_time_to_date(_a + 0.002);
            if (date_get_hour(_d) != 0 || date_get_minute(_d) != 0 || date_get_second(_d) != 0) _bad += $" midnight {_x}";
            if (_a > _x || _x - _a >= 90000) _bad += $" range {_x}";
            var _next = health_day_start(-1, _x);
            if (_next - _a < 82800 || _next - _a > 90000 || health_day_start(1, _next) != _a) _bad += $" next {_x}";
            if (__health_day_number(_next) != __health_day_number(_a) + 1) _bad += $" number {_x}";
            var _h = __health_hour_start(_x);
            if (_h > _x || _x - _h >= 3600 || date_get_minute(health_time_to_date(_h + 0.002)) != 0) _bad += $" hour {_x}";
        }
        date_set_timezone(_tz);
        check("[any] days and hours over four years", _bad == "", string_copy(_bad, 1, 200));
        equal("[any] day number", __health_day_number(fixed), 20614);
        equal("[any] three days ago", round((health_day_start(0, fixed) - health_day_start(3, fixed)) / 86400), 3);
        health_day_start(0);
        equal("[any] the time zone setting is put back", date_get_timezone(), _tz);

        var _b = __health_buckets(HealthKind.Steps, fixed - 7200, fixed, HealthPer.Hour);
        equal("[any] two hours are two buckets", array_length(_b), 2);
        _b = __health_buckets(HealthKind.Sleep, health_day_start(1, fixed), fixed, HealthPer.Day);
        equal("[any] a night starts at 18:00 the evening before", (_b[1].from - health_day_start(0, fixed)) / 3600, -6);
        check("[any] too many buckets", is_undefined(__health_buckets(HealthKind.Steps, 0, fixed, HealthPer.Day)));
    };

    static facts = function()
    {
        var _i = health_get_info();
        say($"info: source {_i.source}, status {_i.status}, reason \"{_i.reason}\", platform {_i.platform} {_i.os_version}, kinds {_i.kinds}, write {_i.write_workouts}, pedometer {_i.pedometer}, simulator {_i.simulator}, history {_i.history}");
        check("[any] info has its fields", is_string(_i.source) && is_string(_i.reason) && is_array(_i.kinds) && _i.extension_version == HEALTH_VERSION);
        equal("[any] is_available goes with the status", health_is_available(), _i.status == HealthStatus.Available);
        check("[any] a reason when not available, none when available", (_i.reason == "") == (_i.status == HealthStatus.Available), _i.reason);
        // the demo has everything ticked; that also shows that the options can be read here
        equal("[any] the ticked kinds are known", array_length(_i.kinds), 7);
        check("[any] writing and the step counter are ticked", _i.write_workouts && _i.pedometer);
        check("[any] the options can be read", __health_build().known);
        if (!native)
        {
            equal("[none] no source", _i.source, "none");
            check("[none] nothing to open", !health_open_settings());
        }
        else equal("[native] source", _i.source, (os_type == os_ios) ? "healthkit" : "health_connect");
    };

    static wrong_arguments = function()
    {
        forget();
        var _n = health_time_now();
        health_get_totals(9, 0, 1, HealthPer.All, answer("[any] unknown kind"));
        health_get_totals(HealthKind.Steps, 10, 10, HealthPer.All, answer("[any] an empty time"));
        health_get_totals(HealthKind.Steps, NaN, 10, HealthPer.All, answer("[any] NaN as a time"));
        health_get_totals(HealthKind.Steps, "a", 10, HealthPer.All, answer("[any] a text as a time"));
        health_get_totals(HealthKind.Steps, 0, 10, 3, answer("[any] unknown per"));
        health_get_totals(HealthKind.Steps, 0, _n, HealthPer.Hour, answer("[any] too many hours"));
        health_get_days(HealthKind.Steps, 0, answer("[any] no days"));
        health_get_days(HealthKind.Steps, 1001, answer("[any] 1001 days"));
        health_get_samples(HealthKind.Steps, 0, _n, answer("[any] limit 0"), { limit: 0 });
        health_get_samples(HealthKind.Steps, 0, _n, answer("[any] limit 5001"), { limit: 5001 });
        health_get_samples(HealthKind.Steps, 0, _n, answer("[any] options as a text"), "x");
        health_request_permission("steps", false, answer("[any] kinds as a text"));
        health_request_permission([], false, answer("[any] nothing to ask for"));
        health_request_permission([1.5], false, answer("[any] half a kind"));
        health_get_changes([], "", answer("[any] changes of nothing"));
        health_get_changes([HealthKind.Steps], 5, answer("[any] a number as a token"));
        health_workout_write(undefined, answer("[any] no workout"));
        health_workout_write({ from: _n, to: _n - 5 }, answer("[any] a workout backwards"));
        health_workout_write({ from: _n - 90000, to: _n }, answer("[any] a workout of 25 hours"));
        health_workout_write({ from: _n, to: _n + 600 }, answer("[any] a workout in the future"));
        health_workout_write({ from: _n - 60, to: _n, energy: -1 }, answer("[any] negative energy"));
        health_workout_write({ from: _n - 60, to: _n, workout: 99 }, answer("[any] unknown workout"));
        health_workout_write({ from: _n - 60, to: _n, title: 5 }, answer("[any] a number as a title"));
        var _e = health_workout_delete("", answer("[any] delete without a uid"));
        equal("[any] the error is also returned", _e, HealthError.InvalidArgument);
        equal("[any] and kept as the last error", health_get_last_error(), HealthError.InvalidArgument);
        var _threw = false;
        try { health_get_today(HealthKind.Steps, 5.5); } catch (_x) { _threw = true; }
        check("[any] no callback: an exception for the developer", _threw);
        global.gh_named = undefined;
        health_get_today(-1, health_test_named);
        _threw = false;
        try { health_pretend_add(0, 5); } catch (_x) { _threw = true; }
        check("[any] pretend functions need health_pretend_start", _threw);
    };
    static wrong_arguments_end = function()
    {
        var _keys = struct_get_names(answers);
        array_sort(_keys, true);
        for (var _i = 0; _i < array_length(_keys); _i++) one(_keys[_i], HealthError.InvalidArgument);
        check("[any] a script function as the callback", is_struct(global.gh_named) && global.gh_named.error == HealthError.InvalidArgument);
    };

    static nothing_here = function()
    {
        forget();
        var _n = health_time_now();
        health_get_today(HealthKind.Steps, answer("[none] today"));
        health_get_totals(HealthKind.Sleep, 0, _n, HealthPer.All, answer("[none] totals"));
        health_get_samples(HealthKind.HeartRate, 0, _n, answer("[none] samples"));
        health_get_changes([0, 1], "", answer("[none] changes"));
        health_request_permission([0], true, answer("[none] request"));
        health_get_permission([0], false, answer("[none] get permission"));
        health_workout_write({ from: _n - 60, to: _n }, answer("[none] write"));
        health_workout_delete("x", answer("[none] delete"));
        health_pedometer_today(answer("[none] step counter"));
    };
    static nothing_here_end = function()
    {
        var _keys = struct_get_names(answers);
        array_sort(_keys, true);
        for (var _i = 0; _i < array_length(_keys); _i++) one(_keys[_i], HealthError.Unsupported);
        check("[none] the reason points to the pretend source", string_pos("health_pretend_start", first("[none] today").message) > 0);
    };

    // ---------------------------------------------------------------------------------------------------- [pretend]
    static start = function(_more = {})
    {
        var _o = { kinds: everything, write: true, now: fixed, hide_refusals: false, seed: 7 };
        var _names = struct_get_names(_more);
        for (var _i = 0; _i < array_length(_names); _i++) _o[$ _names[_i]] = _more[$ _names[_i]];
        forget();
        health_pretend_start(_o);
    };

    add("names and times", function() { names_and_times(); });
    add("facts", function() { facts(); });
    add("wrong arguments", function() { wrong_arguments(); }, function() { return all_answered(); });
    add("wrong arguments, answers", function() { wrong_arguments_end(); });
    if (!native)
    {
        add("no source", function() { nothing_here(); }, function() { return all_answered(); });
        add("no source, answers", function() { nothing_here_end(); });
    }

    add("permission: before", function()
    {
        start();
        check("[pretend] on", health_pretend_is_on() && health_is_available());
        equal("[pretend] source", health_get_info().source, "pretend");
        near("[pretend] fixed clock", health_time_now(), fixed);
        health_get_today(HealthKind.Steps, answer("[pretend] reading before asking"));
        health_get_changes([0], "", answer("[pretend] changes before asking"));
        health_workout_write({ from: fixed - 60, to: fixed }, answer("[pretend] writing before asking"));
        health_get_permission(everything, true, answer("[pretend] access before asking"));
    }, function() { return all_answered(); });
    add("permission: ask", function()
    {
        one("[pretend] reading before asking", HealthError.NotAsked);
        one("[pretend] changes before asking", HealthError.NotAsked);
        one("[pretend] writing before asking", HealthError.NotAsked);
        good("[pretend] access before asking");
        var _r = first("[pretend] access before asking");
        equal("[pretend] nothing asked yet", _r.read, array_create(7, HealthAccess.NotAsked));
        check("[pretend] not granted, no screen", !_r.granted && !_r.asked_now && _r.pretend && _r.write == HealthAccess.NotAsked);
        forget();
        health_request_permission([0, 1, 0], false, answer("[pretend] ask for steps and distance"));
        health_request_permission([2], false, answer("[pretend] a second question meanwhile"));
    }, function() { return all_answered(); });
    add("permission: again", function()
    {
        one("[pretend] a second question meanwhile", HealthError.Busy);
        good("[pretend] ask for steps and distance");
        var _r = first("[pretend] ask for steps and distance");
        equal("[pretend] these two are granted", _r.read, [2, 2, 0, 0, 0, 0, 0]);
        check("[pretend] granted, the screen was shown", _r.granted && _r.asked_now && !_r.unknown);
        forget();
        health_request_permission([0], false, answer("[pretend] ask again"));
    }, function() { return all_answered(); });
    add("permission: refusals", function()
    {
        check("[pretend] asked again: no screen", first("[pretend] ask again").granted && !first("[pretend] ask again").asked_now);
        start({ answers: [0], answer_write: false });
        health_request_permission(everything, true, answer("[pretend] only steps allowed"));
    }, function() { return all_answered(); });
    add("permission: refused reads", function()
    {
        var _r = first("[pretend] only steps allowed");
        equal("[pretend] the others are refused", _r.read, [2, 1, 1, 1, 1, 1, 1]);
        check("[pretend] refusals: not granted", !_r.granted && _r.write == HealthAccess.Refused);
        health_get_today(HealthKind.Distance, answer("[pretend] read a refused kind"));
        health_workout_write({ from: fixed - 60, to: fixed }, answer("[pretend] write when refused"));
        health_pretend_set_access(HealthKind.Distance, true);
        health_get_today(HealthKind.Distance, answer("[pretend] allowed later in the settings"));
    }, function() { return all_answered(); });
    add("permission: hidden", function()
    {
        one("[pretend] write when refused", HealthError.Refused);
        good("[pretend] allowed later in the settings");
        start({ answers: [0], hide_refusals: true });
        health_request_permission([0, 5], false, answer("[pretend] hidden refusal"));
    }, function() { return all_answered(); });
    add("permission: hidden reads", function()
    {
        var _r = first("[pretend] hidden refusal");
        check("[pretend] hidden: unknown, not granted", _r.unknown && !_r.granted && _r.read[0] == HealthAccess.Unknown && _r.read[5] == HealthAccess.Unknown);
        health_get_today(HealthKind.HeartRate, answer("[pretend] a hidden refusal looks empty"));
        health_get_today(HealthKind.Steps, answer("[pretend] an allowed kind"));
        health_get_samples(HealthKind.HeartRate, fixed - 9000, fixed, answer("[pretend] samples of a hidden refusal"));
    }, function() { return all_answered(); });
    add("other states", function()
    {
        good("[pretend] a hidden refusal looks empty");
        var _r = first("[pretend] a hidden refusal looks empty");
        check("[pretend] maybe_refused tells it", _r.maybe_refused && !_r.has_data && _r.total == 0);
        check("[pretend] and not where there is data", !first("[pretend] an allowed kind").maybe_refused && first("[pretend] an allowed kind").total > 0);
        check("[pretend] samples too", first("[pretend] samples of a hidden refusal").maybe_refused);
        start({ status: HealthStatus.NeedsUpdate });
        check("[pretend] needs an update", !health_is_available() && health_get_info().reason != "");
        health_get_today(HealthKind.Steps, answer("[pretend] needs an update"));
    }, function() { return all_answered(); });
    add("other states 2", function()
    {
        one("[pretend] needs an update", HealthError.NeedsUpdate);
        health_pretend_set_status(HealthStatus.Unsupported);
        health_get_today(HealthKind.Steps, answer("[pretend] unsupported"));
    }, function() { return all_answered(); });
    add("kinds not in the build", function()
    {
        one("[pretend] unsupported", HealthError.Unsupported);
        start({ kinds: [0], write: false });
        equal("[pretend] one kind in the build", health_get_info().kinds, [0]);
        health_get_today(HealthKind.Sleep, answer("[pretend] a kind that is not ticked"));
        health_request_permission([0, 6], false, answer("[pretend] ask for a kind that is not ticked"));
        health_request_permission([0], true, answer("[pretend] ask to write when not ticked"));
        health_workout_write({ from: fixed - 60, to: fixed }, answer("[pretend] write when not ticked"));
        health_get_permission([0], false, answer("[pretend] access of a small build"));
    }, function() { return all_answered(); });
    add("reading: permission", function()
    {
        one("[pretend] a kind that is not ticked", HealthError.NotInBuild);
        one("[pretend] ask for a kind that is not ticked", HealthError.NotInBuild);
        one("[pretend] ask to write when not ticked", HealthError.NotInBuild);
        one("[pretend] write when not ticked", HealthError.NotInBuild);
        equal("[pretend] access: not in this build", first("[pretend] access of a small build").read, [0, -1, -1, -1, -1, -1, -1]);
        start();
        health_request_permission(everything, true, answer("[pretend] ask for everything"));
    }, function() { return all_answered(); });

    // sums: whole, per hour, per day and the single entries must agree
    add("reading: sums", function()
    {
        check("[pretend] everything granted", first("[pretend] ask for everything").granted);
        forget();
        var _from = health_day_start(9, fixed);
        for (var _k = 0; _k < 7; _k++)
        {
            health_get_totals(_k, _from, fixed, HealthPer.All, answer($"all{_k}"));
            health_get_totals(_k, _from, fixed, HealthPer.Hour, answer($"hour{_k}"));
            health_get_days(_k, 10, answer($"day{_k}"));
            health_get_samples(_k, _from, fixed, answer($"samples{_k}"), { limit: 5000 });
        }
    }, function() { return all_answered(); });
    add("reading: sums, answers", function()
    {
        for (var _k = 0; _k < 7; _k++)
        {
            var _n = health_kind_name(_k);
            var _all = first($"all{_k}");
            var _hour = first($"hour{_k}");
            var _day = first($"day{_k}");
            var _s = first($"samples{_k}");
            if (!check($"[pretend] {_n}: four good answers", _all.success && _hour.success && _day.success && _s.success, $"{_all.message}{_hour.message}{_day.message}{_s.message}")) continue;
            check($"[pretend] {_n}: has data", _all.has_data && _all.total > 0, _all.total);
            check($"[pretend] {_n}: buckets", array_length(_all.totals) == 1 && array_length(_hour.totals) == 9 * 24 + 15 && array_length(_day.totals) == 10, $"{array_length(_hour.totals)} {array_length(_day.totals)}");
            var _sum = 0;
            var _order = true;
            for (var _i = 0; _i < array_length(_s.samples); _i++)
            {
                var _v = _s.samples[_i];
                _sum += _v.value;
                if (_v.kind != _k || _v.uid == "" || _v.to < _v.from || _v.to > fixed || (_i > 0 && _v.from < _s.samples[_i - 1].from)) _order = false;
            }
            check($"[pretend] {_n}: samples in order, none in the future", _order);
            if (_k == HealthKind.HeartRate)
            {
                near("[pretend] heart rate: the average of the samples", _all.total, _sum / array_length(_s.samples), 0.01);
                check("[pretend] heart rate: lowest and highest", _all.totals[0].lowest >= 40 && _all.totals[0].highest <= 160 && _all.totals[0].lowest < _all.total && _all.total < _all.totals[0].highest);
            }
            else if (_k == HealthKind.Sleep)
            {
                check("[pretend] sleep: 5 to 9 hours a night", _day.totals[9].value > 300 && _day.totals[9].value < 540, _day.totals[9].value);
                check("[pretend] sleep: less than all samples (in bed and awake don't count)", _all.total < _sum);
            }
            else
            {
                near($"[pretend] {_n}: per hour adds up", _hour.total, _all.total, 0.01);
                near($"[pretend] {_n}: per day adds up", _day.total, _all.total, 0.01);
                near($"[pretend] {_n}: the samples add up", _sum, _all.total, 0.01);
            }
        }
        var _w = first("samples4").samples;
        check("[pretend] workouts have a type and energy", array_length(_w) >= 3 && _w[0].workout >= 2 && _w[0].energy > 0 && _w[0].title != "", array_length(_w));
        forget();
        health_get_days(0, 10, answer("[pretend] with typed steps"));
        health_get_days(0, 10, answer("[pretend] without typed steps"), true);
        health_get_samples(0, health_day_start(9, fixed), fixed, answer("[pretend] samples without typed ones"), { ignore_typed: true, limit: 5000 });
        health_get_samples(0, health_day_start(9, fixed), fixed, answer("[pretend] the newest three"), { newest_first: true, limit: 3 });
        health_get_samples(0, fixed + 10, fixed + 20, answer("[pretend] the future"));
    }, function() { return all_answered(); });
    add("reading: typed", function()
    {
        var _a = first("[pretend] with typed steps");
        var _b = first("[pretend] without typed steps");
        check("[pretend] typed steps are left out", _a.total - _b.total >= 1000, _a.total - _b.total);
        var _l = first("[pretend] samples without typed ones").samples;
        check("[pretend] no typed sample left", array_length(_l) > 0 && !array_any(_l, function(_v) { return _v.typed; }));
        var _c = first("[pretend] the newest three");
        check("[pretend] three, newest first, and more", array_length(_c.samples) == 3 && _c.more && _c.samples[0].from > _c.samples[2].from);
        check("[pretend] the future is empty", first("[pretend] the future").success && array_length(first("[pretend] the future").samples) == 0);
        health_get_today(0, answer("[pretend] today at 15:00"));
        health_pretend_skip_time(4 * 3600);
        health_get_today(0, answer("[pretend] today at 19:00"));
        health_pretend_add(HealthKind.Steps, 500);
        health_get_today(0, answer("[pretend] after 500 more steps"));
        health_pedometer_today(answer("[pretend] step counter"));
    }, function() { return all_answered(); });
    add("changes: start", function()
    {
        // all four run together: the clock and the 500 steps were there before any of them was answered
        near("[pretend] 500 steps more", first("[pretend] after 500 more steps").total, first("[pretend] today at 19:00").total, 0.01);
        good("[pretend] step counter");
        var _p = first("[pretend] step counter");
        near("[pretend] step counter: the same steps", _p.steps, first("[pretend] after 500 more steps").total, 0.01);
        check("[pretend] step counter: the whole day", _p.whole_day && _p.since == health_day_start(0));
        forget();
        health_get_changes([0, 4], "", answer("[pretend] first look"));
    }, function() { return all_answered(); });
    add("changes: something new", function()
    {
        good("[pretend] first look");
        var _r = first("[pretend] first look");
        token = _r.token;
        check("[pretend] first look: only a token", token != "" && array_length(_r.added) == 0 && !_r.expired);
        uid = health_pretend_add(HealthKind.Steps, 123, undefined, undefined, true);
        health_pretend_add(HealthKind.HeartRate, 70);
        health_get_changes([0, 4], token, answer("[pretend] one typed entry"));
        health_get_changes([4, 0], token, answer("[pretend] a token of other kinds"));
        health_get_changes([0, 4], "p:nonsense", answer("[pretend] a broken token"));
    }, function() { return all_answered(); });
    add("changes: removed", function()
    {
        good("[pretend] one typed entry");
        var _r = first("[pretend] one typed entry");
        check("[pretend] the new entry comes", array_length(_r.added) == 1 && _r.added[0].uid == uid && _r.added[0].value == 123 && _r.added[0].typed && _r.added[0].kind == HealthKind.Steps, json_stringify(_r.added));
        one("[pretend] a token of other kinds", HealthError.InvalidArgument);
        one("[pretend] a broken token", HealthError.InvalidArgument);
        token = _r.token;
        check("[pretend] remove it", health_pretend_remove(uid) && !health_pretend_remove(uid) && !health_pretend_remove("nothing"));
        health_get_changes([0, 4], token, answer("[pretend] a removed entry"));
    }, function() { return all_answered(); });
    add("changes: a day later", function()
    {
        var _r = first("[pretend] a removed entry");
        check("[pretend] the removed uid comes", array_length(_r.removed) == 1 && _r.removed[0] == uid && array_length(_r.added) == 0);
        token = _r.token;
        health_pretend_skip_time(86400);
        health_get_changes([0, 4], token, answer("[pretend] a day later"));
    }, function() { return all_answered(); });
    add("changes: too old", function()
    {
        var _r = first("[pretend] a day later");
        check("[pretend] a day brings many steps", array_length(_r.added) > 10, array_length(_r.added));
        health_pretend_skip_time(31 * 86400);
        health_get_changes([0, 4], _r.token, answer("[pretend] a month later"));
    }, function() { return all_answered(); });
    add("writing", function()
    {
        var _r = first("[pretend] a month later");
        check("[pretend] an old token expires, with a new one", _r.success && _r.expired && _r.token != "" && array_length(_r.added) == 0);
        forget();
        var _n = health_time_now();
        health_get_totals(HealthKind.ActiveEnergy, _n - 1200, _n, HealthPer.All, answer("energy before"));
        health_workout_write({ workout: HealthWorkout.Dancing, from: _n - 1200, to: _n, energy: 90, distance: 500, title: "Dance floor 1" }, answer("[pretend] write a workout"));
    }, function() { return all_answered(); });
    add("writing: read back", function()
    {
        good("[pretend] write a workout");
        var _r = first("[pretend] write a workout");
        uid = _r.uid;
        check("[pretend] uid, energy and distance saved", uid != "" && _r.saved_energy && _r.saved_distance);
        var _n = health_time_now();
        health_get_samples(HealthKind.Workouts, _n - 1300, _n, answer("[pretend] read it back"));
        health_get_totals(HealthKind.ActiveEnergy, _n - 1200, _n, HealthPer.All, answer("energy after"));
        health_workout_delete("pretend-1-4-0", answer("[pretend] delete another app's workout"));
    }, function() { return all_answered(); });
    add("writing: delete", function()
    {
        var _l = array_filter(first("[pretend] read it back").samples, function(_v) { return _v.mine; });
        check("[pretend] the workout is there", array_length(_l) == 1 && _l[0].uid == uid && _l[0].workout == HealthWorkout.Dancing && _l[0].title == "Dance floor 1" && _l[0].energy == 90 && _l[0].value == 20);
        near("[pretend] its energy counts", first("energy after").total - first("energy before").total, 90, 0.01);
        one("[pretend] delete another app's workout", HealthError.NotFound);
        health_workout_delete(uid, answer("[pretend] delete it"));
    }, function() { return all_answered(); });
    add("writing: gone", function()
    {
        good("[pretend] delete it");
        var _n = health_time_now();
        health_get_samples(HealthKind.Workouts, _n - 1300, _n, answer("[pretend] after deleting"));
        health_get_totals(HealthKind.ActiveEnergy, _n - 1200, _n, HealthPer.All, answer("energy at the end"));
        health_workout_delete(uid, answer("[pretend] delete it again"));
    }, function() { return all_answered(); });
    add("many at once", function()
    {
        check("[pretend] the workout is gone", !array_any(first("[pretend] after deleting").samples, function(_v) { return _v.mine; }));
        near("[pretend] its energy too", first("energy at the end").total, first("energy before").total, 0.01);
        one("[pretend] delete it again", HealthError.NotFound);
        forget();
        for (var _i = 0; _i < 32; _i++) health_get_today(HealthKind.Steps, answer($"many{_i}"));
        health_get_today(HealthKind.Steps, answer("[pretend] the 33rd request"));
    }, function() { return all_answered(); });
    add("cancel", function()
    {
        one("[pretend] the 33rd request", HealthError.Busy);
        var _good = 0;
        for (var _i = 0; _i < 32; _i++) if (answered($"many{_i}") == 1 && first($"many{_i}").success) _good++;
        equal("[pretend] 32 at once", _good, 32);
        forget();
        health_get_today(HealthKind.Steps, answer("[pretend] cancelled"));
        equal("[pretend] cancel_all", health_cancel_all(), 1);
        health_request_permission([0], false, answer("[pretend] stopped while asking"));
        health_pretend_stop();
        check("[pretend] off", !health_pretend_is_on());
        limit = current_time + 20000;
        token = string(current_time + 500); // time for answers that must not come
    }, function() { return all_answered() && current_time > real(token); });

    // the same made-up days on every platform
    add("the same days: ask", function()
    {
        one("[pretend] cancelled", HealthError.Cancelled);
        one("[pretend] stopped while asking", HealthError.Cancelled);
        start({ seed: 1, delay: 1 });
        health_request_permission(everything, false, answer("again"));
    }, function() { return all_answered(); });
    add("the same days: read", function()
    {
        check("[pretend] asking works again after a stop", first("again").granted);
        forget();
        for (var _k = 0; _k < 7; _k++) health_get_days(_k, 30, answer($"sum{_k}"));
    }, function() { return all_answered(); });
    add("the same days: checksum", function()
    {
        var _h = 0;
        var _text = "";
        for (var _k = 0; _k < 7; _k++)
        {
            var _t = first($"sum{_k}").totals;
            for (var _i = 0; _i < array_length(_t); _i++) _h = (_h * 31 + round(_t[_i].value * 10)) % 1000000007;
            _text += string(round(first($"sum{_k}").total)) + " ";
        }
        say($"30 made-up days: {_text}checksum {_h}");
        equal("[pretend] 30 days are the same on every platform", _h, HEALTH_TEST_SUM);
        start({ seed: 2, delay: 1 });
        health_request_permission([0], false, answer("other seed"));
    }, function() { return all_answered(); });
    add("another seed", function() { health_get_days(0, 30, answer("other days")); }, function() { return all_answered(); });
    add("another seed: check", function()
    {
        check("[pretend] another seed gives other days", first("other days").total > 100000 && first("other days").total < 350000, first("other days").total);
        health_pretend_stop();
    });

    // ------------------------------------------------------------------------------------------- [native] and [store]
    if (native) add("native: before asking", function()
    {
        forget();
        store = health_get_info().simulator && health_is_available();
        if (!health_is_available()) { say("no health store here: " + health_get_info().reason); return; }
        health_get_permission(everything, true, answer("[native] access"));
    }, function() { return all_answered(); });
    if (native) add("native: access", function()
    {
        if (!health_is_available()) return;
        good("[native] access");
        var _r = first("[native] access");
        say($"access: read {_r.read}, write {_r.write}");
        check("[native] every kind has an answer", !array_contains(_r.read, HealthAccess.NotInBuild) && _r.write != HealthAccess.NotInBuild);
        if (_r.read[0] == HealthAccess.NotAsked)
        {
            health_get_today(HealthKind.Steps, answer("[native] reading before asking"));
            health_get_samples(HealthKind.HeartRate, health_day_start(1), health_time_now(), answer("[native] samples before asking"));
            health_get_changes([0, 6], "", answer("[native] changes before asking"));
        }
        if (_r.write == HealthAccess.NotAsked) health_workout_write({ from: health_time_now() - 60, to: health_time_now() }, answer("[native] writing before asking"));
    }, function() { return all_answered(); });
    if (native) add("store: ask", function()
    {
        if (!health_is_available()) return;
        var _keys = ["[native] reading before asking", "[native] samples before asking", "[native] changes before asking", "[native] writing before asking"];
        for (var _i = 0; _i < 4; _i++) if (answered(_keys[_i]) > 0) one(_keys[_i], HealthError.NotAsked);
        if (!store) { say("a real phone: the store is not read by the self-test"); return; }
        forget();
        say("waiting for the permission screen");
        health_request_permission(everything, true, answer("[store] permission"));
    }, function() { return all_answered(); }, 90);
    if (native) add("store: write", function()
    {
        if (!store) return;
        var _r = first("[store] permission");
        check("[store] the permission screen ended", _r.success, $"{_r.message}");
        say($"store: read {_r[$ "read"]}, write {_r[$ "write"]}");
        store = _r.success && _r.write == HealthAccess.Granted && (_r.granted || _r.unknown);
        if (!check("[store] everything allowed", store)) { health_cancel_all(); return; }
        health_get_changes(everything, "", answer("[store] first look"));
    }, function() { return all_answered(); });
    if (native) add("store: write a workout", function()
    {
        if (!store) return;
        good("[store] first look");
        token = first("[store] first look").token;
        check("[store] first look: only a token", token != "" && array_length(first("[store] first look").added) == 0);
        var _n = health_time_now();
        health_get_totals(HealthKind.ActiveEnergy, _n - 7200, _n, HealthPer.All, answer("energy before"));
        health_get_totals(HealthKind.Distance, _n - 7200, _n, HealthPer.All, answer("distance before"));
    }, function() { return all_answered(); });
    if (native) add("store: write it", function()
    {
        if (!store) return;
        var _n = health_time_now();
        health_workout_write({ workout: HealthWorkout.Boxing, from: _n - 1800, to: _n - 600, energy: 120, distance: 800, title: "Self-test" }, answer("[store] write a workout"));
    }, function() { return all_answered(); });
    if (native) add("store: read back", function()
    {
        if (!store) return;
        good("[store] write a workout");
        var _r = first("[store] write a workout");
        uid = _r[$ "uid"] ?? "";
        check("[store] energy and distance saved", uid != "" && _r.saved_energy && _r.saved_distance);
        var _n = health_time_now();
        health_get_samples(HealthKind.Workouts, _n - 7200, _n, answer("[store] workouts"));
        health_get_totals(HealthKind.ActiveEnergy, _n - 7200, _n, HealthPer.All, answer("energy after"));
        health_get_totals(HealthKind.Distance, _n - 7200, _n, HealthPer.All, answer("distance after"));
        health_get_changes(everything, token, answer("[store] changes after writing"));
        health_get_days(HealthKind.Workouts, 1, answer("[store] workout minutes today"));
    }, function() { return all_answered(); });
    if (native) add("store: delete", function()
    {
        if (!store) return;
        good("[store] workouts");
        var _l = array_filter(first("[store] workouts").samples, function(_v) { return _v.mine; });
        check("[store] the workout is there", array_length(_l) >= 1 && _l[array_length(_l) - 1].uid == uid && _l[array_length(_l) - 1].workout == HealthWorkout.Boxing
            && _l[array_length(_l) - 1].title == "Self-test" && abs(_l[array_length(_l) - 1].value - 20) < 0.01, array_length(_l));
        near("[store] its energy counts", first("energy after").total - first("energy before").total, 120, 0.5);
        near("[store] its distance counts", first("distance after").total - first("distance before").total, 800, 0.5);
        var _c = first("[store] changes after writing");
        good("[store] changes after writing");
        check("[store] changes: workout, energy and distance", array_length(_c.added) == 3, array_length(_c.added));
        token = _c.token;
        check("[store] at least 20 minutes today (when it is later than 0:30)", first("[store] workout minutes today").total >= 19.9 || health_time_now() - health_day_start(0) < 1900, first("[store] workout minutes today").total);
        health_workout_delete(uid, answer("[store] delete it"));
    }, function() { return all_answered(); });
    if (native) add("store: gone", function()
    {
        if (!store) return;
        good("[store] delete it");
        var _n = health_time_now();
        health_get_changes(everything, token, answer("[store] changes after deleting"));
        health_get_totals(HealthKind.ActiveEnergy, _n - 7200, _n, HealthPer.All, answer("energy at the end"));
        health_workout_delete((os_type == os_ios) ? "00000000-0000-0000-0000-000000000001" : "00000000-0000-0000-0000-000000000001", answer("[store] delete what is not there"));
        // what tools/test_seed put in: a week of steps, floors, heart rate and sleep, with steps typed in by hand
        for (var _k = 0; _k < 7; _k++)
        {
            health_get_days(_k, 7, answer($"[store] a week of {health_kind_name(_k)}"));
            health_get_totals(_k, health_day_start(2), _n, HealthPer.Hour, answer($"[store] hours of {health_kind_name(_k)}"));
            health_get_totals(_k, health_day_start(2), _n, HealthPer.All, answer($"[store] sum of {health_kind_name(_k)}"));
        }
    }, function() { return all_answered(); });
    if (native) add("store: seeded days", function()
    {
        if (!store) return;
        var _c = first("[store] changes after deleting");
        good("[store] changes after deleting");
        check("[store] changes: the removed uid", array_contains(_c.removed, uid) && array_length(_c.removed) == 3, array_length(_c.removed));
        near("[store] its energy is gone", first("energy at the end").total, first("energy before").total, 0.5);
        one("[store] delete what is not there", HealthError.NotFound);
        for (var _k = 0; _k < 7; _k++)
        {
            var _n = health_kind_name(_k);
            good($"[store] a week of {_n}");
            good($"[store] hours of {_n}");
            good($"[store] sum of {_n}");
            if (_k != HealthKind.HeartRate) near($"[store] {_n}: hours add up to the whole", first($"[store] hours of {_n}").total, first($"[store] sum of {_n}").total, 1.5);
        }
        forget();
        health_get_samples(HealthKind.Steps, health_day_start(7), health_time_now(), answer("typed?"), { limit: 5000 });
    }, function() { return all_answered(); });
    if (native) add("store: seed", function()
    {
        if (!store) return;
        var _s = first("typed?").samples;
        if (!array_any(_s, function(_v) { return _v.typed && _v.value == 1111; })) { say("no seeded days (tools/test_seed): their checks are skipped"); return; }
        // the seed (tools/test_seed): on each of the last 3 full days 8 x 500 steps from 9:00 on, 1111 typed steps at 20:00, 3 floors at 12:00,
        // 60/70/80 bpm at 10:00, 10:10 and 10:20, and a night from 23:00 to 7:00 (light, deep, 30 minutes awake, REM)
        health_get_totals(0, health_day_start(1), health_day_start(0), HealthPer.Day, answer("seed steps"));
        health_get_totals(0, health_day_start(1), health_day_start(0), HealthPer.Day, answer("seed steps, typed left out"), true);
        health_get_totals(0, health_day_start(1), health_day_start(0), HealthPer.Hour, answer("seed hours, typed left out"), true);
        health_get_totals(2, health_day_start(1), health_day_start(0), HealthPer.Day, answer("seed floors"));
        health_get_totals(5, health_day_start(1), health_day_start(0), HealthPer.Day, answer("seed heart"));
        health_get_totals(6, health_day_start(1), health_day_start(0), HealthPer.Day, answer("seed sleep"));
        health_get_samples(5, health_day_start(1), health_day_start(0), answer("seed heart samples"), { newest_first: true, limit: 2 });
        health_get_samples(0, health_day_start(1), health_day_start(0), answer("seed samples, typed left out"), { ignore_typed: true });
    }, function() { return all_answered(); });
    if (native) add("store: seed, answers", function()
    {
        if (!store || answered("seed steps") == 0) return;
        near("[store] seeded steps of yesterday", first("seed steps").total, 5111, 0.01);
        near("[store] ... without the typed ones", first("seed steps, typed left out").total, 4000, 0.01);
        var _h = first("seed hours, typed left out");
        near("[store] ... per hour", _h.total, 4000, 0.01);
        near("[store] ... 9:00 to 10:00", _h.totals[9].value, 500, 0.01);
        near("[store] seeded floors", first("seed floors").total, 3, 0.01);
        var _b = first("seed heart").totals[0];
        check("[store] seeded heart rate 60 / 70 / 80", abs(_b.value - 70) < 0.6 && _b.lowest == 60 && _b.highest == 80, $"{_b.lowest} {_b.value} {_b.highest}");
        near("[store] seeded sleep: 7.5 hours", first("seed sleep").total, 450, 0.5);
        var _s = first("seed heart samples");
        check("[store] newest two beats", array_length(_s.samples) == 2 && _s.more && _s.samples[0].value == 80 && _s.samples[1].value == 70);
        equal("[store] samples without typed ones", array_length(first("seed samples, typed left out").samples), 8);
        check("[store] another app wrote them", !first("seed samples, typed left out").samples[0].mine && first("seed samples, typed left out").samples[0].app != "", first("seed samples, typed left out").samples[0].app);
    });
    if (native) add("native: step counter", function()
    {
        forget();
        health_pedometer_today(answer("[native] step counter, without asking"), false);
    }, function() { return all_answered(); });
    if (native) add("native: step counter, answer", function()
    {
        var _r = first("[native] step counter, without asking");
        check("[native] step counter: one clear answer", answered("[native] step counter, without asking") == 1 && (_r.success || _r.error == HealthError.NotAsked || _r.error == HealthError.Unsupported || _r.error == HealthError.Failed),
            $"{health_error_name(_r.error)} {_r.message}");
    });
}

#macro HEALTH_TEST_SUM 303230200

/// A callback that is a plain script function
function health_test_named(_result) { global.gh_named = _result; }
