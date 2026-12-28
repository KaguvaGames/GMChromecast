/// Autotest. Everywhere: the answers without a TV, then everything against the simulated TV. On a computer and in a browser:
/// also the receiver page on this computer (tools/ start a browser for it). In a browser with ?chromecast_mock=1: the code for
/// Google's Cast SDK against a stand-in. Nothing here looks for TVs in the network or talks to one.
/// Results: the screen, the debug output ("GMChromecast: ...") and gmchromecast_autotest_log.txt in the save folder.
#macro TV_LOG_FILE "gmchromecast_autotest_log.txt"
#macro TV_PAGE_FILE "gmchromecast_autotest_page.txt"

passed = 0; failed = 0; skipped = 0;
lines = [];
done = false;
step_index = 0;
step_start = current_time;
fresh = true;                   // first call of a step
started_at = current_time;
if (file_exists(TV_LOG_FILE)) file_delete(TV_LOG_FILE);
if (file_exists(TV_PAGE_FILE)) file_delete(TV_PAGE_FILE);
obj_tv_app.stop();
obj_tv_app.try_until = 0;

web = os_browser != browser_not_a_browser;
desktop = !web && (os_type == os_windows || os_type == os_macosx || os_type == os_linux);

log = function(_s)
{
    show_debug_message("GMChromecast: " + _s);
    array_push(lines, _s);
    var _f = file_text_open_append(TV_LOG_FILE);
    if (_f >= 0) { file_text_write_string(_f, _s); file_text_writeln(_f); file_text_close(_f); }
};
check = function(_ok, _what)
{
    if (_ok) passed++; else failed++;
    log((_ok ? "PASS " : "FAIL ") + _what);
    return _ok;
};
skip = function(_what) { skipped++; log("SKIP " + _what); };
equal = function(_got, _want, _what) { return check(_got == _want, _what + (_got == _want ? "" : " (got " + string(_got) + ", want " + string(_want) + ")")); };
near = function(_got, _want, _tol, _what) { return check(abs(_got - _want) <= _tol, _what + (abs(_got - _want) <= _tol ? "" : " (got " + string(_got) + ", want " + string(_want) + ")")); };
step_frames = 0;
/// Seconds in this step; on a computer too slow for 60 frames a second, time runs with the frames
waited = function() { return min((current_time - step_start) / 1000, step_frames / 60); };
real_time = function() { return (current_time - step_start) / 1000; };

events = [];
listen = function(_e) { if (instance_exists(obj_tv_tests)) array_push(obj_tv_tests.events, _e); };
find_event = function(_type)
{
    for (var _i = 0; _i < array_length(events); _i++) if (events[_i].type == _type) return events[_i];
    return undefined;
};
/// The page's answer to ping number _n; its "ready" may come in between
find_pong = function(_n)
{
    for (var _i = 0; _i < array_length(events); _i++)
        if (events[_i].type == ChromecastEvent.MessageReceived && is_struct(events[_i].data) && events[_i].data[$ "n"] == _n) return events[_i];
    return undefined;
};
count_events = function(_type)
{
    var _n = 0;
    for (var _i = 0; _i < array_length(events); _i++) if (events[_i].type == _type) _n++;
    return _n;
};
answers = [];                   // { name, r } in the order they came
answer = function(_name) { return method({ name: _name }, function(_r) { if (instance_exists(obj_tv_tests)) array_push(obj_tv_tests.answers, { name: name, r: _r }); }); };
answered = function(_name)
{
    for (var _i = 0; _i < array_length(answers); _i++) if (answers[_i].name == _name) return answers[_i].r;
    return undefined;
};
/// Every name got exactly one answer with this code
answers_are = function(_names, _code, _what)
{
    for (var _i = 0; _i < array_length(_names); _i++)
    {
        var _n = 0, _r = undefined;
        for (var _k = 0; _k < array_length(answers); _k++) if (answers[_k].name == _names[_i]) { _n++; _r = answers[_k].r; }
        check(_n == 1 && _r.code == _code && _r.success == (_code == ChromecastError.Ok) && (_r.error == "") == (_code == ChromecastError.Ok),
            _what + ": " + _names[_i] + " answers once with " + string(_code) + (_n == 1 ? "" : " (" + string(_n) + " answers)") + (_n == 1 && _r.code != _code ? " (got " + string(_r) + ")" : ""));
    }
};
clear = function() { events = []; answers = []; };
received = [];                  // what the simulated receiver got
receiver = function(_text) { if (instance_exists(obj_tv_tests)) array_push(obj_tv_tests.received, _text); };
page_url = "";

steps = [];
step = function(_f) { array_push(steps, method(id, _f)); };

