// GMHealth's pretend source: made-up days, the same for the same seed, on every platform. It answers the same functions as
// a phone's health store, so a game can be built and tested on a desktop, and refusals, old versions and empty days can be
// tried without touching anybody's real data. Every result says pretend: true. Never leave it on in a game you publish.

/// Switches to made-up days (also on phones). Call it again to start over.
/// options, all optional:
///   seed            any number: other days (1)
///   steps_per_day   about how many steps a day has (7000)
///   typed           some days hold steps typed in by hand (true)
///   kinds           array of HealthKind: as if only these were ticked in the options (else: what is ticked in the options)
///   write           as if "Write workouts" were ticked or not (else: the option)
///   answers         array of HealthKind the pretend player allows when asked (else: all)
///   answer_write    does the pretend player allow writing workouts (true)
///   hide_refusals   behave as HealthKit: a refusal to read looks like "no data" (true on iOS, else false)
///   status          HealthStatus: NeedsUpdate or Unsupported to try those (Available)
///   delay           frames until an answer comes (3)
///   now             a fixed clock in Unix seconds (else: the real time)
/// @param {Struct} [options]
function health_pretend_start(_options = undefined)
{
    _options ??= {};
    if (!is_struct(_options)) throw ("GMHealth: options must be a struct");
    health_cancel_all();
    var _get = function(_o, _name, _default) { return _o[$ _name] ?? _default; };
    var _answers = _options[$ "answers"];
    var _p = {
        seed: _get(_options, "seed", 1), steps_per_day: max(0, _get(_options, "steps_per_day", 7000)), typed: _get(_options, "typed", true),
        kinds: _options[$ "kinds"], write: _options[$ "write"], answers: array_create(HEALTH_KINDS, true), answer_write: _get(_options, "answer_write", true),
        hide_refusals: _get(_options, "hide_refusals", os_type == os_ios && os_browser == browser_not_a_browser),
        status: _get(_options, "status", HealthStatus.Available), delay: max(1, _get(_options, "delay", 3)),
        fixed_now: _get(_options, "now", -1), skipped: 0,
        asked: array_create(HEALTH_KINDS, false), allowed: array_create(HEALTH_KINDS, false), asked_write: false, allowed_write: false,
        added: [], removed: {}, changes: [], next: 1, days: {}, day_count: 0
    };
    if (is_array(_answers)) for (var _i = 0; _i < HEALTH_KINDS; _i++) _p.answers[_i] = array_contains(_answers, _i);
    __health_state().asking = false;
    __health_state().pretend = _p;
}

/// Back to the phone's health store (on desktops: to "not available")
function health_pretend_stop()
{
    if (is_undefined(__health_state().pretend)) return;
    health_cancel_all();
    __health_state().asking = false;
    __health_state().pretend = undefined;
}

/// @returns {Bool}
function health_pretend_is_on() { return !is_undefined(__health_state().pretend); }

/// Moves the pretend clock forward, e.g. 86400 for "tomorrow": the made-up days go on by themselves.
/// @param {Real} seconds
function health_pretend_skip_time(_seconds)
{
    var _p = __health_pretend_need();
    _p.skipped += max(0, _seconds);
}

/// Puts an entry into the made-up data, now or in the past, e.g. 500 steps the player "just walked".
/// @param {Real} kind   HealthKind
/// @param {Real} value  steps, metres, floors, kcal, bpm; workouts and sleep: ignored (from and to say how long)
/// @param {Real} [from] Unix seconds (default: 5 minutes ago)
/// @param {Real} [to]   Unix seconds (default: now)
/// @param {Bool} [typed]  as if typed in by hand
/// @param {Struct} [more]  { workout, title, energy, distance } or { stage }
/// @returns {String} the uid of the new entry
function health_pretend_add(_kind, _value, _from = undefined, _to = undefined, _typed = false, _more = undefined)
{
    var _p = __health_pretend_need();
    if (!__health_kind_ok(_kind)) throw ("GMHealth: kind must be a HealthKind");
    _to ??= health_time_now();
    _from ??= _to - 300;
    if (_kind == HealthKind.Workouts || _kind == HealthKind.Sleep) _value = (_to - _from) / 60;
    var _v = __health_pretend_sample($"pretend-added-{_p.next}", _kind, _from, _to, _value, _typed);
    if (_kind == HealthKind.Workouts) _v.workout = HealthWorkout.Other;
    if (_kind == HealthKind.Sleep) _v.stage = HealthSleep.Asleep;
    if (is_struct(_more))
    {
        var _names = struct_get_names(_more);
        for (var _i = 0; _i < array_length(_names); _i++) _v[$ _names[_i]] = _more[$ _names[_i]];
    }
    array_push(_p.added, _v);
    array_push(_p.changes, { seq: _p.next, kind: _kind, gone: "", sample: _v });
    _p.next++;
    return _v.uid;
}

