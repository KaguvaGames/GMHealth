// GMHealth: activity data (steps, distance, floors, energy, workouts, heart rate, sleep) for games that reward moving.
//
//   iOS / iPadOS 15+   Apple HealthKit
//   Android 9+         Health Connect
//   everywhere         a pretend source with made-up days (health_pretend_start), so a game can be built and tested on a desktop
//
// For use with Apple's HealthKit and Google's Health Connect. Not made or endorsed by Apple or Google. Not a medical product.
//
// Privacy: ask only for the kinds your game shows a use for, tick only those in the extension's options, never use the
// numbers for advertising (both stores forbid it). The extension keeps nothing, sends nothing and logs no value.
//
// Every asynchronous function returns a HealthError at once AND calls its callback exactly once, one frame or more later,
// also when it refused the request: callback(result). Every result has
//   { success, error (HealthError), message, operation, pretend (made-up data?) } and the fields of that operation.
//
// Times are Unix seconds (UTC): health_time_now(), health_day_start(days_ago), health_time_from_date(datetime).
// A "day" is a day of the phone's own calendar and time zone.

enum HealthError
{
    Ok = 0,
    Unsupported = -1,       // no health store on this device (desktops, browsers, old phones, most iPads before iPadOS 17)
    NeedsUpdate = -2,       // Android: Health Connect must be installed or updated first (health_open_settings)
    NotInBuild = -3,        // this kind is not ticked in the extension's options, so the app has no permission entry for it
    NotAsked = -4,          // the player has not been asked for this kind yet (health_request_permission)
    Refused = -5,           // the player said no. On iOS a refusal to READ is never told: see maybe_refused
    InvalidArgument = -6,
    Busy = -7,              // a permission screen is open, or 32 requests are waiting
    Cancelled = -8,         // health_cancel_all() came before the answer
    MissingSetup = -9,      // iOS: the HealthKit capability or a reason text is missing in this build
    Locked = -10,           // iOS: the phone is locked, its health data can't be read now
    TooMuch = -11,          // more data than one request may take: ask for a shorter time
    NotFound = -12,         // no such workout written by this game
    Failed = -99            // the system reported a problem: see message
}

enum HealthKind
{
    Steps = 0,          // steps
    Distance = 1,       // metres walked and run (Health Connect: every distance)
    Floors = 2,         // floors climbed (one is about 3 m up)
    ActiveEnergy = 3,   // kilocalories burned by moving
    Workouts = 4,       // totals: minutes
    HeartRate = 5,      // beats per minute; totals: the average, with lowest and highest
    Sleep = 6           // totals: minutes asleep
}

enum HealthPer { All = 0, Hour = 1, Day = 2 }

enum HealthStatus { Unsupported = 0, NeedsUpdate = 1, Available = 2 }

enum HealthAccess
{
    NotInBuild = -1,
    NotAsked = 0,
    Refused = 1,
    Granted = 2,
    Unknown = 3         // iOS, reading: the player has answered, and Apple does not tell the app what
}

enum HealthWorkout
{
    Other = 0, Game = 1, Walking = 2, Running = 3, Hiking = 4, Cycling = 5, Dancing = 6, Yoga = 7, Strength = 8, Intervals = 9,
    Stairs = 10, Swimming = 11, Rowing = 12, Boxing = 13, MartialArts = 14, Tennis = 15, Soccer = 16, Basketball = 17, Climbing = 18, Skating = 19
}

enum HealthSleep { InBed = 0, Asleep = 1, Awake = 2, Light = 3, Deep = 4, Rem = 5 }

#macro HEALTH_VERSION "1.0.0"
#macro HEALTH_KINDS 7
#macro HEALTH_MAX_OPEN 32
#macro HEALTH_MAX_BUCKETS 1000
#macro HEALTH_MAX_SAMPLES 5000

// --------------------------------------------------------------------------------------------------------------- state

/// @ignore
function __health_state()
{
    static _s = { open: {}, next: 1, count: 0, last_code: 0, last_message: "", native_info: undefined, build: undefined, pretend: undefined, asking: false };
    return _s;
}

/// @ignore True where the extension has native code: iOS and Android
function __health_native()
{
    static _native = (os_type == os_ios || os_type == os_android) && os_browser == browser_not_a_browser && extension_exists("GMHealth");
    return _native;
}

/// @ignore
function __health_fail(_code, _message)
{
    var _s = __health_state();
    _s.last_code = _code;
    _s.last_message = _message;
    return _code;
}

/// @ignore The keys used between GML and the native code, and in permission results
function __health_key(_kind)
{
    static _keys = ["steps", "distance", "floors_climbed", "active_energy", "workouts", "heart_rate", "sleep"];
    return _keys[_kind];
}

/// @ignore
function __health_kind_ok(_kind) { return is_numeric(_kind) && _kind >= 0 && _kind < HEALTH_KINDS && floor(_kind) == _kind; }

/// @ignore A number that is neither NaN nor infinite
function __health_number(_v) { return is_numeric(_v) && !is_nan(_v) && !is_infinity(_v); }

/// @ignore A tick box of the extension's options, as true / false. undefined: this build does not know the option
function __health_option(_name)
{
    var _v = undefined;
    try { _v = extension_get_option_value("GMHealth", _name); } catch (_e) { _v = undefined; }
    if (is_undefined(_v)) return undefined;
    var _t = string_lower(string(_v));
    if (_t == "undefined" || _t == "") return undefined;
    return _t == "true" || string_char_at(_t, 1) == "1";
}

/// @ignore What this build may use: { read: [bool per kind], write: bool, floors... }
function __health_build()
{
    var _s = __health_state();
    if (!is_undefined(_s.build)) return _s.build;
    static _names = ["ReadSteps", "ReadDistance", "ReadFloors", "ReadActiveEnergy", "ReadWorkouts", "ReadHeartRate", "ReadSleep"];
    var _b = { read: array_create(HEALTH_KINDS, true), write: true, pedometer: true, known: true };
    var _n = __health_native_info();
    if (is_struct(_n) && is_array(_n[$ "in_build"]))
    {
        // on a phone: what is really in the manifest / Info.plist
        for (var _i = 0; _i < HEALTH_KINDS; _i++) _b.read[_i] = array_contains(_n.in_build, __health_key(_i));
        _b.write = bool(_n[$ "write_in_build"] ?? false);
        _b.pedometer = bool(_n[$ "pedometer_in_build"] ?? false);
    }
    else
    {
        var _store = __health_option("HealthStore");
        if (is_undefined(_store)) _b.known = false; // the extension is not in this build: allow everything
        else
        {
            for (var _i = 0; _i < HEALTH_KINDS; _i++) _b.read[_i] = _store && (__health_option(_names[_i]) ?? false);
            _b.write = _store && (__health_option("WriteWorkouts") ?? false);
            _b.pedometer = __health_option("Pedometer") ?? false;
        }
    }
    _s.build = _b;
    return _b;
}