// ---------------------------------------------------------------------------------------------------- without a TV
step(function()
{
    if (fresh)
    {
        log("GMChromecast " + GMCHROMECAST_VERSION + ", " + chromecast_get_version() + ", os " + string(os_type) + ", browser " + string(os_browser));
        equal(chromecast_is_initialized(), false, "before init: not initialized");
        equal(chromecast_get_state(), ChromecastState.NotReady, "before init: state NotReady");
        equal(chromecast_picker_show(), ChromecastError.NotInitialized, "before init: picker");
        equal(chromecast_button_show(0, 0, 10, 10), ChromecastError.NotInitialized, "before init: button");
        equal(chromecast_discovery_start(), ChromecastError.NotInitialized, "before init: discovery");
        equal(array_length(chromecast_devices_get()), 0, "before init: no devices");
        equal(chromecast_get_device(), undefined, "before init: no device");
        equal(chromecast_media_get_status().state, ChromecastMedia.None, "before init: no media");
        equal(chromecast_simulation_is_enabled(), false, "before init: no simulated TV");
        equal(chromecast_simulation_page_open(), "", "before init: no page");
        chromecast_shutdown();
        check(true, "before init: shutdown does nothing");
        equal(chromecast_connect("x", answer("connect")), ChromecastError.NotInitialized, "before init: connect");
        equal(chromecast_disconnect(true, answer("disconnect")), ChromecastError.NotInitialized, "before init: disconnect");
        equal(chromecast_message_send("x", answer("message")), ChromecastError.NotInitialized, "before init: message");
        equal(chromecast_media_load("https://example.com/a.mp4", {}, answer("load")), ChromecastError.NotInitialized, "before init: media_load");
        chromecast_media_play(answer("play")); chromecast_media_pause(answer("pause")); chromecast_media_stop(answer("stop"));
        chromecast_media_seek(1, answer("seek")); chromecast_volume_set(1, answer("volume")); chromecast_mute_set(true, answer("mute"));
        equal(array_length(answers), 0, "callbacks never come inside the call");
        check(chromecast_last_error() != "", "last_error says why");
    }
    if (waited() < 0.5) return false;
    answers_are(["connect", "disconnect", "message", "load", "play", "pause", "stop", "seek", "volume", "mute"], ChromecastError.NotInitialized, "before init");
    return true;
});
step(function()
{
    if (desktop)
    {
        equal(chromecast_is_supported(), false, "no Google Cast on a computer");
        equal(chromecast_get_features(), 0, "no features without the simulated TV");
        equal(chromecast_init(), ChromecastError.NotSupported, "init answers NotSupported");
        check(string_pos("simulate", chromecast_last_error()) > 0, "and says what to do instead");
        equal(chromecast_is_initialized(), false, "and leaves nothing running");
    }
    equal(chromecast_init({ simulate: true, app_id: "" }), ChromecastError.InvalidArgument, "init: empty app_id");
    equal(chromecast_init({ simulate: true, channel: "tv" }), ChromecastError.InvalidArgument, "init: channel without urn:x-cast:");
    clear();
    equal(chromecast_init({ simulate: true }, listen), ChromecastError.Ok, "init with the simulated TV");
    equal(chromecast_init({ simulate: true }), ChromecastError.AlreadyInitialized, "a second init");
    equal(chromecast_simulation_is_enabled(), true, "the simulated TV is on");
    check(string_pos("simulated", chromecast_get_version()) > 0, "version: " + chromecast_get_version());
    check(chromecast_has(ChromecastFeature.Picker) && chromecast_has(ChromecastFeature.DeviceList) && chromecast_has(ChromecastFeature.Messages)
        && chromecast_has(ChromecastFeature.Media) && chromecast_has(ChromecastFeature.Volume) && chromecast_has(ChromecastFeature.Resume), "the simulated TV can do everything");
    equal(chromecast_has(ChromecastFeature.Screen), false, "but has no screen to draw on");
    equal(chromecast_get_state(), ChromecastState.NoDevices, "no TV found yet");
    equal(count_events(ChromecastEvent.StateChanged), 1, "one StateChanged");
    equal(chromecast_message_send("x"), ChromecastError.NotConnected, "message without a session");
    equal(chromecast_disconnect(), ChromecastError.NotConnected, "disconnect without a session");
    equal(chromecast_button_show(0, 0, 0, 10), ChromecastError.InvalidArgument, "button without a size");
    equal(chromecast_button_show(10, 10, 64, 64), ChromecastError.Ok, "button_show");
    equal(chromecast_button_hide(), ChromecastError.Ok, "button_hide");
    return true;
});