/// Takes an entry out of the made-up data (also a generated one)
/// @param {String} uid
/// @returns {Bool} false when there is no such entry
function health_pretend_remove(_uid)
{
    var _p = __health_pretend_need();
    var _kind = -1;
    for (var _i = 0; _i < array_length(_p.added); _i++) if (_p.added[_i].uid == _uid)
    {
        _kind = _p.added[_i].kind;
        array_delete(_p.added, _i, 1);
        break;
    }
    if (_kind < 0)
    {
        // generated: pretend-<day number>-<kind>-<number>
        var _parts = string_split(_uid, "-");
        if (array_length(_parts) != 4 || _parts[0] != "pretend" || struct_exists(_p.removed, _uid)) return false;
        try { _kind = real(_parts[2]); } catch (_e) { return false; }
        if (!__health_kind_ok(_kind)) return false;
        _p.removed[$ _uid] = true;
    }
    array_push(_p.changes, { seq: _p.next, kind: _kind, gone: _uid, sample: undefined });
    _p.next++;
    return true;
}

/// Changes what the pretend player allows, as if in the phone's settings.
/// @param {Real} kind  HealthKind, or -1 for writing workouts
/// @param {Bool} allowed
function health_pretend_set_access(_kind, _allowed)
{
    var _p = __health_pretend_need();
    if (_kind == -1) { _p.asked_write = true; _p.allowed_write = bool(_allowed); return; }
    if (!__health_kind_ok(_kind)) throw ("GMHealth: kind must be a HealthKind or -1");
    _p.asked[_kind] = true;
    _p.allowed[_kind] = bool(_allowed);
}

/// @param {Real} status  HealthStatus
function health_pretend_set_status(_status) { __health_pretend_need().status = _status; }

// ----------------------------------------------------------------------------------------------------------- the inside

/// @ignore
function __health_pretend_need()
{
    var _p = __health_state().pretend;
    if (is_undefined(_p)) throw ("GMHealth: call health_pretend_start() first");
    return _p;
}

/// @ignore Runs _work a few frames later, unless the pretend source was stopped or started again meanwhile
function __health_pretend_later(_work)
{
    var _p = __health_state().pretend;
    call_later(_p.delay, time_source_units_frames, method({ p: _p, work: _work }, function()
    {
        if (__health_state().pretend == p) work(p);
    }));
}

/// @ignore
function __health_pretend_sample(_uid, _kind, _from, _to, _value, _typed = false)
{
    return { uid: _uid, kind: _kind, from: _from, to: _to, value: _value, typed: _typed, mine: false, app: _typed ? "pretend diary" : "pretend phone",
             workout: -1, title: "", energy: -1, distance: -1, stage: -1 };
}

/// @ignore Random numbers from 0 to 1 that are the same on every platform (Park-Miller; all steps stay exact in a double)
function __health_random(_seed) constructor
{
    state = (floor(abs(_seed)) % 2147483646) + 1;
    static next = function() { state = (state * 16807) % 2147483647; return (state - 1) / 2147483646; };
    repeat (3) next();
}

