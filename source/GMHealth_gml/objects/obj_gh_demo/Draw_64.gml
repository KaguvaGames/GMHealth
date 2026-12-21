// the space to draw in: as the window, or as the phone is held now
var _phone = os_browser == browser_not_a_browser && (os_type == os_android || os_type == os_ios);
var _web = os_browser != browser_not_a_browser;
var _ww = max(1, _web ? browser_width : window_get_width());
var _wh = max(1, _web ? browser_height : window_get_height());
if (_web && (window_get_width() != _ww || window_get_height() != _wh)) window_set_size(_ww, _wh);
var _k = min(_ww, _wh) / 720;
var _w = _ww / _k;
var _h = _wh / _k;
if (_phone) display_set_gui_maximise(_k, _k, 0, 0);
else if (display_get_gui_width() != round(_w) || display_get_gui_height() != round(_h)) display_set_gui_size(round(_w), round(_h));
draw_clear(DEMO_BACK);
draw_set_circle_precision(48);
if (!is_undefined(tests))
{
    demo_text(_w / 2, _h / 2 - 30, $"self-test running: {array_length(tests.list)} checks", 28, DEMO_SOFT, fa_center, _w - 40);
    demo_text(_w / 2, _h / 2 + 10, tests.now_name(), 22, DEMO_SOFT, fa_center, _w - 40);
    exit;
}
var _wide = _w > _h;
var _l = 20 + ((_phone && _wide) ? 80 : 0);
var _t = 16 + ((_phone && !_wide) ? 90 : 0);
var _r = _w - _l;
var _b = _h - 16 - (_phone ? 40 : 0);
var _pretend = health_pretend_is_on();