/// @ignore
function __health_in_build(_kind)
{
    var _p = __health_state().pretend;
    if (!is_undefined(_p) && is_array(_p.kinds)) return array_contains(_p.kinds, _kind);
    return __health_build().read[_kind];
}

/// @ignore
function __health_write_in_build()
{
    var _p = __health_state().pretend;
    if (!is_undefined(_p) && !is_undefined(_p.write)) return _p.write;
    return __health_build().write;
}

/// @ignore The native part's description of the device, read once. undefined where there is none
function __health_native_info(_again = false)
{
    if (!__health_native()) return undefined;
    var _s = __health_state();
    if (!is_undefined(_s.native_info) && !_again) return _s.native_info;
    var _n = undefined;
    try { _n = json_parse(__health_native_info_json()); } catch (_e) { _n = undefined; }
    if (!is_struct(_n)) _n = { status: 0, reason: "the native part of GMHealth did not answer", in_build: [] };
    _s.native_info = _n;
    return _n;
}

// --------------------------------------------------------------------------------------------------------------- times

/// Now, in Unix seconds. In pretend mode: the pretend clock (health_pretend_skip_time moves it).
/// @returns {Real}
function health_time_now()
{
    var _t = health_time_from_date(date_current_datetime());
    var _p = __health_state().pretend;
    if (is_undefined(_p)) return _t;
    return ((_p.fixed_now >= 0) ? _p.fixed_now : _t) + _p.skipped;
}

/// Unix seconds of a GameMaker datetime (date_create_datetime, date_current_datetime)
/// @param {Real} datetime
/// @returns {Real}
function health_time_from_date(_date) { return round((_date - 25569) * 86400000) / 1000; }

/// The GameMaker datetime of a time in Unix seconds, for date_get_hour, date_time_string, ...
/// @param {Real} time
/// @returns {Real}
function health_time_to_date(_time) { return 25569 + _time / 86400; }

/// Midnight at the start of today (0), yesterday (1), ... in the phone's time zone; days_ago may be negative (tomorrow).
/// @param {Real} [days_ago]
/// @param {Real} [time]  the day is counted from this time instead of now
/// @returns {Real} Unix seconds
function health_day_start(_days_ago = 0, _time = undefined)
{
    _time = max(_time ?? health_time_now(), 172800); // GameMaker has no dates before 1970, in any time zone
    var _tz = date_get_timezone();
    date_set_timezone(timezone_local);
    var _d = health_time_to_date(_time + 0.002); // a datetime may be a hair below the full second
    var _midnight = date_create_datetime(date_get_year(_d), date_get_month(_d), date_get_day(_d), 0, 0, 0);
    if (_days_ago != 0)
    {
        // through noon, so that days of 23 and 25 hours (summer time) don't matter
        _d = max(_midnight + 0.5 - floor(_days_ago), 25571);
        _midnight = date_create_datetime(date_get_year(_d), date_get_month(_d), date_get_day(_d), 0, 0, 0);
    }
    date_set_timezone(_tz);
    return round(health_time_from_date(_midnight));
}

/// @ignore The start of the hour (phone's clock) that holds this time
function __health_hour_start(_time)
{
    var _tz = date_get_timezone();
    date_set_timezone(timezone_local);
    var _t = max(floor(_time), 172800);
    // the second is taken from the number itself: a datetime may be a hair below the full second
    var _minute = _t - _t % 60;
    var _r = _minute - date_get_minute(health_time_to_date(_minute + 1)) * 60;
    date_set_timezone(_tz);
    return _r;
}

/// @ignore Days since 1970-01-01 of the calendar day that holds this time (phone's time zone)
function __health_day_number(_time)
{
    var _tz = date_get_timezone();
    date_set_timezone(timezone_local);
    var _d = health_time_to_date(max(_time, 172800) + 0.002);
    var _y = date_get_year(_d);
    var _m = date_get_month(_d);
    var _day = date_get_day(_d);
    date_set_timezone(_tz);
    if (_m <= 2) _y--;
    var _era = floor(_y / 400);
    var _yoe = _y - _era * 400;
    var _doy = floor((153 * (_m + ((_m > 2) ? -3 : 9)) + 2) / 5) + _day - 1;
    return _era * 146097 + _yoe * 365 + floor(_yoe / 4) - floor(_yoe / 100) + _doy - 719468;
}

/// @ignore The empty buckets of a totals request: whole hours or days of the phone's calendar. A night belongs to the day
/// the player wakes up: for sleep, a "day" runs from 18:00 the evening before to 18:00. undefined: more than HEALTH_MAX_BUCKETS
function __health_buckets(_kind, _from, _to, _per)
{
    var _new = function(_a, _b) { return { from: _a, to: _b, value: 0, has_data: false, lowest: 0, highest: 0 }; };
    if (_per == HealthPer.All) return [_new(_from, _to)];
    var _list = [];
    if (_per == HealthPer.Hour)
    {
        var _t = __health_hour_start(_from);
        while (_t < _to)
        {
            if (array_length(_list) >= HEALTH_MAX_BUCKETS) return undefined;
            array_push(_list, _new(_t, min(_t + 3600, _to)));
            _t += 3600;
        }
        return _list;
    }
    var _shift = (_kind == HealthKind.Sleep) ? 21600 : 0;
    var _day = health_day_start(0, _from);
    while (_day < _to)
    {
        if (array_length(_list) >= HEALTH_MAX_BUCKETS) return undefined;
        var _next = health_day_start(-1, _day + 43200);
        array_push(_list, _new(_day - _shift, max(_day - _shift, min(_next - _shift, _to))));
        _day = _next;
    }
    return _list;
}

// ------------------------------------------------------------------------------------------------------------ requests