/// @ignore All entries of one calendar day, one array per kind. Entries belong to the day they start on, a night to the day it ends.
function __health_pretend_day(_p, _number, _start)
{
    var _name = string(_number);
    var _day = _p.days[$ _name];
    if (!is_undefined(_day)) return _day;
    if (_p.day_count > 1500) { _p.days = {}; _p.day_count = 0; }
    _day = array_create(HEALTH_KINDS);
    for (var _i = 0; _i < HEALTH_KINDS; _i++) _day[_i] = [];
    var _rnd = new __health_random(_p.seed * 7919 + _number * 104729);
    var _uid = $"pretend-{_name}-";

    // walking: ten-minute pieces between 7:00 and 23:00, more of them at 8, 13 and 18 o'clock
    var _walk = [];
    var _all = 0;
    for (var _i = 0; _i < 96; _i++)
    {
        var _hour = 7 + _i div 6;
        var _busy = (_hour == 8 || _hour == 13 || _hour == 18) ? 0.8 : 0.3;
        var _a = _rnd.next();
        var _b = _rnd.next();
        if (_a > _busy) continue;
        array_push(_walk, [_i, 0.2 + _b]);
        _all += 0.2 + _b;
    }
    var _goal = _p.steps_per_day * (0.6 + 0.8 * _rnd.next());
    for (var _i = 0; _i < array_length(_walk); _i++)
    {
        var _steps = round(_goal * _walk[_i][1] / _all);
        if (_steps <= 0) continue;
        var _from = _start + 25200 + _walk[_i][0] * 600;
        array_push(_day[HealthKind.Steps], __health_pretend_sample($"{_uid}0-{_i}", HealthKind.Steps, _from, _from + 600, _steps));
        array_push(_day[HealthKind.Distance], __health_pretend_sample($"{_uid}1-{_i}", HealthKind.Distance, _from, _from + 600, round(_steps * 7.2) / 10));
        array_push(_day[HealthKind.ActiveEnergy], __health_pretend_sample($"{_uid}3-{_i}", HealthKind.ActiveEnergy, _from, _from + 600, round(_steps * 0.4) / 10));
        if (_i % 9 == 4) array_push(_day[HealthKind.Floors], __health_pretend_sample($"{_uid}2-{_i}", HealthKind.Floors, _from, _from + 600, 1 + _i % 2));
    }
    var _typed = _rnd.next();
    var _typed_steps = 1000 + round(_rnd.next() * 20) * 100;
    if (_p.typed && _typed < 0.25)
        array_push(_day[HealthKind.Steps], __health_pretend_sample($"{_uid}0-900", HealthKind.Steps, _start + 82800, _start + 84600, _typed_steps, true));

    // every third day: a workout at 18:00
    var _long = 1200 + round(_rnd.next() * 25) * 60;
    var _which = floor(_rnd.next() * 4);
    if (((_number % 3) + 3) % 3 == 0)
    {
        static _types = [HealthWorkout.Walking, HealthWorkout.Running, HealthWorkout.Cycling, HealthWorkout.Dancing];
        static _titles = ["Evening walk", "Evening run", "Bike ride", "Dance class"];
        static _speed = [1.4, 2.8, 5.5, 0];
        var _w = __health_pretend_sample($"{_uid}4-0", HealthKind.Workouts, _start + 64800, _start + 64800 + _long, _long / 60);
        _w.workout = _types[_which];
        _w.title = _titles[_which];
        _w.energy = round(_long / 60 * (4 + _which * 2));
        _w.distance = (_speed[_which] > 0) ? round(_speed[_which] * _long) : -1;
        array_push(_day[HealthKind.Workouts], _w);
    }

    // heart rate: every ten minutes
    for (var _i = 0; _i < 144; _i++)
    {
        var _bpm = (_i < 42) ? 54 + 8 * _rnd.next() : 70 + 22 * _rnd.next();
        if (((_number % 3) + 3) % 3 == 0 && _i >= 108 && _i * 600 < 64800 + _long) _bpm = 125 + 30 * _rnd.next();
        array_push(_day[HealthKind.HeartRate], __health_pretend_sample($"{_uid}5-{_i}", HealthKind.HeartRate, _start + _i * 600, _start + _i * 600, round(_bpm)));
    }

    // sleep: from about 23:00 to about 7:00, in cycles
    static _stages = [HealthSleep.Light, HealthSleep.Deep, HealthSleep.Light, HealthSleep.Rem, HealthSleep.Awake];
    static _minutes = [28, 22, 22, 18, 3];
    var _t = _start - 5400 + round(_rnd.next() * 90) * 60;
    var _wake = _start + 21600 + round(_rnd.next() * 90) * 60;
    array_push(_day[HealthKind.Sleep], __health_pretend_sample($"{_uid}6-0", HealthKind.Sleep, _t - 600, _wake + 300, (_wake + 900 - _t) / 60));
    _day[HealthKind.Sleep][0].stage = HealthSleep.InBed;
    for (var _i = 0; _i < 60 && _t < _wake; _i++)
    {
        var _end = min(_wake, _t + round(_minutes[_i % 5] * (0.7 + 0.6 * _rnd.next())) * 60);
        var _v = __health_pretend_sample($"{_uid}6-{_i + 1}", HealthKind.Sleep, _t, _end, (_end - _t) / 60);
        _v.stage = _stages[_i % 5];
        array_push(_day[HealthKind.Sleep], _v);
        _t = _end;
    }
    _p.days[$ _name] = _day;
    _p.day_count++;
    return _day;
}