// ------------------------------------------------------------------------------------------------ finding and connecting
step(function()
{
    if (fresh) { clear(); equal(chromecast_discovery_start(), ChromecastError.Ok, "discovery_start"); }
    var _e = find_event(ChromecastEvent.DevicesChanged);
    if (_e == undefined && waited() < 2) return false;
    check(_e != undefined && array_length(_e.devices) == 2 && _e.devices[0].device_id != "" && _e.devices[0].name != "", "DevicesChanged with two TVs");
    equal(chromecast_get_state(), ChromecastState.Available, "state Available");
    var _list = chromecast_devices_get();
    _list[0].name = "changed";
    check(chromecast_devices_get()[0].name != "changed", "devices_get gives a copy");
    equal(chromecast_discovery_stop(), ChromecastError.Ok, "discovery_stop");
    return true;
});
step(function()
{
    if (fresh)
    {
        clear();
        equal(chromecast_connect("", answer("empty")), ChromecastError.InvalidArgument, "connect with an empty ID");
        equal(chromecast_connect("nobody", answer("nobody")), ChromecastError.Ok, "connect with a wrong ID is accepted");
        equal(chromecast_connect("nobody", answer("second")), ChromecastError.Busy, "a second connect meanwhile");
    }
    if (waited() < 0.6) return false;
    answers_are(["empty"], ChromecastError.InvalidArgument, "connect");
    answers_are(["nobody"], ChromecastError.DeviceNotFound, "connect");
    answers_are(["second"], ChromecastError.Busy, "connect");
    equal(chromecast_get_state(), ChromecastState.Available, "state is Available again");
    return true;
});
step(function()
{
    if (fresh) { clear(); equal(chromecast_connect(chromecast_devices_get()[0].device_id, answer("connect")), ChromecastError.Ok, "connect"); }
    if (answered("connect") == undefined && waited() < 3) return false;
    answers_are(["connect"], ChromecastError.Ok, "connect");
    equal(chromecast_get_state(), ChromecastState.Connected, "state Connected");
    equal(chromecast_is_connected(), true, "is_connected");
    equal(chromecast_get_device().name, "Living room (simulated)", "get_device");
    var _ok = array_length(events) >= 3 && events[0].type == ChromecastEvent.StateChanged && events[0].state == ChromecastState.Connecting
        && events[1].type == ChromecastEvent.StateChanged && events[1].state == ChromecastState.Connected && events[1].previous == ChromecastState.Connecting
        && events[2].type == ChromecastEvent.SessionStarted && events[2].device.name == "Living room (simulated)";
    check(_ok, "events: Connecting, Connected, SessionStarted" + (_ok ? "" : " " + string(events)));
    equal(chromecast_connect("nobody"), ChromecastError.Busy, "connect while connected");
    return true;
});

// ------------------------------------------------------------------------------------------------------------- messages
step(function()
{
    if (fresh)
    {
        clear();
        received = [];
        chromecast_simulation_set_receiver(receiver);
        equal(chromecast_message_send({ type: "state", list: [1, 2.5, "ñ 日本 🎲"], flag: true }, answer("struct")), ChromecastError.Ok, "send a struct");
        equal(chromecast_message_send("plain \"text\"\n", answer("text")), ChromecastError.Ok, "send a text");
        equal(chromecast_message_send([1, 2], answer("array")), ChromecastError.Ok, "send an array");
        equal(chromecast_message_send(5, answer("number")), ChromecastError.InvalidArgument, "a number is no message");
        equal(chromecast_message_send(string_repeat("x", 65537), answer("long")), ChromecastError.TooLarge, "65537 bytes are too many");
        equal(chromecast_message_send(string_repeat("x", 65536), answer("full")), ChromecastError.Ok, "65536 bytes are not");
        chromecast_simulation_reply({ type: "hello", n: 3 });
        chromecast_simulation_reply("not json {");
    }
    if (waited() < 0.6) return false;
    answers_are(["struct", "text", "array", "full"], ChromecastError.Ok, "message");
    answers_are(["number"], ChromecastError.InvalidArgument, "message");
    answers_are(["long"], ChromecastError.TooLarge, "message");
    if (equal(array_length(received), 4, "the receiver got 4 messages"))
    {
        var _s = json_parse(received[0]);
        check(_s.type == "state" && _s.list[1] == 2.5 && _s.list[2] == "ñ 日本 🎲", "the struct arrived as JSON, in order");
        equal(received[1], "plain \"text\"\n", "the text arrived unchanged");
        equal(string_length(received[3]), 65536, "the long one arrived whole");
    }
    if (equal(count_events(ChromecastEvent.MessageReceived), 2, "two messages from the receiver"))
    {
        var _a = find_event(ChromecastEvent.MessageReceived), _b = events[array_length(events) - 1];
        check(is_struct(_a.data) && _a.data.type == "hello" && _a.data.n == 3 && _a.channel == CHROMECAST_DEFAULT_CHANNEL, "JSON comes as a struct");
        check(_b.data == undefined && _b.text == "not json {", "other text as text, with data undefined");
    }
    return true;
});

