if (keyboard_check_pressed(vk_escape) && os_browser == browser_not_a_browser && os_type != os_ios) game_end();
if (!autotest) exit;

// the self-test: log every check as it comes, then pictures of the demo with made-up days
if (!is_undefined(tests))
{
    var _done = tests.step();
    for (; logged < array_length(tests.list); logged++)
    {
        var _c = tests.list[logged];
        log_line((_c.pass ? "PASS " : "FAIL ") + _c.name + ((_c.detail != "") ? $"  ({_c.detail})" : ""));
    }
    for (; info_logged < array_length(tests.info); info_logged++) log_line("INFO " + tests.info[info_logged]);
    if (!_done) exit;
    failed = tests.failed();
    total = array_length(tests.list);
    tests = undefined;
    health_pretend_start({ kinds: [0, 1, 2, 3, 4, 5, 6], write: true, seed: 3, now: health_day_start(0, 1781100000) + 79200 });
    health_request_permission([0, 1, 2, 3, 4, 5, 6], true, function(_r) { refresh(); });
    shot = 1;
    exit;
}
if (current_time < hold_until) exit;
shot_timer++;
if (shot >= 1 && shot <= 3)
{
    page = shot - 1;
    if (shot_timer == 60)
    {
        shot_name = ["1_today", "2_data", "3_access"][shot - 1];
        if (os_browser != browser_not_a_browser) { show_debug_message("GMHEALTH SHOT " + shot_name); hold_until = current_time + 2500; shot_name = ""; }
    }
    if (shot_timer > 70) { shot++; shot_timer = 0; }
}
else if (shot == 4)
{
    log_line($"checks: {total - failed} passed, {failed} failed, {total} total");
    log_line((failed == 0) ? "done RESULT=PASS" : "done RESULT=FAIL");
    shot = 5;
    shot_timer = 0;
}
else if (shot == 5 && shot_timer > 10)
{
    autotest = false;
    if (os_browser == browser_not_a_browser && os_type != os_ios) game_end();
}