/// @ignore The entries of a kind that touch from..to and have ended by now, in order of their start
function __health_pretend_find(_p, _kind, _from, _to, _skip_typed)
{
    var _now = health_time_now();
    _to = min(_to, _now + 1);
    var _out = [];
    // a night starts on the evening before its day, hence one day more at the end
    var _day = max(health_day_start(1, _from), health_day_start(400, _now)); // the made-up past is 400 days long
    var _last = health_day_start(-1, max(_from, _to));
    for (var _guard = 0; _day <= _last && _guard < 40000; _guard++)
    {
        var _list = __health_pretend_day(_p, __health_day_number(_day), _day)[_kind];
        for (var _i = 0; _i < array_length(_list); _i++)
        {
            var _v = _list[_i];
            if (_v.from >= _to || _v.to > _now || (_v.to <= _from && _v.from < _from) || (_skip_typed && _v.typed)) continue;
            if (struct_exists(_p.removed, _v.uid)) continue;
            array_push(_out, _v);
        }
        _day = health_day_start(-1, _day + 43200);
    }
    var _any = false;
    for (var _i = 0; _i < array_length(_p.added); _i++)
    {
        var _v = _p.added[_i];
        if (_v.kind != _kind || _v.from >= _to || _v.to > _now || (_v.to <= _from && _v.from < _from) || (_skip_typed && _v.typed)) continue;
        array_push(_out, _v);
        _any = true;
    }
    if (_any || _kind == HealthKind.Sleep) array_sort(_out, function(_a, _b)
    {
        if (_a.from != _b.from) return (_a.from < _b.from) ? -1 : 1;
        return (_a.uid == _b.uid) ? 0 : ((_a.uid < _b.uid) ? -1 : 1);
    });
    return _out;
}

/// @ignore May this kind be read? Returns [HealthError, message, read nothing (a hidden refusal)]
function __health_pretend_may_read(_p, _kind)
{
    if (!_p.asked[_kind]) return [HealthError.NotAsked, $"{health_kind_name(_kind)}: ask the player first (health_request_permission)", false];
    if (_p.allowed[_kind]) return [HealthError.Ok, "", false];
    if (_p.hide_refusals) return [HealthError.Ok, "", true];
    return [HealthError.Refused, $"{health_kind_name(_kind)}: the player refused", false];
}

/// @ignore
function __health_pretend_permission(_kinds, _write, _ask, _answer)
{
    __health_pretend_later(method({ kinds: _kinds, write: _write, ask: _ask, answer: _answer }, function(_p)
    {
        var _now = false;
        if (ask)
        {
            for (var _i = 0; _i < array_length(kinds); _i++)
            {
                var _k = kinds[_i];
                if (_p.asked[_k]) continue;
                _p.asked[_k] = true;
                _p.allowed[_k] = _p.answers[_k];
                _now = true;
            }
            if (write && !_p.asked_write) { _p.asked_write = true; _p.allowed_write = _p.answer_write; _now = true; }
        }
        var _read = {};
        for (var _i = 0; _i < HEALTH_KINDS; _i++)
        {
            var _a = HealthAccess.NotAsked;
            if (_p.asked[_i]) _a = _p.hide_refusals ? HealthAccess.Unknown : (_p.allowed[_i] ? HealthAccess.Granted : HealthAccess.Refused);
            _read[$ __health_key(_i)] = _a;
        }
        var _w = _p.asked_write ? (_p.allowed_write ? HealthAccess.Granted : HealthAccess.Refused) : HealthAccess.NotAsked;
        answer(HealthError.Ok, "", { read: _read, write: _w, asked_now: _now });
    }));
}