/// @ignore The fields every result of an operation has, before there is an answer
function __health_result(_op, _code, _message, _base)
{
    var _r = variable_clone(_base);
    _r.success = _code == HealthError.Ok;
    _r.error = _code;
    _r.message = _message;
    _r.operation = _op;
    _r.pretend = !is_undefined(__health_state().pretend);
    return _r;
}

/// @ignore
function __health_check_callback(_callback)
{
    // a script function is a number on the web, and is_callable says yes to 5.5 too
    if (!is_callable(_callback) || (typeof(_callback) == "number" && floor(_callback) != _callback)) throw ("GMHealth: the callback must be a function or method");
}

/// @ignore Refuses a request: the callback gets the reason a frame later
function __health_refuse(_op, _code, _message, _base, _callback)
{
    call_later(1, time_source_units_frames, method({ cb: _callback, r: __health_result(_op, _code, _message, _base) }, function() { cb(r); }));
    return __health_fail(_code, _message);
}

/// @ignore Starts one request. _run(_answer) must call _answer(code, message, data) once, later.
/// _finish(result, data) moves the data into the result.
function __health_start(_op, _base, _callback, _run, _finish)
{
    var _s = __health_state();
    if (_s.count >= HEALTH_MAX_OPEN) return __health_refuse(_op, HealthError.Busy, "32 requests are waiting already", _base, _callback);
    var _id = string(_s.next++);
    _s.open[$ _id] = { callback: _callback, op: _op, base: _base };
    _s.count++;
    _run(method({ key: _id, finish: _finish }, function(_code, _message, _data)
    {
        var _st = __health_state();
        var _req = _st.open[$ key];
        if (is_undefined(_req)) return; // answered as Cancelled already
        struct_remove(_st.open, key);
        _st.count--;
        var _r = __health_result(_req.op, _code, _message, _req.base);
        if (_code == HealthError.Ok)
        {
            try { finish(_r, _data); }
            catch (_e) { _r = __health_result(_req.op, HealthError.Failed, "unreadable answer: " + string(_e[$ "message"] ?? _e), _req.base); }
        }
        if (!_r.success) __health_fail(_r.error, _r.message);
        _req.callback(_r);
    }));
    __health_fail(HealthError.Ok, "");
    return HealthError.Ok;
}

/// @ignore Wraps an answer function for the native code, which answers with one JSON text { error, message, data }
function __health_native_answer(_answer)
{
    return method({ answer: _answer }, function(_json)
    {
        var _r = undefined;
        try { _r = json_parse(_json); } catch (_e) { _r = undefined; }
        if (!is_struct(_r) || !is_numeric(_r[$ "error"])) { answer(HealthError.Failed, "the native part of GMHealth sent an unreadable answer", undefined); return; }
        answer(real(_r.error), is_string(_r[$ "message"]) ? _r.message : "", _r[$ "data"]);
    });
}

/// @ignore Is there a store to ask? Returns [HealthError, message]
function __health_ready()
{
    var _i = health_get_info();
    if (_i.status == HealthStatus.Available) return [HealthError.Ok, ""];
    return [(_i.status == HealthStatus.NeedsUpdate) ? HealthError.NeedsUpdate : HealthError.Unsupported, _i.reason];
}

/// @ignore The checks shared by everything that reads one kind. Returns [HealthError, message]
function __health_check_kind(_kind)
{
    if (!__health_kind_ok(_kind)) return [HealthError.InvalidArgument, "kind must be a HealthKind"];
    var _r = __health_ready();
    if (_r[0] != HealthError.Ok) return _r;
    if (!__health_in_build(_kind)) return [HealthError.NotInBuild, $"{health_kind_name(_kind)}: not ticked in the options of the GMHealth extension"];
    return _r;
}

/// @ignore
function __health_check_range(_from, _to)
{
    if (!__health_number(_from) || !__health_number(_to)) return "from and to must be times in Unix seconds";
    if (_from < 0 || _to <= _from) return "to must be later than from";
    return "";
}

/// @ignore
function __health_real(_v, _default = 0) { return __health_number(_v) ? real(_v) : _default; }

/// @ignore One sample with all its fields, whatever the source sent
function __health_sample(_d, _kind)
{
    var _title = _d[$ "title"];
    var _app = _d[$ "app"];
    return {
        uid: string(_d[$ "uid"] ?? ""), kind: _kind, from: __health_real(_d[$ "from"]), to: __health_real(_d[$ "to"]), value: __health_real(_d[$ "value"]),
        typed: __health_real(_d[$ "typed"]) > 0, mine: __health_real(_d[$ "mine"]) > 0, app: is_string(_app) ? _app : "",
        workout: __health_real(_d[$ "workout"], -1), title: is_string(_title) ? _title : "",
        energy: __health_real(_d[$ "energy"], -1), distance: __health_real(_d[$ "distance"], -1), stage: __health_real(_d[$ "stage"], -1)
    };
}

/// @ignore
function __health_samples_clean(_list, _kind)
{
    if (!is_array(_list)) return [];
    var _n = array_length(_list);
    var _out = array_create(_n);
    for (var _i = 0; _i < _n; _i++) _out[_i] = __health_sample(_list[_i], _kind);
    return _out;
}

// --------------------------------------------------------------------------------------------------------------- facts

/// Can health data be read here? False on desktops and in browsers unless health_pretend_start() was called.
/// @returns {Bool}
function health_is_available() { return health_get_info().status == HealthStatus.Available; }