// ---------------------------------------------------------------------------------------------------------------- media
step(function()
{
    if (fresh)
    {
        clear();
        chromecast_media_play(answer("early"));
        equal(chromecast_media_load("video.mp4", {}, answer("local")), ChromecastError.InvalidArgument, "a file name is no address");
        equal(chromecast_media_load("https://example.com/a.mp3?x=1", { title: "Song", position: 10 }, answer("load")), ChromecastError.Ok, "media_load");
        equal(__chromecast_content_type("https://example.com/a.mp3?x=1"), "audio/mpeg", "content type from the address");
    }
    if (waited() < 1) return false;
    answers_are(["early"], ChromecastError.NoMedia, "play without media");
    answers_are(["local"], ChromecastError.InvalidArgument, "media_load");
    answers_are(["load"], ChromecastError.Ok, "media_load");
    var _m = chromecast_media_get_status();
    check(_m.state == ChromecastMedia.Playing && _m.title == "Song" && _m.duration == 60 && _m.url == "https://example.com/a.mp3?x=1", "playing: " + string(_m));
    var _real = (current_time - step_start) / 1000;
    check(_m.position > 10.5 && _m.position <= 10.1 + _real, "the position runs on by itself (" + string(_m.position) + " after " + string(_real) + " s)");
    return true;
});
step(function()
{
    if (fresh) { clear(); held = -1; chromecast_media_pause(answer("pause")); }
    if (held < 0 && waited() > 0.3) held = chromecast_media_get_status().position;
    if (waited() < 0.5) return false;
    answers_are(["pause"], ChromecastError.Ok, "media");
    equal(chromecast_media_get_status().state, ChromecastMedia.Paused, "paused");
    near(chromecast_media_get_status().position, held, 0.001, "and the position stands still");
    return true;
});
step(function()
{
    if (fresh) { clear(); chromecast_media_seek(59.5, answer("seek")); chromecast_media_play(answer("play")); }
    if (waited() < 1) return false;
    answers_are(["seek", "play"], ChromecastError.Ok, "media");
    var _e = events[array_length(events) - 1];
    check(_e.type == ChromecastEvent.MediaStatus && _e.status.state == ChromecastMedia.Ended && _e.status.position == 60, "the end comes as an event: " + string(_e));
    return true;
});
step(function()
{
    if (fresh) { clear(); chromecast_media_stop(answer("stop")); chromecast_volume_set(1.7, answer("loud")); chromecast_mute_set(true, answer("mute")); }
    if (waited() < 0.5) return false;
    answers_are(["stop", "loud", "mute"], ChromecastError.Ok, "stop and volume");
    equal(chromecast_media_get_status().state, ChromecastMedia.None, "nothing loaded any more");
    equal(count_events(ChromecastEvent.VolumeChanged), 1, "volume 1 was no change, mute was one");
    equal(chromecast_mute_get(), true, "muted");
    clear();
    chromecast_volume_set(0.25);
    return true;
});
step(function()
{
    if (waited() < 0.4) return false;
    var _e = find_event(ChromecastEvent.VolumeChanged);
    check(_e != undefined && _e.volume == 0.25 && _e.muted == true && chromecast_volume_get() == 0.25, "VolumeChanged: 0.25");
    return true;
});

