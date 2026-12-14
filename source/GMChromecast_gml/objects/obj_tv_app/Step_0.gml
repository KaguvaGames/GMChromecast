fit();
if (!TV_AUTOTEST && try_until != 0 && !any_running())
{
    start(false);
    if (!any_running() && current_time > try_until)
    {
        // no TV support here: the simulated one
        try_until = 0;
        start(true);
    }
}
// the system's button, whenever the page, the window or the state changed
var _key = room_get_name(room) + string(display_get_gui_width()) + "," + string(display_get_gui_height()) + describe();
if (!TV_AUTOTEST && _key != button_key)
{
    button_key = _key;
    place_button();
}

if (wait > 0 && --wait == 0) room_goto(TV_AUTOTEST ? rm_tv_tests : rm_tv_menu);
if (keyboard_check_pressed(vk_escape) || keyboard_check_pressed(vk_backspace)) leave = true;
if (leave && wait == 0)
{
    leave = false;
    if (room != rm_tv_menu) room_goto(rm_tv_menu);
}
if (tour > 0) run_tour();