/// What this device and this build offer.
/// { source ("healthkit", "health_connect", "pretend", "none"), status (HealthStatus), reason (why not available, "" when it is),
///   platform, os_version, kinds (array of HealthKind in this build), write_workouts, pedometer (both: in this build),
///   hides_refusals (HealthKit does not tell when reading was refused), history (days that can be read back, -1: no limit known),
///   simulator, extension_version }
/// @returns {Struct}
function health_get_info()
{
    var _platform = "other";
    if (os_browser != browser_not_a_browser) _platform = "html5";
    else switch (os_type)
    {
        case os_ios: _platform = "ios"; break;
        case os_android: _platform = "android"; break;
        case os_windows: _platform = "windows"; break;
        case os_macosx: _platform = "macos"; break;
        case os_linux: _platform = "linux"; break;
        case os_tvos: _platform = "tvos"; break;
    }
    var _i = { source: "none", status: HealthStatus.Unsupported, reason: "", platform: _platform, os_version: string(os_version), kinds: [],
               write_workouts: __health_write_in_build(), pedometer: __health_build().pedometer, hides_refusals: false, history: -1, simulator: false,
               extension_version: HEALTH_VERSION };
    for (var _k = 0; _k < HEALTH_KINDS; _k++) if (__health_in_build(_k)) array_push(_i.kinds, _k);
    var _p = __health_state().pretend;
    if (!is_undefined(_p))
    {
        _i.source = "pretend";
        _i.status = _p.status;
        _i.hides_refusals = _p.hide_refusals;
        if (_p.status == HealthStatus.NeedsUpdate) _i.reason = "pretend: Health Connect must be updated";
        if (_p.status == HealthStatus.Unsupported) _i.reason = "pretend: no health store on this device";
        return _i;
    }
    var _n = __health_native_info();
    if (is_undefined(_n))
    {
        if (_platform == "ios" || _platform == "android") _i.reason = "the GMHealth extension is not in this build";
        else _i.reason = $"no health store on {_platform}: use health_pretend_start() to test with made-up days";
        return _i;
    }
    // Health Connect can be installed or updated while the game waits in the background: look again until it is there
    if (__health_real(_n[$ "status"]) == HealthStatus.NeedsUpdate) _n = __health_native_info(true);
    _i.source = string(_n[$ "source"] ?? "none");
    _i.status = __health_real(_n[$ "status"]);
    _i.reason = string(_n[$ "reason"] ?? "");
    _i.os_version = string(_n[$ "os_version"] ?? _i.os_version);
    _i.hides_refusals = bool(_n[$ "hides_refusals"] ?? false);
    _i.history = __health_real(_n[$ "history"], -1);
    _i.simulator = bool(_n[$ "simulator"] ?? false);
    return _i;
}

/// The error of the last call or answer (HealthError)
/// @returns {Real}
function health_get_last_error() { return __health_state().last_code; }

/// The text that goes with health_get_last_error()
/// @returns {String}
function health_get_last_message() { return __health_state().last_message; }

/// The version of the extension
/// @returns {String}
function health_get_version() { return HEALTH_VERSION; }

/// Opens the place where the player can change the answer. Android: Health Connect's page of this game, or the store page of
/// Health Connect when it needs an update. iOS: the game's page in Settings (health access itself: Settings > Health > Data
/// Access & Devices, or the Health app > profile > Apps; no app may open those).
/// @returns {Bool} false where there is nothing to open
function health_open_settings()
{
    if (!is_undefined(__health_state().pretend) || !__health_native()) return false;
    return bool(__health_native_open_settings());
}

/// @param {Real} kind  HealthKind
/// @returns {String}
function health_kind_name(_kind)
{
    static _names = ["steps", "distance", "floors climbed", "active energy", "workouts", "heart rate", "sleep"];
    return __health_kind_ok(_kind) ? _names[_kind] : "unknown";
}

/// The unit of samples and totals of a kind
/// @param {Real} kind  HealthKind
/// @returns {String}
function health_kind_unit(_kind)
{
    static _units = ["steps", "m", "floors", "kcal", "min", "bpm", "min"];
    return __health_kind_ok(_kind) ? _units[_kind] : "";
}

/// @param {Real} error  HealthError
/// @returns {String}
function health_error_name(_error)
{
    switch (_error)
    {
        case HealthError.Ok: return "Ok";
        case HealthError.Unsupported: return "Unsupported";
        case HealthError.NeedsUpdate: return "NeedsUpdate";
        case HealthError.NotInBuild: return "NotInBuild";
        case HealthError.NotAsked: return "NotAsked";
        case HealthError.Refused: return "Refused";
        case HealthError.InvalidArgument: return "InvalidArgument";
        case HealthError.Busy: return "Busy";
        case HealthError.Cancelled: return "Cancelled";
        case HealthError.MissingSetup: return "MissingSetup";
        case HealthError.Locked: return "Locked";
        case HealthError.TooMuch: return "TooMuch";
        case HealthError.NotFound: return "NotFound";
        case HealthError.Failed: return "Failed";
    }
    return $"error {_error}";
}

/// @param {Real} access  HealthAccess
/// @returns {String}
function health_access_name(_access)
{
    switch (_access)
    {
        case HealthAccess.NotInBuild: return "not in this build";
        case HealthAccess.NotAsked: return "not asked";
        case HealthAccess.Refused: return "refused";
        case HealthAccess.Granted: return "granted";
        case HealthAccess.Unknown: return "answered (hidden)";
    }
    return "?";
}

/// @param {Real} workout  HealthWorkout
/// @returns {String}
function health_workout_name(_workout)
{
    static _names = ["workout", "active game", "walking", "running", "hiking", "cycling", "dancing", "yoga", "strength", "intervals", "stairs", "swimming",
                     "rowing", "boxing", "martial arts", "tennis", "soccer", "basketball", "climbing", "skating"];
    return (is_numeric(_workout) && _workout >= 0 && _workout < array_length(_names)) ? _names[_workout] : "unknown";
}

/// @param {Real} stage  HealthSleep
/// @returns {String}
function health_sleep_name(_stage)
{
    static _names = ["in bed", "asleep", "awake", "light sleep", "deep sleep", "REM sleep"];
    return (is_numeric(_stage) && _stage >= 0 && _stage < array_length(_names)) ? _names[_stage] : "unknown";
}

// ---------------------------------------------------------------------------------------------------------- permission

/// Asks the player for the kinds the game needs now, on the system's own screen. Ask when the player opens the feature that
/// uses them, and only for kinds with a visible use. The system shows its screen only when there is something left to ask.
/// result: { read: [HealthAccess per HealthKind], write (HealthAccess), granted (everything asked for is allowed),
///           unknown (iOS: something can't be told), asked_now (the screen was needed) }
/// @param {Array<Real>} kinds  HealthKind values, e.g. [HealthKind.Steps]
/// @param {Bool} write_workouts  also ask to save workouts of the game
/// @param {Function} callback  callback(result)
/// @returns {Real} HealthError
function health_request_permission(_kinds, _write, _callback) { return __health_permission("request_permission", _kinds, _write, _callback, true); }

/// The same result as health_request_permission, without showing anything.
/// @param {Array<Real>} kinds
/// @param {Bool} write_workouts
/// @param {Function} callback  callback(result)
/// @returns {Real} HealthError
function health_get_permission(_kinds, _write, _callback) { return __health_permission("get_permission", _kinds, _write, _callback, false); }