// ------------------------------------------------------------------------------------------------------ when things go wrong
step(function()
{
    if (fresh) { clear(); chromecast_simulation_set_connection(false); }
    if (waited() < 0.3) return false;
    equal(chromecast_get_state(), ChromecastState.Suspended, "connection lost: Suspended");
    equal(count_events(ChromecastEvent.SessionSuspended), 1, "SessionSuspended");
    equal(chromecast_message_send("x"), ChromecastError.NotConnected, "no messages meanwhile");
    check(chromecast_get_device() != undefined, "the device is still known");
    return true;
});
step(function()
{
    if (fresh) { clear(); chromecast_simulation_set_connection(true); }
    if (waited() < 0.3) return false;
    equal(chromecast_get_state(), ChromecastState.Connected, "connection back: Connected");
    equal(count_events(ChromecastEvent.SessionResumed), 1, "SessionResumed");
    equal(count_events(ChromecastEvent.SessionStarted), 0, "and no SessionStarted");
    return true;
});
step(function()
{
    if (fresh)
    {
        clear();
        chromecast_simulation_fail_next(ChromecastError.NetworkError);
        chromecast_message_send("x", answer("failing"));
        chromecast_message_send("y", answer("next"));
        __chromecast_request("slow", answer("slow"), 0.2);
    }
    if (waited() < 0.6) return false;
    answers_are(["failing"], ChromecastError.NetworkError, "fail_next");
    answers_are(["next"], ChromecastError.Ok, "only the next one");
    answers_are(["slow"], ChromecastError.Timeout, "a request without an answer");
    return true;
});
step(function()
{
    if (fresh)
    {
        clear();
        equal(chromecast_disconnect(true, answer("leave")), ChromecastError.Ok, "disconnect");
        equal(chromecast_disconnect(true, answer("again")), ChromecastError.Busy, "a second disconnect meanwhile");
    }
    if (answered("leave") == undefined && waited() < 2) return false;
    answers_are(["leave"], ChromecastError.Ok, "disconnect");
    answers_are(["again"], ChromecastError.Busy, "disconnect");
    var _e = find_event(ChromecastEvent.SessionEnded);
    check(_e != undefined && _e.code == ChromecastError.Ok && _e.device.name == "Living room (simulated)", "SessionEnded with the device");
    equal(chromecast_get_state(), ChromecastState.Available, "state Available");
    equal(chromecast_get_device(), undefined, "no device");
    return true;
});
step(function()
{
    if (fresh) { clear(); chromecast_simulation_fail_next(ChromecastError.ReceiverError); chromecast_connect(chromecast_devices_get()[1].device_id, answer("connect")); }
    if (answered("connect") == undefined && waited() < 2) return false;
    answers_are(["connect"], ChromecastError.ReceiverError, "a receiver that does not start");
    var _e = find_event(ChromecastEvent.SessionFailed);
    check(_e != undefined && _e.code == ChromecastError.ReceiverError && _e.error != "", "SessionFailed");
    equal(chromecast_get_state(), ChromecastState.Available, "state Available");
    return true;
});
step(function()
{
    if (fresh) { clear(); equal(chromecast_picker_show(), ChromecastError.Ok, "the picker (the simulated one takes the first TV)"); }
    if (chromecast_get_state() != ChromecastState.Connected && waited() < 2) return false;
    equal(count_events(ChromecastEvent.SessionStarted), 1, "SessionStarted");
    // shutdown with requests on their way
    clear();
    chromecast_message_send("x", answer("on its way"));
    chromecast_disconnect(true, answer("leaving"));
    chromecast_shutdown();
    answers_are(["on its way", "leaving"], ChromecastError.Cancelled, "shutdown");
    equal(chromecast_get_state(), ChromecastState.NotReady, "state NotReady");
    clear();
    equal(chromecast_init({ simulate: true }), ChromecastError.Ok, "init again at once");
    return true;
});
step(function()
{
    if (waited() < 0.6) return false;
    equal(array_length(answers), 0, "no second answers after shutdown");
    equal(chromecast_get_state(), ChromecastState.NoDevices, "nothing left over from the session before");
    // the listener outlives shutdown; without one, events wait for it
    chromecast_set_listener(undefined);
    clear();
    chromecast_discovery_start();
    return true;
});
step(function()
{
    if (waited() < 0.5) return false;
    equal(array_length(events), 0, "no events without a listener");
    chromecast_set_listener(listen);
    check(find_event(ChromecastEvent.DevicesChanged) != undefined, "they come with the new one");
    return true;
});

// ---------------------------------------------------------------------------------------------------------- the party game
step(function()
{
    var _g = party_new(3), _secret = "";
    for (var _i = 0; _i < 500 && !_g.over; _i++)
    {
        var _before = _g.turn, _card = _g.players[_before].hand[0];
        party_play(_g, 0);
        if (_g.cells[_card.cell] != _before) _secret = "the card was not played";
    }
    equal(_secret, "", "party game: a card takes its place");
    equal(_i, 3 * PARTY_ROUNDS, "party game: ends after " + string(PARTY_ROUNDS) + " rounds");
    var _text = json_stringify(party_public(_g));
    check(string_pos("hand", _text) == 0 && string_pos("points", _text) == 0, "what goes to the TV has no cards in it (" + string(string_length(_text)) + " bytes)");
    var _c = party_colour("#ff6b5e");
    check(colour_get_red(_c) == 255 && colour_get_green(_c) == 107 && colour_get_blue(_c) == 94, "party game: colours");
    var _line = party_new(2);
    _line.cells[0] = 0; _line.cells[1] = 0; _line.cells[2] = 0; _line.cells[9] = 0;
    check(party_line(_line, 1) && !party_line(_line, 9), "party game: three in a row");
    return true;
});

