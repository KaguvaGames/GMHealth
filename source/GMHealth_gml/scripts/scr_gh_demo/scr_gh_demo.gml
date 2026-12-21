// The demo: a small game that rewards walking (an egg hatches with your steps), all other data, and the permissions.
// Everything is drawn in a space whose shorter side is 720; the longer side follows the window or the phone.
// No value from a real health store is ever written to the log.

#macro DEMO_AUTOTEST false // the Autotest configuration turns it on for phones, which have no environment variables
#macro Autotest:DEMO_AUTOTEST true
#macro DEMO_BACK #f4f1ea
#macro DEMO_CARD #ffffff
#macro DEMO_TEXT #25303b
#macro DEMO_SOFT #66727f
#macro DEMO_MAIN #1d7a6d
#macro DEMO_LIGHT #d9ece7
#macro DEMO_GOOD #1b8a4b
#macro DEMO_BAD #b83a2c
#macro DEMO_GREY #98a2ab
#macro DEMO_STEP_GOAL 6000

/// A text of a fixed height, made smaller when it is too wide
function demo_text(_x, _y, _text, _size, _colour = DEMO_TEXT, _align = fa_left, _max = 100000)
{
    draw_set_halign(_align);
    draw_set_valign(fa_top);
    var _s = _size / string_height("A");
    _s = min(_s, _max / max(1, string_width(_text)));
    draw_text_transformed_colour(_x, _y, _text, _s, _s, 0, _colour, _colour, _colour, _colour, 1);
    draw_set_halign(fa_left);
}

/// A text broken into lines. Returns its height.
function demo_lines(_x, _y, _text, _size, _width, _colour = DEMO_SOFT)
{
    draw_set_halign(fa_left);
    draw_set_valign(fa_top);
    var _s = _size / string_height("A");
    draw_text_ext_transformed_colour(_x, _y, _text, string_height("A") * 1.25, _width / _s, _s, _s, 0, _colour, _colour, _colour, _colour, 1);
    return string_height_ext(_text, string_height("A") * 1.25, _width / _s) * _s;
}

function demo_card(_x, _y, _w, _h, _colour = DEMO_CARD)
{
    draw_set_colour(_colour);
    draw_roundrect_ext(_x, _y, _x + _w, _y + _h, 16, 16, false);
    draw_set_colour(c_white);
}

/// A button. Returns true in the frame it is pressed.
function demo_button(_x, _y, _w, _h, _label, _on = true, _strong = true)
{
    demo_card(_x, _y, _w, _h, _on ? (_strong ? DEMO_MAIN : DEMO_LIGHT) : #e6e4de);
    demo_text(_x + _w / 2, _y + _h / 2 - 12, _label, 24, _on ? (_strong ? c_white : DEMO_MAIN) : DEMO_GREY, fa_center, _w - 16);
    return _on && mouse_check_button_pressed(mb_left) && point_in_rectangle(device_mouse_x_to_gui(0), device_mouse_y_to_gui(0), _x, _y, _x + _w, _y + _h);
}

/// 12345 -> "12 345"
function demo_number(_v)
{
    var _t = string(round(abs(_v)));
    for (var _i = string_length(_t) - 2; _i > 1; _i -= 3) _t = string_insert(" ", _t, _i);
    return ((_v < 0) ? "-" : "") + _t;
}

/// "7 h 12 min"
function demo_minutes(_m)
{
    _m = round(_m);
    return (_m >= 60) ? $"{_m div 60} h {_m % 60} min" : $"{_m} min";
}

/// "18:05" in the phone's time zone
function demo_clock(_time)
{
    var _tz = date_get_timezone();
    date_set_timezone(timezone_local);
    var _d = health_time_to_date(_time + 0.002);
    var _r = string_replace_all(string_format(date_get_hour(_d), 2, 0) + ":" + string_format(date_get_minute(_d), 2, 0), " ", "0");
    date_set_timezone(_tz);
    return _r;
}

/// "Mon"
function demo_weekday(_time)
{
    static _names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
    var _tz = date_get_timezone();
    date_set_timezone(timezone_local);
    var _r = _names[date_get_weekday(health_time_to_date(_time + 0.002))];
    date_set_timezone(_tz);
    return _r;
}

/// The egg: it cracks as the steps of the day come in, and a chick looks out at the goal
function demo_egg(_x, _y, _r, _part)
{
    var _open = _part >= 1;
    var _rock = _open ? 0 : sin(current_time / 180) * 0.05 * clamp(_part, 0, 1) * _r;
    draw_set_colour(#d8cfbd);
    draw_ellipse(_x - _r * 0.75, _y + _r * 0.92, _x + _r * 0.75, _y + _r * 1.12, false);
    if (_open)
    {
        var _hop = abs(sin(current_time / 220)) * _r * 0.12;
        draw_set_colour(#ffd34d);
        draw_circle(_x, _y - _r * 0.15 - _hop, _r * 0.62, false);
        draw_set_colour(#26313b);
        draw_circle(_x - _r * 0.22, _y - _r * 0.28 - _hop, _r * 0.07, false);
        draw_circle(_x + _r * 0.22, _y - _r * 0.28 - _hop, _r * 0.07, false);
        draw_set_colour(#f08a24);
        draw_triangle(_x - _r * 0.12, _y - _r * 0.16 - _hop, _x + _r * 0.12, _y - _r * 0.16 - _hop, _x, _y + _r * 0.02 - _hop, false);
    }
    draw_set_colour(#fff8ea);
    if (!_open) draw_ellipse(_x - _r * 0.78 + _rock, _y - _r, _x + _r * 0.78 + _rock, _y + _r, false);
    else
    {
        // the lower half of the shell, with a zigzag edge
        draw_primitive_begin(pr_trianglefan);
        draw_vertex(_x, _y + _r * 0.6);
        for (var _i = 0; _i <= 24; _i++)
        {
            var _a = pi * _i / 24;
            draw_vertex(_x + cos(_a) * _r * 0.78, _y + sin(_a) * _r);
        }
        for (var _i = 1; _i <= 8; _i++) draw_vertex(_x - _r * 0.78 + _r * 1.56 * _i / 8, _y + ((_i % 2 == 1) ? _r * 0.2 : 0));
        draw_primitive_end();
    }
    draw_set_colour(#b9a98a);
    if (!_open)
    {
        var _n = floor(clamp(_part, 0, 1) * 8);
        for (var _i = 0; _i < _n; _i++)
        {
            var _x1 = _x + _rock - _r * 0.6 + _r * 0.15 * _i;
            var _up = (_i % 2 == 0) ? 0.12 : -0.08;
            draw_line_width(_x1, _y - _r * _up, _x1 + _r * 0.15, _y + _r * _up, 4);
        }
    }
    draw_set_colour(c_white);
}