/// @ignore
function __health_permission(_op, _kinds, _write, _callback, _ask)
{
    __health_check_callback(_callback);
    var _base = { read: array_create(HEALTH_KINDS, HealthAccess.NotAsked), write: HealthAccess.NotAsked, granted: false, unknown: false, asked_now: false };
    for (var _i = 0; _i < HEALTH_KINDS; _i++) if (!__health_in_build(_i)) _base.read[_i] = HealthAccess.NotInBuild;
    if (!__health_write_in_build()) _base.write = HealthAccess.NotInBuild;
    if (!is_array(_kinds)) return __health_refuse(_op, HealthError.InvalidArgument, "kinds must be an array of HealthKind", _base, _callback);
    _write = is_numeric(_write) && _write > 0;
    if (array_length(_kinds) == 0 && !_write) return __health_refuse(_op, HealthError.InvalidArgument, "nothing to ask for", _base, _callback);
    var _names = [];
    var _list = [];
    for (var _i = 0; _i < array_length(_kinds); _i++)
    {
        if (!__health_kind_ok(_kinds[_i])) return __health_refuse(_op, HealthError.InvalidArgument, "kinds must hold HealthKind values", _base, _callback);
        if (array_contains(_list, _kinds[_i])) continue;
        array_push(_list, _kinds[_i]);
        array_push(_names, __health_key(_kinds[_i]));
    }
    var _ready = __health_ready();
    if (_ready[0] != HealthError.Ok) return __health_refuse(_op, _ready[0], _ready[1], _base, _callback);
    for (var _i = 0; _i < array_length(_list); _i++)
        if (!__health_in_build(_list[_i])) return __health_refuse(_op, HealthError.NotInBuild, $"{health_kind_name(_list[_i])}: not ticked in the options of the GMHealth extension", _base, _callback);
    if (_write && !__health_write_in_build()) return __health_refuse(_op, HealthError.NotInBuild, "writing workouts: not ticked in the options of the GMHealth extension", _base, _callback);
    var _s = __health_state();
    if (_ask && _s.asking) return __health_refuse(_op, HealthError.Busy, "the permission screen is open already", _base, _callback);
    if (_ask) _s.asking = true;
    var _run;
    if (!is_undefined(_s.pretend)) _run = method({ kinds: _list, write: _write, ask: _ask }, function(_answer) { __health_pretend_permission(kinds, write, ask, _answer); });
    else _run = method({ json: json_stringify({ kinds: _names, write: _write, ask: _ask }) }, function(_answer) { __health_native_permission(json, __health_native_answer(_answer)); });
    // the answer frees the "asking" mark even when the request was cancelled meanwhile
    if (_ask) _run = method({ run: _run }, function(_answer) { run(method({ answer: _answer }, function(_c, _m, _d) { __health_state().asking = false; answer(_c, _m, _d); })); });
    var _e = __health_start(_op, _base, _callback, _run, method({ kinds: _list, write: _write }, function(_r, _d)
    {
        var _read = _d.read;
        for (var _i = 0; _i < HEALTH_KINDS; _i++)
        {
            var _k = __health_key(_i);
            if (_r.read[_i] != HealthAccess.NotInBuild && is_numeric(_read[$ _k])) _r.read[_i] = real(_read[$ _k]);
        }
        if (_r.write != HealthAccess.NotInBuild) _r.write = __health_real(_d[$ "write"]);
        _r.asked_now = __health_real(_d[$ "asked_now"]) > 0;
        _r.granted = !write || _r.write == HealthAccess.Granted;
        for (var _i = 0; _i < array_length(kinds); _i++)
        {
            var _a = _r.read[kinds[_i]];
            if (_a == HealthAccess.Unknown) _r.unknown = true;
            if (_a != HealthAccess.Granted) _r.granted = false;
        }
    }));
    if (_ask && _e != HealthError.Ok) _s.asking = false;
    return _e;
}

// ------------------------------------------------------------------------------------------------------------- reading

/// Sums of a kind over a time, whole or split per hour or per calendar day. Sources that counted the same minutes (phone and
/// watch) are not added twice. Every bucket is there, also the empty ones (has_data false).
/// Heart rate: value is the average, with lowest and highest. Sleep per day: the night that ENDED on that day (18:00 to 18:00).
/// result: { kind, per, from, to, totals: [{ from, to, value, has_data, lowest, highest }], total (the sum; heart rate: the average of the
///           buckets), has_data, maybe_refused (iOS: nothing came, which can also mean that the player refused) }
/// @param {Real} kind  HealthKind
/// @param {Real} from  Unix seconds
/// @param {Real} to    Unix seconds
/// @param {Real} per   HealthPer.All, .Hour or .Day (at most 1000 buckets)
/// @param {Function} callback  callback(result)
/// @param {Bool} [ignore_typed]  leave out what was typed in by hand
/// @returns {Real} HealthError
function health_get_totals(_kind, _from, _to, _per, _callback, _ignore_typed = false)
{
    __health_check_callback(_callback);
    var _op = "get_totals";
    var _base = { kind: _kind, per: _per, from: _from, to: _to, totals: [], total: 0, has_data: false, maybe_refused: false };
    var _c = __health_check_kind(_kind);
    if (_c[0] == HealthError.InvalidArgument) return __health_refuse(_op, _c[0], _c[1], _base, _callback);
    var _w = __health_check_range(_from, _to);
    if (_w == "" && _per != HealthPer.All && _per != HealthPer.Hour && _per != HealthPer.Day) _w = "per must be a HealthPer";
    if (_w != "") return __health_refuse(_op, HealthError.InvalidArgument, _w, _base, _callback);
    if (_per != HealthPer.All && (_to - _from) / ((_per == HealthPer.Day) ? 86400 : 3600) > HEALTH_MAX_BUCKETS + 2)
        return __health_refuse(_op, HealthError.InvalidArgument, "more than 1000 hours or days: ask for a shorter time", _base, _callback);
    var _buckets = __health_buckets(_kind, _from, _to, _per);
    if (is_undefined(_buckets)) return __health_refuse(_op, HealthError.InvalidArgument, "more than 1000 hours or days: ask for a shorter time", _base, _callback);
    if (_c[0] != HealthError.Ok) return __health_refuse(_op, _c[0], _c[1], _base, _callback);
    _base.totals = _buckets;
    _ignore_typed = is_numeric(_ignore_typed) && _ignore_typed > 0;
    var _start = _buckets[0].from;
    var _end = _buckets[array_length(_buckets) - 1].to;
    if (_end <= _start) _end = _start + 1;
    // Sleep and workouts are added up here, from their samples, the same way for every source
    if (_kind == HealthKind.Sleep || _kind == HealthKind.Workouts)
        return __health_start(_op, _base, _callback, __health_samples_run(_kind, _start, _end, HEALTH_MAX_SAMPLES, _ignore_typed, false), method({}, function(_r, _d)
        {
            if (__health_real(_d[$ "more"]) > 0) { __health_too_much(_r); return; }
            __health_union_minutes(_r, __health_samples_clean(_d[$ "samples"], _r.kind));
            __health_totals_end(_r);
        }));
    var _run;
    if (!is_undefined(__health_state().pretend))
        _run = method({ kind: _kind, buckets: _buckets, skip: _ignore_typed }, function(_answer) { __health_pretend_totals(kind, buckets, skip, _answer); });
    else _run = method({ json: json_stringify({ kind: __health_key(_kind), from: _start, to: _end, per: _per, ignore_typed: _ignore_typed }) }, function(_answer)
        { __health_native_totals(json, __health_native_answer(_answer)); });
    return __health_start(_op, _base, _callback, _run, method({}, function(_r, _d)
    {
        // the source sends only the buckets that hold something, each with its start
        var _list = _d.buckets;
        var _n = array_length(_r.totals);
        var _at = 0;
        for (var _i = 0; _i < array_length(_list); _i++)
        {
            var _b = _list[_i];
            var _t = __health_real(_b[$ "from"]);
            while (_at < _n - 1 && _r.totals[_at + 1].from <= _t + 1) _at++;
            var _o = _r.totals[_at];
            _o.value = __health_real(_b[$ "value"]);
            _o.lowest = __health_real(_b[$ "lowest"]);
            _o.highest = __health_real(_b[$ "highest"]);
            _o.has_data = true;
        }
        __health_totals_end(_r);
    }));
}