/// @ignore
function __health_pretend_totals(_kind, _buckets, _skip, _answer)
{
    __health_pretend_later(method({ kind: _kind, buckets: _buckets, skip: _skip, answer: _answer }, function(_p)
    {
        var _may = __health_pretend_may_read(_p, kind);
        if (_may[0] != HealthError.Ok) { answer(_may[0], _may[1], undefined); return; }
        var _out = [];
        if (_may[2]) { answer(HealthError.Ok, "", { buckets: _out }); return; }
        var _n = array_length(buckets);
        var _list = __health_pretend_find(_p, kind, buckets[0].from, buckets[_n - 1].to, skip);
        var _sum = array_create(_n, 0);
        var _count = array_create(_n, 0);
        var _low = array_create(_n, 0);
        var _high = array_create(_n, 0);
        var _heart = kind == HealthKind.HeartRate;
        var _at = 0;
        for (var _i = 0; _i < array_length(_list); _i++)
        {
            var _v = _list[_i];
            while (_at < _n - 1 && buckets[_at].to <= _v.from) _at++;
            for (var _b = _at; _b < _n && buckets[_b].from <= _v.to; _b++)
            {
                var _part = 1;
                if (_v.to > _v.from)
                {
                    // an entry over two buckets is shared out by time, as the phones do
                    _part = (min(_v.to, buckets[_b].to) - max(_v.from, buckets[_b].from)) / (_v.to - _v.from);
                    if (_part <= 0) continue;
                }
                else if (_v.from < buckets[_b].from || _v.from >= buckets[_b].to) continue;
                if (_heart) _part = 1;
                _sum[_b] += _v.value * _part;
                _low[_b] = (_count[_b] == 0) ? _v.value : min(_low[_b], _v.value);
                _high[_b] = max(_high[_b], _v.value);
                _count[_b]++;
            }
        }
        for (var _b = 0; _b < _n; _b++)
        {
            if (_count[_b] == 0) continue;
            array_push(_out, { from: buckets[_b].from, value: _heart ? _sum[_b] / _count[_b] : _sum[_b], lowest: _heart ? _low[_b] : 0, highest: _heart ? _high[_b] : 0 });
        }
        answer(HealthError.Ok, "", { buckets: _out });
    }));
}

/// @ignore
function __health_pretend_samples(_kind, _from, _to, _limit, _skip, _newest, _answer)
{
    __health_pretend_later(method({ kind: _kind, from: _from, to: _to, limit: _limit, skip: _skip, newest: _newest, answer: _answer }, function(_p)
    {
        var _may = __health_pretend_may_read(_p, kind);
        if (_may[0] != HealthError.Ok) { answer(_may[0], _may[1], undefined); return; }
        var _list = _may[2] ? [] : __health_pretend_find(_p, kind, from, to, skip);
        if (newest) _list = array_reverse(_list);
        var _more = array_length(_list) > limit;
        if (_more) array_resize(_list, limit);
        answer(HealthError.Ok, "", { samples: _list, more: _more });
    }));
}