// ------------------------------------------------------------------------------ the receiver page, on this computer only
step(function()
{
    if (!fresh) return true;
    clear();
    page_url = chromecast_simulation_page_open(0);
    if (!desktop && !web)
    {
        check(page_url == "", "no page on a phone");
        return true;
    }
    if (!check(page_url != "", "page_open: " + (page_url != "" ? page_url : chromecast_last_error()))) return true;
    if (desktop)
    {
        check(string_pos("http://127.0.0.1:", page_url) == 1, "only on 127.0.0.1");
        var _f = file_text_open_write(TV_PAGE_FILE);    // tools/ open it in a browser
        file_text_write_string(_f, page_url);
        file_text_close(_f);
        equal(chromecast_simulation_page_open(0, "no_such_folder"), "", "a folder that is not there");
        page_url = chromecast_simulation_page_open(real(string_digits(string_delete(page_url, 1, 17))));
        check(page_url != "", "open again on the same port");
    }
    return true;
});
step(function()
{
    if (page_url == "") return true;
    if (!chromecast_simulation_page_is_connected() && real_time() < 120) return false;
    if (!check(chromecast_simulation_page_is_connected(), "a browser opened the page")) { page_url = ""; return true; }
    equal(find_event(ChromecastEvent.SimulatedPage).connected, true, "SimulatedPage");
    chromecast_picker_show();
    return true;
});
step(function()
{
    if (page_url == "") return true;
    if (!chromecast_is_connected() && waited() < 3) return false;
    clear();
    var _g = party_new(3);
    repeat (7) party_play(_g, 0);
    chromecast_message_send({ type: "state", state: party_public(_g) }, answer("state"));
    chromecast_message_send({ type: "ping", n: 41, text: "ñ 日本 🎲" });
    return true;
});
step(function()
{
    if (page_url == "") return true;
    var _e = find_pong(41);
    if ((_e == undefined || answered("state") == undefined) && real_time() < 40) return false;
    check(_e != undefined && is_struct(_e.data) && _e.data[$ "type"] == "pong" && _e.data.n == 41, "the page answers: " + (_e == undefined ? "nothing" : _e.text));
    check(_e != undefined && is_struct(_e.data) && _e.data[$ "view"] == "game" && _e.data[$ "round"] == "Round 3 of 8", "and shows the map");
    answers_are(["state"], ChromecastError.Ok, "page");
    clear();
    chromecast_message_send({ type: "text", text: string_repeat("long ", 12000) });
    chromecast_message_send({ type: "ping", n: 42 });
    return true;
});
step(function()
{
    if (page_url == "") return true;
    var _e = find_pong(42);
    if (_e == undefined && real_time() < 40) return false;     // a slow computer's browser takes seconds to lay it out
    check(_e != undefined && is_struct(_e.data) && _e.data[$ "n"] == 42 && _e.data[$ "view"] == "text",
        "60 KB arrive (" + string(real_time()) + " s" + (_e == undefined ? ", no answer)" : ", " + _e.text + ")"));
    // for the pictures of tools/
    var _g = party_new(3);
    repeat (16) party_play(_g, 0);
    chromecast_message_send({ type: "state", state: party_public(_g) });
    chromecast_media_load("https://example.com/film.mp4", { title: "Film" });
    return true;
});
step(function()
{
    if (page_url == "") return true;
    if (waited() < 4) return false;
    clear();
    chromecast_simulation_page_close();
    equal(chromecast_simulation_page_is_connected(), false, "page_close");
    return true;
});