/// @ignore
function __health_too_much(_r)
{
    _r.success = false;
    _r.error = HealthError.TooMuch;
    _r.message = "more than 5000 samples: ask for a shorter time";
}

/// @ignore Minutes covered by the samples in each bucket. Samples that overlap (two apps, phone and watch) count once
function __health_union_minutes(_r, _samples)
{
    if (_r.kind == HealthKind.Sleep)
        _samples = array_filter(_samples, function(_v) { return _v.stage != HealthSleep.InBed && _v.stage != HealthSleep.Awake; });
    array_sort(_samples, function(_a, _b) { return (_a.from == _b.from) ? 0 : ((_a.from < _b.from) ? -1 : 1); });
    var _n = array_length(_samples);
    var _first = 0;
    for (var _i = 0; _i < array_length(_r.totals); _i++)
    {
        var _o = _r.totals[_i];
        var _end = _o.from;
        var _sum = 0;
        while (_first < _n && _samples[_first].to <= _o.from) _first++;
        for (var _j = _first; _j < _n; _j++)
        {
            var _v = _samples[_j];
            if (_v.from >= _o.to) break;
            var _a = max(_v.from, _end);
            var _b = min(_v.to, _o.to);
            if (_b <= _a) continue;
            _sum += _b - _a;
            _end = _b;
        }
        _o.value = _sum / 60;
        _o.has_data = _sum > 0;
    }
}

/// @ignore The sum over all buckets, and iOS's "no data or refused?"
function __health_totals_end(_r)
{
    var _sum = 0;
    var _n = 0;
    for (var _i = 0; _i < array_length(_r.totals); _i++) if (_r.totals[_i].has_data) { _sum += _r.totals[_i].value; _n++; }
    _r.has_data = _n > 0;
    _r.total = (_r.kind == HealthKind.HeartRate && _n > 0) ? _sum / _n : _sum;
    _r.maybe_refused = _n == 0 && health_get_info().hides_refusals;
}

/// Today so far (sleep: the night that ended today). The number is result.total.
/// @param {Real} kind  HealthKind
/// @param {Function} callback  callback(result), as health_get_totals
/// @param {Bool} [ignore_typed]
/// @returns {Real} HealthError
function health_get_today(_kind, _callback, _ignore_typed = false) { return health_get_days(_kind, 1, _callback, _ignore_typed); }

/// The last days, today included: result.totals[0] is the oldest day, the last one is today so far.
/// @param {Real} kind  HealthKind
/// @param {Real} count  1 to 1000
/// @param {Function} callback  callback(result), as health_get_totals
/// @param {Bool} [ignore_typed]
/// @returns {Real} HealthError
function health_get_days(_kind, _count, _callback, _ignore_typed = false)
{
    var _now = health_time_now();
    var _ok = __health_number(_count) && _count >= 1 && _count <= HEALTH_MAX_BUCKETS;
    // right at midnight today still needs one second
    var _from = _ok ? health_day_start(floor(_count) - 1, _now) : 0;
    return health_get_totals(_kind, _from, _ok ? max(_now, health_day_start(0, _now) + 1) : 0, HealthPer.Day, _callback, _ignore_typed);
}

/// @ignore
function __health_samples_run(_kind, _from, _to, _limit, _ignore_typed, _newest)
{
    if (!is_undefined(__health_state().pretend))
        return method({ kind: _kind, from: _from, to: _to, limit: _limit, skip: _ignore_typed, newest: _newest }, function(_answer)
        { __health_pretend_samples(kind, from, to, limit, skip, newest, _answer); });
    return method({ json: json_stringify({ kind: __health_key(_kind), from: _from, to: _to, limit: _limit, ignore_typed: _ignore_typed, newest: _newest }) }, function(_answer)
        { __health_native_samples(json, __health_native_answer(_answer)); });
}

