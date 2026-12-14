/// Starts the TVs, sends them the game's public state and goes from page to page. The same file in GMChromecast and GMAirPlay.
random_set_seed(floor(date_current_datetime() * 86400) mod 1000000);
leave = false;
wait = 2;           // frames before leaving the first room, so the window has its size
tvs = tv_backends();
running = array_create(array_length(tvs), false);
try_until = current_time + 4000;    // a browser knows only after a moment whether it can cast
state = undefined;  // what the TV shows: party_public()
on_message = undefined;
lines = [];         // the last events, for the remote page
button_key = "";
show_picture = false;
depth = -1000;      // the simulated TV's picture lies over every page
tour = 0;           // Autotest configuration: 1 and up after the tests, for pictures of the demo

note = function(_text)
{
    show_debug_message("TV: " + _text);
    array_push(lines, _text);
    if (array_length(lines) > 12) array_delete(lines, 0, 1);
};

/// Starts every TV that can start here; with _simulate, the simulated ones
start = function(_simulate)
{
    for (var _i = 0; _i < array_length(tvs); _i++)
    {
        if (running[_i]) continue;
        var _tv = tvs[_i], _supported = _tv.is_supported();
        if (!_simulate && !_supported) continue;
        var _listener = method({ tv: _tv }, function(_e) { if (instance_exists(obj_tv_app)) obj_tv_app.on_event(tv, _e); });
        var _start = _tv.start;
        running[_i] = _start(_simulate ? { simulate: true } : {}, _listener) == 0;
        note(running[_i] ? _tv.version() : _tv.last_error());
    }
};
stop = function()
{
    for (var _i = 0; _i < array_length(tvs); _i++) if (running[_i]) tvs[_i].stop();
    running = array_create(array_length(tvs), false);
};
any_running = function()
{
    for (var _i = 0; _i < array_length(tvs); _i++) if (running[_i]) return true;
    return false;
};
/// The TV in use: the connected one, or the first that runs
current = function()
{
    var _first = undefined;
    for (var _i = 0; _i < array_length(tvs); _i++)
    {
        if (!running[_i]) continue;
        if (tvs[_i].get_state() == 4) return tvs[_i];
        if (_first == undefined) _first = tvs[_i];
    }
    return _first;
};
connected = function()
{
    var _tv = current();
    return _tv != undefined && _tv.get_state() == 4;
};
describe = function()
{
    var _tv = current();
    if (_tv == undefined) return "No TV support here";
    var _device = _tv.get_device();
    switch (_tv.get_state())
    {
        case 1: return _tv.name + ": looking for a TV";
        case 2: return _tv.name + ": ready, choose a TV";
        case 3: return "Connecting...";
        case 4: return "On " + (_device != undefined && _device.name != "" ? _device.name : "the TV");
        case 5: return "Connection lost, trying again...";
    }
    return "";
};

/// The state goes out as a whole, so that a TV that joins or comes back late is right at once
show_state = function(_state)
{
    state = _state;
    send_state();
};
send_state = function()
{
    if (state == undefined) return;
    for (var _i = 0; _i < array_length(tvs); _i++)
        if (running[_i] && tvs[_i].get_state() == 4 && tvs[_i].message_send != undefined) tvs[_i].message_send({ type: "state", state: state });
};

on_event = function(_tv, _e)
{
    switch (_e.type)
    {
        case 1: note(string(array_length(_e.devices)) + " TV(s) found"); break;
        case 2: note("Connected to " + _e.device.name); send_state(); break;
        case 3: note("Connected again"); send_state(); break;
        case 4: note("Connection lost"); break;
        case 5: note("Disconnected" + (_e.error != "" ? ": " + _e.error : "")); break;
        case 6: note("Could not connect: " + _e.error); break;
        case 7:
            if (is_struct(_e.data) && _e.data[$ "type"] == "ready") send_state();
            else note("From the TV: " + _e.text);
            if (on_message != undefined) on_message(_e);
            break;
        case 10: note("Screen connected"); break;
        case 11: note("Screen disconnected"); break;
        case 12: if (_e.connected) { note("The simulated TV's page is open"); send_state(); } break;
    }
};

/// The buttons at the right end of the top bar
draw_tv_buttons = function(_right, _y)
{
    var _tv = current();
    if (_tv == undefined) return;
    if (_tv.get_state() >= 4)
    {
        if (ui_button(_right - 130, _y, 130, 64, "Leave TV")) _tv.disconnect();
        if (_tv.simulated() && _tv.picture != undefined)
        {
            if (ui_button(_right - 290, _y, 150, 64, show_picture ? "Hide the TV" : "See the TV")) show_picture = !show_picture;
        }
        else if (_tv.simulated() && _tv.page_open != undefined && os_type != os_android && os_type != os_ios && ui_button(_right - 290, _y, 150, 64, "See the TV"))
        {
            var _url = _tv.page_open();
            if (_url == "") note(_tv.last_error());
            else if (os_browser == browser_not_a_browser) url_open(_url);
        }
    }
    // a real TV has Google's or Apple's own button there (place_button)
    else if (_tv.simulated() && ui_button(_right - 130, _y, 130, 64, "TV")) _tv.picker_show();
    // a second screen the game was not put on by itself (macOS: it may be just a monitor)
    else if (!_tv.simulated() && _tv.screen_begin != undefined && array_length(_tv.devices_get()) > 0 && ui_button(_right - 250, _y, 160, 64, "Use screen 2"))
        _tv.connect(_tv.devices_get()[0].device_id);
};
/// Google and Apple ask games to use their own button. It lies over the game, at the same place on every page.
place_button = function()
{
    var _right = display_get_gui_width() - 12;
    for (var _i = 0; _i < array_length(tvs); _i++)
    {
        if (!running[_i] || tvs[_i].simulated()) continue;
        if (room == rm_tv_start || tvs[_i].get_state() >= 4) tvs[_i].button_hide();
        else
        {
            tvs[_i].button_show(_right - 64, 14 + ui_top(), 64, 64);
            _right -= 80;
        }
    }
};

fit = function()
{
    // the GUI and the game are the whole window, with a short side of 720 units
    var _w = max(1, window_get_width()), _h = max(1, window_get_height()), _k = 720 / min(_w, _h);
    if (surface_exists(application_surface) && (surface_get_width(application_surface) != _w || surface_get_height(application_surface) != _h))
        surface_resize(application_surface, _w, _h);
    display_set_gui_size(round(_w * _k), round(_h * _k));
};

run_tour = function()
{
    tour++;
    switch (tour)
    {
        case 90: with (obj_party) begin_game(3); break;
        case 110: repeat (7) with (obj_party) { chosen = 0; play(); } with (obj_party) { covered = false; chosen = 1; } break;
        case 118: show_picture = true; break;
        case 130: screen_save(string_lower(game_project_name) + "_autotest_demo_tv.png"); current().disconnect(); show_picture = false; break;
        case 160: screen_save(string_lower(game_project_name) + "_autotest_demo_phone.png"); room_goto(rm_tv_remote); break;
        case 180: current().picker_show(); break;
        case 230: current().media_load(REMOTE_FILM, { title: "Big Buck Bunny" }); break;
        case 260: screen_save(string_lower(game_project_name) + "_autotest_demo_remote.png"); break;
        case 270: show_debug_message(game_project_name + ": TOUR DONE"); if (os_browser == browser_not_a_browser) game_end(); break;
    }
};
