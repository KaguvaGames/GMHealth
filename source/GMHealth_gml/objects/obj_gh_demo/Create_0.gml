/// The demo of GMHealth, and its self-test (-autotest, GMHEALTH_AUTOTEST=1, ?autotest=1, or the Autotest configuration)
page = 0;            // 0 Today, 1 Data, 2 Access
note = "";           // the newest message on the screen
note_bad = false;
days = undefined;    // result of health_get_days for steps
today = array_create(HEALTH_KINDS, undefined); // results of health_get_today
workouts = undefined;
access = undefined;  // result of health_get_permission
walked = undefined;  // result of health_pedometer_today
skip_typed = false;
workout_uid = "";
info = health_get_info();

tell = function(_text, _bad = false) { note = _text; note_bad = _bad; };

/// A failed answer, in words for the player
problem = function(_r)
{
    switch (_r.error)
    {
        case HealthError.NotAsked: tell("Allow the game to read your steps first"); break;
        case HealthError.Refused: tell("Reading is switched off. You can change it in the settings of your phone", true); break;
        case HealthError.Cancelled: break;
        default: tell(health_error_name(_r.error) + ": " + _r.message, true);
    }
};

/// Asks for everything the screens show. Answers fill in as they come.
refresh = function()
{
    info = health_get_info();
    if (info.pedometer || health_pretend_is_on()) health_pedometer_today(function(_r) { walked = _r; }, false);
    if (info.status != HealthStatus.Available) { tell(info.reason); return; }
    if (array_length(info.kinds) == 0) return;
    health_get_permission(info.kinds, info.write_workouts, function(_r) { if (_r.success) access = _r; });
    if (array_contains(info.kinds, HealthKind.Steps))
        health_get_days(HealthKind.Steps, 7, function(_r) { if (_r.success) { days = _r; tell(_r.maybe_refused ? "No steps found. Did you allow the game to read them?" : ""); } else problem(_r); }, skip_typed);
    for (var _i = 0; _i < array_length(info.kinds); _i++)
        health_get_today(info.kinds[_i], function(_r) { today[_r.kind] = _r; }, skip_typed);
    if (array_contains(info.kinds, HealthKind.Workouts))
        health_get_samples(HealthKind.Workouts, health_day_start(6), health_time_now(), function(_r) { workouts = _r; }, { limit: 5, newest_first: true });
};

ask = function(_kinds, _write)
{
    var _e = health_request_permission(_kinds, _write, function(_r)
    {
        if (!_r.success) { problem(_r); return; }
        access = _r;
        if (!_r.asked_now && !_r.granted && !_r.unknown) tell("The phone shows no question any more: change it in the settings", true);
        refresh();
    });
    if (_e != HealthError.Ok) tell(health_get_last_message(), true);
};

pretend = function(_on)
{
    if (_on) health_pretend_start({ kinds: [0, 1, 2, 3, 4, 5, 6], write: true });
    else health_pretend_stop();
    days = undefined;
    walked = undefined;
    workouts = undefined;
    access = undefined;
    today = array_create(HEALTH_KINDS, undefined);
    tell("");
    refresh();
};

/// The last ten minutes as a workout "done in the game". The demo asks for a tap: a real game saves what the player really did.
save_workout = function()
{
    var _now = health_time_now();
    health_workout_write({ workout: HealthWorkout.Game, from: _now - 600, to: _now, title: "GMHealth demo", energy: 40 }, function(_r)
    {
        if (!_r.success) { problem(_r); return; }
        workout_uid = _r.uid;
        tell("Workout saved");
        refresh();
    });
};
delete_workout = function()
{
    health_workout_delete(workout_uid, function(_r)
    {
        if (!_r.success) { problem(_r); return; }
        workout_uid = "";
        tell("Workout deleted");
        refresh();
    });
};

// ------------------------------------------------------------------------------------------------------------ self-test
autotest = DEMO_AUTOTEST || environment_get_variable("GMHEALTH_AUTOTEST") != "";
for (var _i = 0; _i <= parameter_count(); _i++) if (string_pos("autotest", string(parameter_string(_i))) > 0) autotest = true;
tests = undefined;
log_name = "gmhealth_autotest_log.txt";
shot_name = "";
shot = 0;
shot_timer = 0;
hold_until = 0;
failed = 0;
total = 0;
logged = 0;
info_logged = 0;
log_line = function(_line)
{
    show_debug_message("[GMHealth autotest] " + _line);
    if (os_browser != browser_not_a_browser) return; // the browser test reads the console
    var _f = file_text_open_append(log_name);
    file_text_write_string(_f, _line);
    file_text_writeln(_f);
    file_text_close(_f);
};
window_set_caption("GMHealth demo");
if (autotest)
{
    if (file_exists(log_name)) file_delete(log_name);
    log_line($"start GMHealth {health_get_version()}, os {os_type} {os_version}, browser {os_browser}, native {__health_native()}");
    global.gh_log_line = log_line;
    exception_unhandled_handler(function(_e)
    {
        with (obj_gh_demo) if (!is_undefined(tests))
            for (; logged < array_length(tests.list); logged++) log_line((tests.list[logged].pass ? "PASS " : "FAIL ") + tests.list[logged].name + "  " + tests.list[logged].detail);
        global.gh_log_line("FAIL the game stopped: " + string(_e.longMessage));
        global.gh_log_line("done RESULT=FAIL");
        return 1;
    });
    tests = new HealthTests();
}
else if (info.status == HealthStatus.Unsupported && !__health_native()) pretend(true); // desktops and browsers: made-up days at once
else refresh();