/// The single entries of a kind, as the sources wrote them. Phone and watch both appear here: for sums use health_get_totals.
/// result: { kind, from, to, samples, more (the limit was reached), maybe_refused }
/// sample: { uid, kind, from, to, value, typed (by hand), mine (written by this game), app (who wrote it),
///           workout (HealthWorkout) title energy distance (workouts; -1: not known), stage (HealthSleep) }
/// @param {Real} kind  HealthKind
/// @param {Real} from  Unix seconds
/// @param {Real} to    Unix seconds
/// @param {Function} callback  callback(result)
/// @param {Struct} [options]  { limit (1 to 5000, 1000), ignore_typed (false), newest_first (false) }
/// @returns {Real} HealthError
function health_get_samples(_kind, _from, _to, _callback, _options = undefined)
{
    __health_check_callback(_callback);
    var _op = "get_samples";
    var _base = { kind: _kind, from: _from, to: _to, samples: [], more: false, maybe_refused: false };
    if (!is_undefined(_options) && !is_struct(_options)) return __health_refuse(_op, HealthError.InvalidArgument, "options must be a struct", _base, _callback);
    _options ??= {};
    var _limit = _options[$ "limit"] ?? 1000;
    var _skip = __health_real(_options[$ "ignore_typed"]) > 0;
    var _newest = __health_real(_options[$ "newest_first"]) > 0;
    var _c = __health_check_kind(_kind);
    if (_c[0] == HealthError.InvalidArgument) return __health_refuse(_op, _c[0], _c[1], _base, _callback);
    var _w = __health_check_range(_from, _to);
    if (_w == "" && (!__health_number(_limit) || _limit < 1 || _limit > HEALTH_MAX_SAMPLES)) _w = "limit must be 1 to 5000";
    if (_w != "") return __health_refuse(_op, HealthError.InvalidArgument, _w, _base, _callback);
    if (_c[0] != HealthError.Ok) return __health_refuse(_op, _c[0], _c[1], _base, _callback);
    return __health_start(_op, _base, _callback, __health_samples_run(_kind, _from, _to, floor(_limit), _skip, _newest), method({}, function(_r, _d)
    {
        _r.samples = __health_samples_clean(_d.samples, _r.kind);
        _r.more = __health_real(_d[$ "more"]) > 0;
        _r.maybe_refused = array_length(_r.samples) == 0 && health_get_info().hides_refusals;
    }));
}

/// What was added or removed since the last look, also entries that arrive late (a watch that was away). Start with token "":
/// that only gives a token. Save the newest token with the game and pass it next time. Ask always with the same kinds.
/// Android forgets a token after 30 days: then expired is true, and token is a fresh one: read the days again.
/// result: { token, expired, added (samples), removed (array of uid), more (call again with the new token) }
/// @param {Array<Real>} kinds  HealthKind values
/// @param {String} token  "" the first time
/// @param {Function} callback  callback(result)
/// @returns {Real} HealthError
function health_get_changes(_kinds, _token, _callback)
{
    __health_check_callback(_callback);
    var _op = "get_changes";
    var _base = { token: is_string(_token) ? _token : "", expired: false, added: [], removed: [], more: false };
    if (!is_array(_kinds) || array_length(_kinds) == 0) return __health_refuse(_op, HealthError.InvalidArgument, "kinds must be an array of HealthKind", _base, _callback);
    if (!is_string(_token) || string_length(_token) > 65536) return __health_refuse(_op, HealthError.InvalidArgument, "token must be \"\" or the token of the last look", _base, _callback);
    var _names = [];
    var _list = [];
    var _c = [HealthError.Ok, ""];
    for (var _i = 0; _i < array_length(_kinds); _i++)
    {
        var _k = __health_check_kind(_kinds[_i]);
        if (_k[0] == HealthError.InvalidArgument) return __health_refuse(_op, _k[0], _k[1], _base, _callback);
        if (_k[0] != HealthError.Ok && _c[0] == HealthError.Ok) _c = _k;
        if (array_contains(_list, _kinds[_i])) continue;
        array_push(_list, _kinds[_i]);
        array_push(_names, __health_key(_kinds[_i]));
    }
    if (_c[0] != HealthError.Ok) return __health_refuse(_op, _c[0], _c[1], _base, _callback);
    // the token carries who made it and for which kinds: a token of the pretend source must never reach the phone's store
    var _mark = (is_undefined(__health_state().pretend) ? "s" : "p") + ":" + string_join_ext(",", _names) + ":";
    var _inner = "";
    if (_token != "")
    {
        if (string_pos(_mark, _token) != 1) return __health_refuse(_op, HealthError.InvalidArgument, "this token was made for other kinds or by another source: start again with \"\"", _base, _callback);
        _inner = string_delete(_token, 1, string_length(_mark));
    }
    var _run;
    if (!is_undefined(__health_state().pretend)) _run = method({ kinds: _list, token: _inner }, function(_answer) { __health_pretend_changes(kinds, token, _answer); });
    else _run = method({ json: json_stringify({ kinds: _names, token: _inner }) }, function(_answer) { __health_native_changes(json, __health_native_answer(_answer)); });
    return __health_start(_op, _base, _callback, _run, method({ mark: _mark }, function(_r, _d)
    {
        _r.token = mark + string(_d.token);
        _r.expired = __health_real(_d[$ "expired"]) > 0;
        _r.more = __health_real(_d[$ "more"]) > 0;
        if (is_array(_d[$ "removed"])) _r.removed = _d.removed;
        var _added = _d[$ "added"];
        if (!is_array(_added)) return;
        for (var _i = 0; _i < array_length(_added); _i++)
        {
            var _kind = -1;
            for (var _k = 0; _k < HEALTH_KINDS; _k++) if (__health_key(_k) == _added[_i][$ "kind"]) _kind = _k;
            if (_kind >= 0) array_push(_r.added, __health_sample(_added[_i], _kind));
        }
    }));
}

// ------------------------------------------------------------------------------------------------------------- writing