// ------------------------------------------------------------------------ in a browser: the Cast code against the mock
step(function()
{
    chromecast_shutdown();
    clear();
    if (!web) return true;
    mock = string_pos("chromecast_mock=1", parameter_string(1) + parameter_string(2) + parameter_string(0)) > 0;
    chromecast_is_supported();      // starts loading
    return true;
});
step(function()
{
    if (!web || !mock) { if (web) skip("the Cast SDK: open the page with ?chromecast_mock=1"); return true; }
    if (!chromecast_is_supported() && waited() < 3) return false;
    equal(chromecast_is_supported(), true, "mock: supported");
    equal(chromecast_init({ app_id: "ABCD1234" }, listen), ChromecastError.Ok, "mock: init");
    equal(chromecast_has(ChromecastFeature.DeviceList), false, "mock: a browser has no device list");
    equal(chromecast_discovery_start(), ChromecastError.NotSupported, "mock: no discovery");
    equal(chromecast_connect("x", answer("connect")), ChromecastError.NotSupported, "mock: no connect");
    equal(chromecast_button_show(100, 100, 64, 64), ChromecastError.Ok, "mock: button");
    return true;
});
step(function()
{
    if (!web || !mock) return true;
    if (fresh) return false;
    if (waited() < 0.3) return false;
    equal(chromecast_get_state(), ChromecastState.Available, "mock: a TV is there");
    chromecast_button_hide();
    chromecast_picker_show();
    return true;
});
step(function()
{
    if (!web || !mock) return true;
    if (!chromecast_is_connected() && waited() < 3) return false;
    var _e = find_event(ChromecastEvent.SessionStarted);
    check(_e != undefined && _e.device.name == "Mock TV", "mock: SessionStarted");
    equal(chromecast_volume_get(), 0.5, "mock: the TV's volume");
    clear();
    chromecast_message_send({ type: "state", text: "ñ 日本 🎲" }, answer("message"));
    chromecast_media_play(answer("early"));
    chromecast_media_load("https://example.com/missing.mp4", {}, answer("missing"));
    chromecast_volume_set(0.2, answer("volume"));
    chromecast_mute_set(true, answer("mute"));
    return true;
});
step(function()
{
    if (!web || !mock) return true;
    if (waited() < 0.6) return false;
    answers_are(["message", "volume", "mute"], ChromecastError.Ok, "mock");
    answers_are(["early"], ChromecastError.NoMedia, "mock");
    answers_are(["missing"], ChromecastError.MediaError, "mock");
    var _e = find_event(ChromecastEvent.MessageReceived);
    check(_e != undefined && is_struct(_e.data) && _e.data.echo.text == "ñ 日本 🎲", "mock: the receiver's answer");
    near(chromecast_volume_get(), 0.2, 0.001, "mock: volume");
    equal(chromecast_mute_get(), true, "mock: muted");
    clear();
    chromecast_media_load("https://example.com/a.mp4", { title: "Film", position: 5 }, answer("load"));
    return true;
});
step(function()
{
    if (!web || !mock) return true;
    if (waited() < 0.6) return false;
    answers_are(["load"], ChromecastError.Ok, "mock");
    var _m = chromecast_media_get_status();
    check(_m.state == ChromecastMedia.Playing && _m.duration == 60 && _m.title == "Film" && _m.position >= 5 && _m.position <= 5.1 + (current_time - step_start) / 1000, "mock: playing " + string(_m));
    clear();
    chromecast_media_pause(answer("pause"));
    chromecast_media_seek(30, answer("seek"));
    return true;
});
step(function()
{
    if (!web || !mock) return true;
    if (fresh) return false;
    if (waited() < 0.4) return false;
    answers_are(["pause", "seek"], ChromecastError.Ok, "mock");
    near(chromecast_media_get_status().position, 30, 0.5, "mock: position after seek");
    clear();
    chromecast_message_send({ mock: "drop" });
    return true;
});
step(function()
{
    if (!web || !mock) return true;
    if (find_event(ChromecastEvent.SessionEnded) == undefined && waited() < 2) return false;
    var _e = find_event(ChromecastEvent.SessionEnded);
    check(_e != undefined && _e.code == ChromecastError.NetworkError, "mock: the TV went away");
    equal(chromecast_get_state(), ChromecastState.Available, "mock: Available again");
    clear();
    chromecast_picker_show();
    return true;
});
step(function()
{
    if (!web || !mock) return true;
    if (!chromecast_is_connected() && waited() < 3) return false;
    chromecast_message_send({ mock: "fail" });
    chromecast_message_send({ mock: "cancel" });
    return true;
});
step(function()
{
    if (!web || !mock) return true;
    if (fresh) { clear(); chromecast_disconnect(true, answer("leave")); return false; }
    if (answered("leave") == undefined && waited() < 2) return false;
    answers_are(["leave"], ChromecastError.Ok, "mock: disconnect");
    clear();
    chromecast_picker_show();       // the player closes it
    return true;
});
step(function()
{
    if (!web || !mock) return true;
    if (waited() < 0.5) return false;
    equal(array_length(events), 0, "mock: a closed picker is no event");
    chromecast_picker_show();       // this one fails
    return true;
});
step(function()
{
    if (!web || !mock) return true;
    var _e = find_event(ChromecastEvent.SessionFailed);
    if (_e == undefined && waited() < 2) return false;
    check(_e != undefined && _e.code == ChromecastError.ReceiverError, "mock: SessionFailed");
    equal(chromecast_get_state(), ChromecastState.Available, "mock: Available");
    chromecast_shutdown();
    return true;
});
// the demo itself, on the simulated TV, for a picture
step(function()
{
    if (!TV_AUTOTEST) return true;
    if (fresh) { obj_tv_app.start(true); obj_tv_app.current().picker_show(); }
    if (!obj_tv_app.connected() && waited() < 3) return false;
    equal(obj_tv_app.connected(), true, "the demo connects");
    return true;
});
mock = false;
held = -1;