/// @ignore The token of the pretend source: "<time>;<number of the next change>"
function __health_pretend_changes(_kinds, _token, _answer)
{
    __health_pretend_later(method({ kinds: _kinds, token: _token, answer: _answer }, function(_p)
    {
        for (var _i = 0; _i < array_length(kinds); _i++)
        {
            var _may = __health_pretend_may_read(_p, kinds[_i]);
            if (_may[0] != HealthError.Ok) { answer(_may[0], _may[1], undefined); return; }
        }
        var _now = health_time_now();
        var _fresh = string(floor(_now)) + ";" + string(_p.next);
        if (token == "") { answer(HealthError.Ok, "", { token: _fresh, added: [], removed: [] }); return; }
        var _parts = string_split(token, ";");
        var _since = -1;
        var _seq = 0;
        try { _since = real(_parts[0]); _seq = real(_parts[1]); } catch (_e) { _since = -1; }
        if (_since < 0) { answer(HealthError.InvalidArgument, "this is not a token of health_get_changes", undefined); return; }
        if (_now - _since > 30 * 86400) { answer(HealthError.Ok, "", { token: _fresh, expired: true, added: [], removed: [] }); return; }
        var _added = [];
        var _removed = [];
        for (var _i = 0; _i < array_length(kinds); _i++)
        {
            var _k = kinds[_i];
            if (__health_pretend_may_read(_p, _k)[2]) continue;
            // generated entries that ended since then
            var _list = __health_pretend_find(_p, _k, _since - 86400, _now + 1, false);
            for (var _j = 0; _j < array_length(_list); _j++)
                if (_list[_j].to > _since && string_pos("pretend-added-", _list[_j].uid) == 0) array_push(_added, _list[_j]);
            for (var _j = 0; _j < array_length(_p.changes); _j++)
            {
                var _c = _p.changes[_j];
                if (_c.seq < _seq || _c.kind != _k) continue;
                if (_c.gone != "") array_push(_removed, _c.gone);
                else if (array_contains(_p.added, _c.sample)) array_push(_added, _c.sample);
            }
        }
        var _wire = array_create(array_length(_added));
        for (var _i = 0; _i < array_length(_added); _i++)
        {
            _wire[_i] = variable_clone(_added[_i]);
            _wire[_i].kind = __health_key(_added[_i].kind);
        }
        answer(HealthError.Ok, "", { token: _fresh, added: _wire, removed: _removed });
    }));
}

/// @ignore
function __health_pretend_write(_o, _answer)
{
    __health_pretend_later(method({ o: _o, answer: _answer }, function(_p)
    {
        if (!_p.asked_write) { answer(HealthError.NotAsked, "writing workouts: ask the player first (health_request_permission)", undefined); return; }
        if (!_p.allowed_write) { answer(HealthError.Refused, "writing workouts: the player refused", undefined); return; }
        var _n = _p.next;
        var _uid = health_pretend_add(HealthKind.Workouts, 0, o.from, o.to, false, { workout: o.workout, title: o.title, mine: true, app: "this game",
            energy: (o.energy > 0) ? o.energy : -1, distance: (o.distance > 0) ? o.distance : -1 });
        if (o.energy > 0) health_pretend_add(HealthKind.ActiveEnergy, o.energy, o.from, o.to, false, { mine: true, app: "this game", of: _uid });
        if (o.distance > 0) health_pretend_add(HealthKind.Distance, o.distance, o.from, o.to, false, { mine: true, app: "this game", of: _uid });
        answer(HealthError.Ok, "", { uid: _uid, saved_energy: o.energy > 0, saved_distance: o.distance > 0 });
    }));
}

/// @ignore
function __health_pretend_delete(_uid, _answer)
{
    __health_pretend_later(method({ key: _uid, answer: _answer }, function(_p)
    {
        if (!_p.asked_write) { answer(HealthError.NotAsked, "writing workouts: ask the player first (health_request_permission)", undefined); return; }
        if (!_p.allowed_write) { answer(HealthError.Refused, "writing workouts: the player refused", undefined); return; }
        var _found = false;
        for (var _i = array_length(_p.added) - 1; _i >= 0; _i--)
        {
            var _v = _p.added[_i];
            if (!_v.mine || (_v.uid != key && (_v[$ "of"] ?? "") != key)) continue;
            health_pretend_remove(_v.uid);
            _found = true;
        }
        if (_found) answer(HealthError.Ok, "", {});
        else answer(HealthError.NotFound, "no workout of this game has that uid", undefined);
    }));
}

/// @ignore
function __health_pretend_pedometer(_answer)
{
    __health_pretend_later(method({ answer: _answer }, function(_p)
    {
        var _now = health_time_now();
        var _start = health_day_start(0, _now);
        var _sum = array_create(HEALTH_KINDS, 0);
        for (var _k = HealthKind.Steps; _k <= HealthKind.Floors; _k++)
        {
            var _list = __health_pretend_find(_p, _k, _start, _now + 1, true);
            for (var _i = 0; _i < array_length(_list); _i++) if (!_list[_i].mine) _sum[_k] += _list[_i].value;
        }
        answer(HealthError.Ok, "", { steps: _sum[0], distance: _sum[1], floors_climbed: _sum[2], since: _start, whole_day: true });
    }));
}