/// Saves a workout that the player REALLY did in the game (dancing, boxing, a run). Both stores forbid made-up data.
/// workout: { workout (HealthWorkout, Game), from, to (Unix seconds, at most 24 hours), energy (kcal, optional), distance (metres, optional), title (optional) }
/// Energy and distance are saved only when "Write a workout's energy / distance" is ticked in the options and allowed by the player.
/// result: { uid (for health_workout_delete), saved_energy, saved_distance }
/// @param {Struct} workout
/// @param {Function} callback  callback(result)
/// @returns {Real} HealthError
function health_workout_write(_workout, _callback)
{
    __health_check_callback(_callback);
    var _op = "workout_write";
    var _base = { uid: "", saved_energy: false, saved_distance: false };
    var _w = "";
    var _o = {};
    if (!is_struct(_workout)) _w = "workout must be a struct";
    else
    {
        _o = { workout: _workout[$ "workout"] ?? HealthWorkout.Game, from: _workout[$ "from"], to: _workout[$ "to"], energy: _workout[$ "energy"] ?? 0,
               distance: _workout[$ "distance"] ?? 0, title: _workout[$ "title"] ?? "" };
        if (!__health_number(_o.workout) || _o.workout < 0 || _o.workout > HealthWorkout.Skating || floor(_o.workout) != _o.workout) _w = "workout.workout must be a HealthWorkout";
        else if (!__health_number(_o.from) || !__health_number(_o.to) || _o.to <= _o.from || _o.from < 0) _w = "workout.to must be later than workout.from (Unix seconds)";
        else if (_o.to - _o.from > 86400) _w = "a workout can't be longer than 24 hours";
        else if (_o.to > health_time_now() + 5) _w = "a workout can't end in the future";
        else if (!__health_number(_o.energy) || _o.energy < 0 || _o.energy > 20000) _w = "workout.energy must be 0 to 20000 kcal";
        else if (!__health_number(_o.distance) || _o.distance < 0 || _o.distance > 1000000) _w = "workout.distance must be 0 to 1000000 m";
        else if (!is_string(_o.title) || string_length(_o.title) > 200) _w = "workout.title must be a text of at most 200 characters";
    }
    if (_w != "") return __health_refuse(_op, HealthError.InvalidArgument, _w, _base, _callback);
    var _c = __health_ready();
    if (_c[0] != HealthError.Ok) return __health_refuse(_op, _c[0], _c[1], _base, _callback);
    if (!__health_write_in_build()) return __health_refuse(_op, HealthError.NotInBuild, "writing workouts: not ticked in the options of the GMHealth extension", _base, _callback);
    var _run;
    if (!is_undefined(__health_state().pretend)) _run = method({ o: _o }, function(_answer) { __health_pretend_write(o, _answer); });
    else _run = method({ json: json_stringify(_o) }, function(_answer) { __health_native_workout_write(json, __health_native_answer(_answer)); });
    return __health_start(_op, _base, _callback, _run, method({}, function(_r, _d)
    {
        _r.uid = string(_d.uid);
        _r.saved_energy = __health_real(_d[$ "saved_energy"]) > 0;
        _r.saved_distance = __health_real(_d[$ "saved_distance"]) > 0;
    }));
}

/// Deletes a workout this game wrote, with its energy and distance. Entries of other apps can't be touched.
/// @param {String} uid  from health_workout_write or a sample with mine = true
/// @param {Function} callback  callback(result)
/// @returns {Real} HealthError
function health_workout_delete(_uid, _callback)
{
    __health_check_callback(_callback);
    var _op = "workout_delete";
    var _base = { uid: string(_uid) };
    if (!is_string(_uid) || _uid == "" || string_length(_uid) > 200) return __health_refuse(_op, HealthError.InvalidArgument, "uid must be the uid of a workout", _base, _callback);
    var _c = __health_ready();
    if (_c[0] != HealthError.Ok) return __health_refuse(_op, _c[0], _c[1], _base, _callback);
    if (!__health_write_in_build()) return __health_refuse(_op, HealthError.NotInBuild, "writing workouts: not ticked in the options of the GMHealth extension", _base, _callback);
    var _run;
    if (!is_undefined(__health_state().pretend)) _run = method({ key: _uid }, function(_answer) { __health_pretend_delete(key, _answer); });
    else _run = method({ key: _uid }, function(_answer) { __health_native_workout_delete(key, __health_native_answer(_answer)); });
    return __health_start(_op, _base, _callback, _run, method({}, function(_r, _d) { }));
}

// ----------------------------------------------------------------------------------------------------- the phone itself

/// Today's steps from the phone's own step counter, without Apple Health or Health Connect: for games that need nothing else.
/// Needs "Phone's own step counter" in the options; the player is asked for motion access (iOS) / physical activity (Android).
/// iOS remembers: the number covers the whole day (since midnight), with distance and floors.
/// Android's counter only counts since the phone started: the number covers the time since `since`: the first look of the day,
/// or the start of the phone when that was today. Look when the game opens. (Steps while you watch: GMSensors' step counter.)
/// result: { steps, distance (metres, -1: not known), floors_climbed (-1: not known), since (Unix seconds), whole_day }
/// @param {Function} callback  callback(result)
/// @param {Bool} [ask]  show the system's question when it was never answered (true)
/// @returns {Real} HealthError
function health_pedometer_today(_callback, _ask = true)
{
    __health_check_callback(_callback);
    var _op = "pedometer_today";
    var _base = { steps: 0, distance: -1, floors_climbed: -1, since: health_day_start(0), whole_day: false };
    var _run;
    _ask = is_numeric(_ask) && _ask > 0;
    if (!is_undefined(__health_state().pretend)) _run = method({}, function(_answer) { __health_pretend_pedometer(_answer); });
    else
    {
        if (!__health_native()) return __health_refuse(_op, HealthError.Unsupported, "no step counter here: use health_pretend_start() to test with made-up days", _base, _callback);
        if (!__health_build().pedometer) return __health_refuse(_op, HealthError.NotInBuild, "\"Phone's own step counter\" is not ticked in the options of the GMHealth extension", _base, _callback);
        _run = method({ json: json_stringify({ ask: _ask, day: _base.since }) }, function(_answer) { __health_native_pedometer(json, __health_native_answer(_answer)); });
    }
    return __health_start(_op, _base, _callback, _run, method({}, function(_r, _d)
    {
        _r.steps = __health_real(_d.steps);
        _r.distance = __health_real(_d[$ "distance"], -1);
        _r.floors_climbed = __health_real(_d[$ "floors_climbed"], -1);
        _r.since = __health_real(_d[$ "since"], _r.since);
        _r.whole_day = __health_real(_d[$ "whole_day"]) > 0;
    }));
}

/// Answers every waiting request with HealthError.Cancelled (a frame later). Call it before the objects that wait are destroyed.
/// @returns {Real} how many were waiting
function health_cancel_all()
{
    var _s = __health_state();
    var _keys = struct_get_names(_s.open);
    for (var _i = 0; _i < array_length(_keys); _i++)
    {
        var _req = _s.open[$ _keys[_i]];
        struct_remove(_s.open, _keys[_i]);
        __health_refuse(_req.op, HealthError.Cancelled, "cancelled by health_cancel_all", _req.base, _req.callback);
    }
    _s.count = 0;
    return array_length(_keys);
}
