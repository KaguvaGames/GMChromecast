if (done)
{
    // Autotest configuration: pictures of the demo, then the end
    if (TV_AUTOTEST && !TV_REAL_TV && ++step_index > 30) room_goto(rm_party);
    exit;
}
if (step_index >= array_length(steps))
{
    done = true;
    step_index = 0;
    log("RESULT " + string(passed) + " passed, " + string(failed) + " failed, " + string(skipped) + " skipped in "
        + string_format((current_time - started_at) / 1000, 1, 1) + " s");
    obj_tv_app.tour = TV_AUTOTEST && !TV_REAL_TV ? 1 : 0;
    if (!TV_AUTOTEST) obj_tv_app.try_until = current_time + 4000;   // the demo starts its TVs again
    exit;
}
var _finished = steps[step_index]();
fresh = false;
step_frames++;
if (_finished)
{
    step_index++;
    step_start = current_time;
    step_frames = 0;
    fresh = true;
}