demo_text(_l, _t, "GMHealth", 32);
demo_text(_r, _t + 8, _pretend ? "made-up days" : ((info.status == HealthStatus.Available) ? ((info.source == "healthkit") ? "Apple Health" : "Health Connect") : "no health store"), 22, _pretend ? #9a6a00 : DEMO_SOFT, fa_right, _r - _l - 200);
var _y = _t + 50;
var _tw = (_r - _l - 20) / 3;
var _tabs = ["Today", "Data", "Access"];
for (var _i = 0; _i < 3; _i++) if (demo_button(_l + _i * (_tw + 10), _y, _tw, 50, _tabs[_i], true, page == _i)) page = _i;
_y += 64;
if (note != "") { _y += demo_lines(_l + 4, _y, note, 22, _r - _l - 8, note_bad ? DEMO_BAD : DEMO_SOFT) + 12; }

var _full = _r - _l;
var _half = _wide ? (_full - 16) / 2 : _full;
var _x2 = _wide ? _l + _half + 16 : _l;

if (page == 0)
{
    // the egg and today's steps
    var _steps = is_struct(days) ? days.totals[array_length(days.totals) - 1].value : 0;
    var _part = _steps / DEMO_STEP_GOAL;
    var _ch = _wide ? _b - _y : (_b - _y) * 0.56;
    demo_card(_l, _y, _half, _ch);
    var _er = min(_half * 0.24, _ch * 0.27);
    demo_egg(_l + _half / 2, _y + 34 + _er, _er, _part);
    var _ty = _y + 34 + _er * 2.2;
    demo_text(_l + _half / 2, _ty, is_struct(days) ? demo_number(_steps) + " steps today" : "Your steps hatch the egg", 34, DEMO_TEXT, fa_center, _half - 40);
    var _bw = _half - 48;
    var _by = _ty + 48;
    demo_card(_l + 24, _by, _bw, 18, DEMO_LIGHT);
    if (_part > 0.02) demo_card(_l + 24, _by, max(18, _bw * min(1, _part)), 18, DEMO_MAIN);
    demo_text(_l + _half / 2, _by + 26, (_part >= 1) ? "Hatched! A new egg waits tomorrow" : $"{demo_number(max(0, DEMO_STEP_GOAL - _steps))} more to hatch", 22, DEMO_SOFT, fa_center, _half - 40);
    if (!is_struct(days) && info.status == HealthStatus.Available)
        if (demo_button(_l + 24, _y + _ch - 76, _bw, 58, "Use my steps in the game")) ask([HealthKind.Steps], false);

    // the week
    var _cy = _wide ? _y : _y + _ch + 14;
    var _cb = _b - 66;
    demo_card(_x2, _cy, _half, _cb - _cy);
    demo_text(_x2 + 20, _cy + 14, "The last 7 days", 24);
    if (is_struct(days))
    {
        var _top = 1;
        for (var _i = 0; _i < 7; _i++) _top = max(_top, days.totals[_i].value, DEMO_STEP_GOAL);
        var _bar = (_half - 40) / 7;
        var _bh = _cb - _cy - 118;
        var _base = _cb - 40;
        var _gy = _base - _bh * DEMO_STEP_GOAL / _top;
        draw_set_colour(#c9a24a);
        draw_line_width(_x2 + 20, _gy, _x2 + _half - 20, _gy, 2);
        draw_set_colour(c_white);
        for (var _i = 0; _i < 7; _i++)
        {
            var _d = days.totals[_i];
            var _bx = _x2 + 20 + _i * _bar;
            var _hh = _bh * _d.value / _top;
            if (_hh > 1) { draw_set_colour((_d.value >= DEMO_STEP_GOAL) ? DEMO_MAIN : #8fbfb5); draw_rectangle(_bx + 6, _base - _hh, _bx + _bar - 6, _base, false); draw_set_colour(c_white); }
            if (abs(_base - _hh - 14 - _gy) < 14) demo_card(_bx + 6, _base - _hh - 25, _bar - 12, 22);
            demo_text(_bx + _bar / 2, _base - _hh - 24, demo_number(_d.value), 18, DEMO_SOFT, fa_center, _bar - 4);
            demo_text(_bx + _bar / 2, _base + 8, demo_weekday(_d.from), 20, (_i == 6) ? DEMO_TEXT : DEMO_SOFT, fa_center);
        }
    }
    var _bx2 = (_half - 12) / 2;
    if (demo_button(_x2, _b - 54, _bx2, 54, skip_typed ? "Typed steps: ignored" : "Typed steps: counted", true, false)) { skip_typed = !skip_typed; refresh(); }
    if (_pretend) { if (demo_button(_x2 + _bx2 + 12, _b - 54, _bx2, 54, "Walk 500 steps")) { health_pretend_add(HealthKind.Steps, 500); refresh(); } }
    else if (demo_button(_x2 + _bx2 + 12, _b - 54, _bx2, 54, "Look again")) refresh();
}
else if (page == 1)
{
    demo_card(_l, _y, _half, _wide ? _b - _y : 7 * 52 + 24);
    var _yy = _y + 16;
    for (var _i = 0; _i < HEALTH_KINDS; _i++)
    {
        var _q = today[_i];
        var _v = "-";
        if (!array_contains(info.kinds, _i)) _v = "not in this build";
        else if (is_struct(_q))
        {
            if (!_q.success) _v = health_error_name(_q.error);
            else if (!_q.has_data) _v = "nothing yet";
            else switch (_i)
            {
                case HealthKind.Distance: _v = string_format(_q.total / 1000, 1, 2) + " km"; break;
                case HealthKind.HeartRate: _v = $"{round(_q.total)} bpm ({round(_q.totals[0].lowest)} to {round(_q.totals[0].highest)})"; break;
                case HealthKind.Workouts:
                case HealthKind.Sleep: _v = demo_minutes(_q.total); break;
                case HealthKind.Steps: _v = demo_number(_q.total); break;
                default: _v = $"{demo_number(_q.total)} {health_kind_unit(_i)}";
            }
        }
        var _name = health_kind_name(_i);
        demo_text(_l + 20, _yy + 8, string_upper(string_char_at(_name, 1)) + string_delete(_name, 1, 1), 24, DEMO_SOFT);
        demo_text(_l + _half - 20, _yy + 8, _v, 24, DEMO_TEXT, fa_right, _half - 210);
        _yy += 52;
    }
    var _cy = _wide ? _y : _y + 7 * 52 + 38;
    var _cb = _b - 66;
    demo_card(_x2, _cy, _half, _cb - _cy);
    demo_text(_x2 + 20, _cy + 14, "Newest workouts", 24);
    if (is_struct(workouts))
    {
        var _n = min(array_length(workouts.samples), floor((_cb - _cy - 60) / 34));
        if (_n == 0) demo_text(_x2 + 20, _cy + 54, workouts.success ? "none this week" : health_error_name(workouts.error), 22, DEMO_SOFT);
        for (var _i = 0; _i < _n; _i++)
        {
            var _s = workouts.samples[_i];
            demo_text(_x2 + 20, _cy + 54 + _i * 34, $"{demo_weekday(_s.from)} {demo_clock(_s.from)}  {(_s.title != "") ? _s.title : health_workout_name(_s.workout)}{_s.mine ? " (this game)" : ""}", 22, DEMO_TEXT, fa_left, _half - 170);
            demo_text(_x2 + _half - 20, _cy + 54 + _i * 34, demo_minutes(_s.value), 22, DEMO_SOFT, fa_right);
        }
    }
    if (workout_uid == "") { if (demo_button(_x2, _b - 54, _half, 54, "Save a 10-minute workout", info.write_workouts && info.status == HealthStatus.Available)) save_workout(); }
    else if (demo_button(_x2, _b - 54, _half, 54, "Delete that workout", true, false)) delete_workout();
}
else
{
    demo_card(_l, _y, _half, _wide ? _b - _y : 8 * 44 + 24);
    var _yy = _y + 16;
    for (var _i = 0; _i <= HEALTH_KINDS; _i++)
    {
        var _a = HealthAccess.NotInBuild;
        if (_i < HEALTH_KINDS && array_contains(info.kinds, _i)) _a = is_struct(access) ? access.read[_i] : HealthAccess.NotAsked;
        if (_i == HEALTH_KINDS && info.write_workouts) _a = is_struct(access) ? access.write : HealthAccess.NotAsked;
        var _colour = (_a == HealthAccess.Granted) ? DEMO_GOOD : ((_a == HealthAccess.Refused) ? DEMO_BAD : DEMO_SOFT);
        demo_text(_l + 20, _yy + 6, (_i == HEALTH_KINDS) ? "save workouts" : $"read {health_kind_name(_i)}", 23);
        demo_text(_l + _half - 20, _yy + 6, health_access_name(_a), 23, _colour, fa_right, _half - 250);
        _yy += 44;
    }
    var _yb = _wide ? _y : _y + 8 * 44 + 38;
    if (demo_button(_x2, _yb, _half, 54, "Ask for everything in this build", info.status == HealthStatus.Available)) ask(info.kinds, info.write_workouts);
    _yb += 64;
    if (demo_button(_x2, _yb, _half, 54, "Open the phone's settings", __health_native() && !_pretend, false)) if (!health_open_settings()) tell("Nothing to open here", true);
    _yb += 64;
    if (demo_button(_x2, _yb, _half, 54, _pretend ? "Made-up days: on" : "Made-up days: off", __health_native(), false)) pretend(!_pretend);
    _yb += 64;
    if (demo_button(_x2, _yb, _half, 54, "Steps from the phone itself", info.pedometer || _pretend, false))
        health_pedometer_today(function(_r) { walked = _r; if (!_r.success) problem(_r); });
    _yb += 66;
    if (is_struct(walked) && walked.success) demo_text(_x2 + 4, _yb, $"{demo_number(walked.steps)} steps since {demo_clock(walked.since)}", 22, DEMO_TEXT, fa_left, _half - 8);
    _yb += 34;
    demo_lines(_x2 + 4, _yb, "The data stays on this device. This is a game, not a medical product.", 20, _half - 8);
}