// ------------------------------------------------------------------------------- configuration RealTV: a real TV
// Only in the RealTV configuration, on Android: finds the Cast devices in the Wi-Fi, connects to the first one with
// Google's Default Media Receiver, plays a 10-second public clip, pauses, seeks, changes the volume and mute a little and
// puts them back, then ends the session. It shows on that TV: run it only when the person at the TV wants it.
#macro TV_REAL_CLIP "https://test-videos.co.uk/vids/bigbuckbunny/mp4/h264/720/Big_Buck_Bunny_720_10s_5MB.mp4"
if (TV_REAL_TV)
{
    steps = [];
    real_device = undefined;
    vol0 = 0.5; mute0 = false;
    step(function()
    {
        log("GMChromecast " + GMCHROMECAST_VERSION + ", " + chromecast_get_version() + ", os " + string(os_type) + ", REAL TV test");
        if (!check(os_type == os_android && chromecast_is_supported(), "Google Cast is there (Android, Google Play services)")) { steps = []; return true; }
        equal(chromecast_init({}, listen), ChromecastError.Ok, "init with the Default Media Receiver");
        equal(chromecast_discovery_start(), ChromecastError.Ok, "discovery_start");
        return true;
    });
    step(function()
    {
        var _list = chromecast_devices_get();
        if ((array_length(_list) == 0 && real_time() < 60) || real_time() < 8) return false;   // a few seconds more for the others
        for (var _i = 0; _i < array_length(_list); _i++) log("device: " + string(_list[_i]));
        if (!check(array_length(_list) > 0, "a Cast device in the Wi-Fi (" + string(array_length(_list)) + ")")) { steps = []; return true; }
        equal(chromecast_get_state(), ChromecastState.Available, "state Available");
        real_device = _list[0];
        clear();
        equal(chromecast_connect(real_device.device_id, answer("connect")), ChromecastError.Ok, "connect to " + string(real_device[$ "name"]));
        return true;
    });
    step(function()
    {
        if (!chromecast_is_connected() && answered("connect") == undefined && real_time() < 45) return false;
        if (!chromecast_is_connected() && real_time() < 45) return false;
        answers_are(["connect"], ChromecastError.Ok, "real TV");
        var _e = find_event(ChromecastEvent.SessionStarted);
        check(_e != undefined, "SessionStarted" + (_e == undefined ? "" : ": " + string(_e.device)));
        if (!check(chromecast_is_connected(), "connected")) { steps = []; return true; }
        vol0 = chromecast_volume_get(); mute0 = chromecast_mute_get();
        log("the TV's volume " + string(vol0) + ", muted " + string(mute0));
        clear();
        equal(chromecast_media_load(TV_REAL_CLIP, { title: "GMChromecast test", subtitle: "Big Buck Bunny (Blender Foundation)" }, answer("load")), ChromecastError.Ok, "media_load");
        return true;
    });
    step(function()
    {
        var _m = chromecast_media_get_status();
        if (_m.state != ChromecastMedia.Playing && real_time() < 30) return false;
        answers_are(["load"], ChromecastError.Ok, "real TV");
        check(_m.state == ChromecastMedia.Playing, "playing: " + string(_m));
        return true;
    });
    step(function()
    {
        if (real_time() < 3) return false;
        clear();
        chromecast_media_pause(answer("pause"));
        return true;
    });
    step(function()
    {
        var _m = chromecast_media_get_status();
        if (_m.state != ChromecastMedia.Paused && real_time() < 10) return false;
        answers_are(["pause"], ChromecastError.Ok, "real TV");
        check(_m.state == ChromecastMedia.Paused, "paused at " + string(_m.position) + " s of " + string(_m.duration));
        clear();
        chromecast_media_seek(5, answer("seek"));
        return true;
    });
    step(function()
    {
        if (answered("seek") == undefined && real_time() < 10) return false;
        if (real_time() < 2) return false;
        answers_are(["seek"], ChromecastError.Ok, "real TV");
        near(chromecast_media_get_status().position, 5, 1, "position after seek");
        clear();
        chromecast_volume_set(max(0, vol0 - 0.05), answer("volume"));
        return true;
    });
    step(function()
    {
        if (abs(chromecast_volume_get() - max(0, vol0 - 0.05)) > 0.01 && real_time() < 8) return false;
        answers_are(["volume"], ChromecastError.Ok, "real TV");
        near(chromecast_volume_get(), max(0, vol0 - 0.05), 0.01, "the TV reports the new volume");
        clear();
        chromecast_volume_set(vol0, answer("volume back"));
        chromecast_mute_set(!mute0, answer("mute"));
        return true;
    });
    step(function()
    {
        if (chromecast_mute_get() == mute0 && real_time() < 8) return false;
        answers_are(["volume back", "mute"], ChromecastError.Ok, "real TV");
        equal(chromecast_mute_get(), !mute0, "the TV reports mute");
        clear();
        chromecast_mute_set(mute0, answer("mute back"));
        chromecast_message_send({ type: "ping", n: 1 }, answer("message"));
        return true;
    });
    step(function()
    {
        if ((answered("message") == undefined || chromecast_mute_get() != mute0) && real_time() < 10) return false;
        answers_are(["mute back"], ChromecastError.Ok, "real TV");
        equal(chromecast_mute_get(), mute0, "mute back as it was");
        near(chromecast_volume_get(), vol0, 0.01, "volume back as it was");
        var _r = answered("message");
        // the Default Media Receiver has no game channel: any one answer is right, it must not hang
        check(_r != undefined, "a message to the Default Media Receiver gets one answer" + (_r == undefined ? "" : ": " + string(_r.code) + " " + _r.error));
        chromecast_media_play(answer("play"));
        return true;
    });
    step(function()
    {
        var _m = chromecast_media_get_status();
        if (_m.state != ChromecastMedia.Ended && _m.state != ChromecastMedia.None && real_time() < 25) return false;
        answers_are(["play"], ChromecastError.Ok, "real TV");
        check(_m.state == ChromecastMedia.Ended || _m.state == ChromecastMedia.None, "the clip played to its end: " + string(_m));
        clear();
        chromecast_disconnect(true, answer("disconnect"));
        return true;
    });
    step(function()
    {
        if (find_event(ChromecastEvent.SessionEnded) == undefined && real_time() < 15) return false;
        check(find_event(ChromecastEvent.SessionEnded) != undefined, "SessionEnded");
        answers_are(["disconnect"], ChromecastError.Ok, "real TV");
        check(!chromecast_is_connected(), "not connected");
        chromecast_discovery_stop();
        chromecast_shutdown();
        return true;
    });
}

