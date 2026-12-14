// GMChromecast: use a Chromecast or a TV with Google Cast as the game's second screen. This script is the public API;
// docs/GMChromecast.md explains it.
//
// Every function can be called on every platform. Functions that can fail return a ChromecastError at once (Ok = accepted);
// those with a callback call it exactly once, on a later frame, with
//     { success, code (ChromecastError), error (text, "" on success), sdk_code (the SDK's own number, or 0) }
// Everything else that happens comes as an event to the function given to chromecast_init or chromecast_set_listener.
//
// GMAirPlay has the same functions, events and values with the prefix airplay_.

#macro GMCHROMECAST_VERSION "1.0.0"
#macro CHROMECAST_DEFAULT_RECEIVER "CC1AD845"
#macro CHROMECAST_DEFAULT_CHANNEL "urn:x-cast:com.gamemaker.tv"
#macro CHROMECAST_MESSAGE_LIMIT 65536
#macro CHROMECAST_TIMEOUT 30

/// @ignore
function __chromecast_data() {
    static _d = {
        has_native: os_browser != browser_not_a_browser || os_type == os_windows || os_type == os_macosx || os_type == os_linux
            || os_type == os_android || os_type == os_ios,
        ready: false,
        epoch: 0,               // one per chromecast_init, so that late answers are ignored
        listener: undefined,
        early: [],              // events from before there was a listener
        last_error: "",
        requests: [],           // { rid, callback, name, timer }
        next_request: 1,
        connect_request: 0,
        disconnect_request: 0,
        app_id: "",
        channel: "",
        session: 0,             // 0 none, 1 connecting, 2 connected, 3 suspended
        found: false,           // a TV is in reach
        state: 0,
        devices: [],
        device: undefined,
        volume: 1,
        muted: false,
        media: undefined,
        media_time: 0,
        sim: undefined
    };
    return _d;
}

/// @ignore
function __chromecast_fail(_code, _text) {
    __chromecast_data().last_error = _text;
    return _code;
}

/// @ignore
function __chromecast_emit(_type, _event) {
    var _d = __chromecast_data();
    _event.type = _type;
    var _listener = _d.listener;
    if (_listener != undefined) _listener(_event);
    else if (array_length(_d.early) < 64) array_push(_d.early, _event);
}

/// @ignore
/// Registers a request; its callback is answered by __chromecast_answer, the time limit or chromecast_shutdown
function __chromecast_request(_name, _callback, _seconds) {
    var _d = __chromecast_data();
    var _r = { rid: _d.next_request++, callback: _callback, name: _name, timer: undefined };
    _r.timer = call_later(_seconds, time_source_units_seconds, method({ rid: _r.rid, name: _name, seconds: _seconds }, function() {
        __chromecast_answer(rid, ChromecastError.Timeout, name + ": no answer in " + string(seconds) + " seconds", 0, true);
    }));
    array_push(_d.requests, _r);
    return _r.rid;
}

/// @ignore
function __chromecast_answer(_rid, _code, _error = "", _sdk_code = 0, _from_timer = false) {
    var _d = __chromecast_data();
    for (var _i = 0; _i < array_length(_d.requests); _i++) {
        var _r = _d.requests[_i];
        if (_r.rid != _rid) continue;
        array_delete(_d.requests, _i, 1);
        if (!_from_timer) call_cancel(_r.timer);
        if (_d.connect_request == _rid) _d.connect_request = 0;
        if (_d.disconnect_request == _rid) _d.disconnect_request = 0;
        if (_code != ChromecastError.Ok) _d.last_error = _error;
        var _callback = _r.callback;
        if (is_callable(_callback)) _callback({ success: _code == ChromecastError.Ok, code: _code, error: _error, sdk_code: _sdk_code });
        return true;
    }
    return false;
}

/// @ignore
/// A call that can't be carried out: the callback still gets its one answer, on the next frame
function __chromecast_refuse(_code, _text, _callback) {
    if (is_callable(_callback)) {
        call_later(1, time_source_units_frames, method({ callback: _callback, code: _code, text: _text }, function() {
            var _f = callback;
            _f({ success: false, code: code, error: text, sdk_code: 0 });
        }));
    }
    return __chromecast_fail(_code, _text);
}

/// @ignore
/// Hands a command to the platform or to the simulated TV
function __chromecast_hand_over(_rid, _name, _params) {
    if (__chromecast_data().sim != undefined) {
        __chromecast_sim_command(_rid, _name, _params);
        return;
    }
    var _code = __chromecast_command(_rid, _name, json_stringify(_params));
    if (_code < 0) {
        call_later(1, time_source_units_frames, method({ rid: _rid, code: _code, name: _name }, function() {
            __chromecast_answer(rid, code, name + " is not possible here");
        }));
    }
}

/// @ignore
function __chromecast_do(_name, _params, _callback, _seconds = CHROMECAST_TIMEOUT) {
    __chromecast_hand_over(__chromecast_request(_name, _callback, _seconds), _name, _params);
    return ChromecastError.Ok;
}

/// @ignore
function __chromecast_guard(_connected) {
    var _d = __chromecast_data();
    if (!_d.ready) return __chromecast_fail(ChromecastError.NotInitialized, "call chromecast_init first");
    if (_connected && _d.session != 2) return __chromecast_fail(ChromecastError.NotConnected, "there is no TV connected");
    return ChromecastError.Ok;
}

/// @ignore
function __chromecast_update_state() {
    var _d = __chromecast_data();
    var _new = ChromecastState.NotReady;
    if (_d.ready) {
        switch (_d.session) {
            case 1: _new = ChromecastState.Connecting; break;
            case 2: _new = ChromecastState.Connected; break;
            case 3: _new = ChromecastState.Suspended; break;
            default: _new = _d.found ? ChromecastState.Available : ChromecastState.NoDevices;
        }
    }
    if (_new == _d.state) return;
    var _old = _d.state;
    _d.state = _new;
    __chromecast_emit(ChromecastEvent.StateChanged, { state: _new, previous: _old });
}

/// @ignore
function __chromecast_clear() {
    var _d = __chromecast_data();
    _d.session = 0;
    _d.found = false;
    _d.devices = [];
    _d.device = undefined;
    _d.media = undefined;
    _d.volume = 1;
    _d.muted = false;
}

/// @ignore
function __chromecast_no_media() {
    return { state: ChromecastMedia.None, position: 0, duration: 0, url: "", title: "", error: "" };
}

/// @ignore
/// Everything a platform or the simulated TV reports ends up here
function __chromecast_event(_e) {
    var _d = __chromecast_data();
    if (!_d.ready) return;
    switch (_e.e) {
        case "response":
            __chromecast_answer(_e.rid, _e.code, _e[$ "error"] ?? "", _e[$ "sdk"] ?? 0);
            break;
        case "found":
            _d.found = bool(_e.on);
            __chromecast_update_state();
            break;
        case "devices":
            _d.devices = _e.devices;
            _d.found = array_length(_d.devices) > 0;
            __chromecast_update_state();
            __chromecast_emit(ChromecastEvent.DevicesChanged, { devices: variable_clone(_d.devices) });
            break;
        case "session":
            __chromecast_session(_e);
            break;
        case "message":
            var _data = undefined;
            try { _data = json_parse(_e.text); } catch (_problem) { _data = undefined; }
            __chromecast_emit(ChromecastEvent.MessageReceived, { text: _e.text, data: _data, channel: _e.channel });
            break;
        case "media":
            _d.media = { state: _e.state, position: _e.position, duration: _e.duration, url: _e.url, title: _e.title, error: _e[$ "error"] ?? "" };
            _d.media_time = current_time;
            __chromecast_emit(ChromecastEvent.MediaStatus, { status: chromecast_media_get_status() });
            break;
        case "volume":
            if (_d.volume == _e.level && _d.muted == bool(_e.muted)) break;
            _d.volume = _e.level;
            _d.muted = bool(_e.muted);
            __chromecast_emit(ChromecastEvent.VolumeChanged, { volume: _d.volume, muted: _d.muted });
            break;
        case "page":
            if (_d.sim != undefined) _d.sim.page = bool(_e.on);
            __chromecast_emit(ChromecastEvent.SimulatedPage, { connected: bool(_e.on) });
            break;
        case "page_text":
            __chromecast_sim_page_text(_e.text);
            break;
    }
}

/// @ignore
function __chromecast_session(_e) {
    var _d = __chromecast_data();
    var _device = _e[$ "device"] ?? _d.device;
    var _code = _e[$ "code"] ?? ChromecastError.Ok, _error = _e[$ "error"] ?? "", _sdk = _e[$ "sdk"] ?? 0;
    switch (_e.kind) {
        case "connecting":
            _d.session = 1;
            _d.device = _device;
            __chromecast_update_state();
            break;
        case "started":
        case "resumed":
            if (_d.session == 2) break;
            if (_d.session != 3) _d.media = undefined;
            _d.session = 2;
            _d.device = _device;
            __chromecast_update_state();
            __chromecast_emit(_e.kind == "started" ? ChromecastEvent.SessionStarted : ChromecastEvent.SessionResumed, { device: _device });
            if (_d.connect_request != 0) __chromecast_answer(_d.connect_request, ChromecastError.Ok);
            break;
        case "suspended":
            if (_d.session != 2) break;
            _d.session = 3;
            __chromecast_update_state();
            __chromecast_emit(ChromecastEvent.SessionSuspended, { device: _device });
            break;
        case "ended":
        case "failed":
            var _connect = _d.connect_request, _disconnect = _d.disconnect_request;
            _d.session = 0;
            _d.device = undefined;
            _d.media = undefined;
            __chromecast_update_state();
            __chromecast_emit(_e.kind == "ended" ? ChromecastEvent.SessionEnded : ChromecastEvent.SessionFailed,
                { device: _device, code: _code, error: _error, sdk_code: _sdk });
            if (_connect != 0) __chromecast_answer(_connect, _code != ChromecastError.Ok ? _code : ChromecastError.Cancelled, _error != "" ? _error : "the session ended", _sdk);
            if (_disconnect != 0) __chromecast_answer(_disconnect, ChromecastError.Ok);
            break;
    }
}

// ---------------------------------------------------------------------------------------------------------------------
// Start and stop
// ---------------------------------------------------------------------------------------------------------------------

/// @function chromecast_init([options], [on_event])
/// @description Starts Google Cast. Call it once, early; nothing is shown and nothing is sent to a TV.
/// @param {Struct} [options]
///   app_id       the receiver's application ID. Default: the extension option "Receiver app ID"
///   channel      the namespace for messages, "urn:x-cast:..." (the same as in the receiver page)
///   resume       true (default): when the game is started again while the TV is still running it, join it again
///   stop_on_exit true (default): ending the session also closes the receiver on the TV
///   simulate     true: use the simulated TV instead of Google Cast (default false)
/// @param {Function} [on_event] function(event); see ChromecastEvent
/// @returns {Real} ChromecastError
function chromecast_init(_options = {}, _on_event = undefined) {
    var _d = __chromecast_data();
    if (_d.ready) return __chromecast_fail(ChromecastError.AlreadyInitialized, "chromecast_init was already called");
    var _simulate = bool(_options[$ "simulate"] ?? false);
    var _option_id = extension_get_option_value("GMChromecast", "app_id");
    var _app_id = _options[$ "app_id"] ?? (is_string(_option_id) && _option_id != "" ? _option_id : CHROMECAST_DEFAULT_RECEIVER);
    var _channel = _options[$ "channel"] ?? CHROMECAST_DEFAULT_CHANNEL;
    if (!is_string(_app_id) || _app_id == "") return __chromecast_fail(ChromecastError.InvalidArgument, "app_id is empty");
    if (!is_string(_channel) || string_pos("urn:x-cast:", _channel) != 1 || string_length(_channel) <= 11 || string_length(_channel) > 128)
        return __chromecast_fail(ChromecastError.InvalidArgument, "channel must start with \"urn:x-cast:\" and have at most 128 characters");
    if (!_simulate && !chromecast_is_supported()) {
        if (os_browser != browser_not_a_browser) return __chromecast_fail(ChromecastError.PlatformMissing, "this browser has no Google Cast (Chrome and Edge have it), or its script has not loaded yet");
        if (os_type == os_android) return __chromecast_fail(ChromecastError.PlatformMissing, "Google Play services is missing or too old on this device");
        return __chromecast_fail(ChromecastError.NotSupported, "there is no Google Cast on this platform: use { simulate: true } to build and test here");
    }
    if (is_callable(_on_event)) _d.listener = _on_event;
    _d.app_id = _app_id;
    _d.channel = _channel;
    _d.ready = true;
    _d.epoch++;
    __chromecast_clear();
    if (_simulate) __chromecast_sim_start();
    else {
        var _json = json_stringify({ app_id: _app_id, channel: _channel, resume: bool(_options[$ "resume"] ?? true), stop_on_exit: bool(_options[$ "stop_on_exit"] ?? true) });
        var _code = __chromecast_start(_json, __chromecast_receiver());
        if (_code != ChromecastError.Ok) {
            _d.ready = false;
            return __chromecast_fail(_code, "Google Cast could not be started");
        }
    }
    __chromecast_update_state();
    return ChromecastError.Ok;
}

/// @ignore
/// The one callback the platform gets
function __chromecast_receiver() {
    return method({ epoch: __chromecast_data().epoch }, function(_text) {
        if (epoch == __chromecast_data().epoch) __chromecast_event(json_parse(_text));
    });
}

/// @function chromecast_shutdown()
/// @description Leaves the TV and stops. Callbacks that still wait get Cancelled. chromecast_init can be called again (on
///   iOS with the same app_id only: Google's SDK takes it once per start of the game).
function chromecast_shutdown() {
    var _d = __chromecast_data();
    if (!_d.ready) return;
    if (_d.sim != undefined) __chromecast_sim_stop();
    else __chromecast_stop();
    for (var _i = 0; _i < 1000 && array_length(_d.requests) > 0; _i++)
        __chromecast_answer(_d.requests[0].rid, ChromecastError.Cancelled, "chromecast_shutdown was called");
    _d.ready = false;
    _d.epoch++;
    __chromecast_clear();
    __chromecast_update_state();
}

/// @function chromecast_is_initialized()
/// @returns {Bool}
function chromecast_is_initialized() { return __chromecast_data().ready; }

/// @function chromecast_is_supported()
/// @description Whether this device can cast: Android with Google Play services, iOS, Chrome and Edge. In a browser it can be
///   false for the first second, until Google's script has loaded.
/// @returns {Bool}
function chromecast_is_supported() { return __chromecast_data().has_native && __chromecast_is_supported(); }

/// @function chromecast_get_features()
/// @returns {Real} ChromecastFeature flags
function chromecast_get_features() {
    var _sim = __chromecast_data().sim != undefined;
    if (!_sim && !chromecast_is_supported()) return 0;
    var _all = ChromecastFeature.Picker | ChromecastFeature.Messages | ChromecastFeature.Media | ChromecastFeature.Volume | ChromecastFeature.Resume;
    if (_sim || os_browser == browser_not_a_browser) _all |= ChromecastFeature.DeviceList;
    return _all;
}

/// @function chromecast_has(feature)
/// @param {Real} feature ChromecastFeature
/// @returns {Bool}
function chromecast_has(_feature) { return (chromecast_get_features() & _feature) == _feature; }

/// @function chromecast_get_version()
/// @returns {String} for example "GMChromecast 1.0.0 (Cast Android 22.3.1)"
function chromecast_get_version() {
    var _d = __chromecast_data();
    return "GMChromecast " + GMCHROMECAST_VERSION + " (" + (_d.sim != undefined ? "simulated TV" : (_d.has_native ? __chromecast_get_platform() : "no Cast here")) + ")";
}

/// @function chromecast_last_error()
/// @returns {String} why the last call that failed did
function chromecast_last_error() { return __chromecast_data().last_error; }

/// @function chromecast_set_listener(on_event)
/// @param {Function} on_event function(event), or undefined. Events from before the first listener are kept (64) and come at once
function chromecast_set_listener(_on_event) {
    var _d = __chromecast_data(), _early = _d.early;
    _d.listener = is_callable(_on_event) ? _on_event : undefined;
    _d.early = [];
    if (_d.listener == undefined) return;
    for (var _i = 0; _i < array_length(_early); _i++) _on_event(_early[_i]);
}

// ---------------------------------------------------------------------------------------------------------------------
// Finding and choosing a TV
// ---------------------------------------------------------------------------------------------------------------------

/// @function chromecast_get_state()
/// @returns {Real} ChromecastState
function chromecast_get_state() { return __chromecast_data().state; }

/// @function chromecast_is_connected()
/// @returns {Bool}
function chromecast_is_connected() { return __chromecast_data().state == ChromecastState.Connected; }

/// @function chromecast_get_device()
/// @returns {Struct, Undefined} the TV of the session: { device_id, name, model }
function chromecast_get_device() {
    var _d = __chromecast_data();
    return _d.device == undefined ? undefined : variable_clone(_d.device);
}

/// @function chromecast_discovery_start()
/// @description Looks for TVs in the local network, for chromecast_devices_get. The Cast button and the picker do it by
///   themselves. iOS asks the player for the local network the first time: call it when the player wants to cast.
/// @returns {Real} ChromecastError
function chromecast_discovery_start() {
    var _g = __chromecast_guard(false);
    if (_g != ChromecastError.Ok) return _g;
    if (!chromecast_has(ChromecastFeature.DeviceList)) return __chromecast_fail(ChromecastError.NotSupported, "a browser keeps the list to itself: use the picker");
    return __chromecast_do("discovery_start", {}, undefined);
}

/// @function chromecast_discovery_stop()
/// @returns {Real} ChromecastError
function chromecast_discovery_stop() {
    var _g = __chromecast_guard(false);
    return _g != ChromecastError.Ok ? _g : __chromecast_do("discovery_stop", {}, undefined);
}

/// @function chromecast_devices_get()
/// @returns {Array<Struct>} the TVs found so far: { device_id, name, model }
function chromecast_devices_get() { return variable_clone(__chromecast_data().devices); }

/// @function chromecast_picker_show()
/// @description Opens Google's window to choose a TV; while connected, the one to see and leave it. In a browser, call it in
///   the step of a tap or click, or the browser refuses. The choice comes as events.
/// @returns {Real} ChromecastError
function chromecast_picker_show() {
    var _g = __chromecast_guard(false);
    return _g != ChromecastError.Ok ? _g : __chromecast_do("picker", {}, undefined, 3600);
}

/// @function chromecast_button_show(x, y, width, height)
/// @description Shows Google's own Cast button over the game, at a place in the GUI layer. Google's terms ask for this button on
///   every screen with something to cast. Call it again to move it.
/// @returns {Real} ChromecastError
function chromecast_button_show(_x, _y, _width, _height) {
    var _g = __chromecast_guard(false);
    if (_g != ChromecastError.Ok) return _g;
    if (_width <= 0 || _height <= 0) return __chromecast_fail(ChromecastError.InvalidArgument, "the button needs a size");
    // as parts of the window (0 to 1), so that every platform can use its own units
    var _p = application_get_position(), _ww = max(1, window_get_width()), _wh = max(1, window_get_height());
    var _kx = (_p[2] - _p[0]) / max(1, display_get_gui_width()), _ky = (_p[3] - _p[1]) / max(1, display_get_gui_height());
    return __chromecast_do("button", { left: (_p[0] + _x * _kx) / _ww, top: (_p[1] + _y * _ky) / _wh, width: _width * _kx / _ww, height: _height * _ky / _wh }, undefined);
}

/// @function chromecast_button_hide()
/// @returns {Real} ChromecastError
function chromecast_button_hide() {
    var _g = __chromecast_guard(false);
    return _g != ChromecastError.Ok ? _g : __chromecast_do("button_hide", {}, undefined);
}

/// @function chromecast_connect(device_id, [callback])
/// @description Connects to a TV of chromecast_devices_get and starts the receiver on it. Only after the player chose it.
/// @returns {Real} ChromecastError
function chromecast_connect(_device_id, _callback = undefined) {
    var _d = __chromecast_data();
    var _g = __chromecast_guard(false);
    if (_g != ChromecastError.Ok) return __chromecast_refuse(_g, _d.last_error, _callback);
    if (!chromecast_has(ChromecastFeature.DeviceList)) return __chromecast_refuse(ChromecastError.NotSupported, "a browser keeps the list to itself: use the picker", _callback);
    if (!is_string(_device_id) || _device_id == "") return __chromecast_refuse(ChromecastError.InvalidArgument, "device_id is empty", _callback);
    if (_d.session != 0 || _d.connect_request != 0) return __chromecast_refuse(ChromecastError.Busy, "there already is a session: chromecast_disconnect first", _callback);
    _d.connect_request = __chromecast_request("connect", _callback, CHROMECAST_TIMEOUT);
    __chromecast_hand_over(_d.connect_request, "connect", { device_id: _device_id });
    return ChromecastError.Ok;
}

/// @function chromecast_disconnect([stop], [callback])
/// @param {Bool} [stop] true (default): the receiver closes. false: the TV goes on, for other phones or for later
/// @param {Function} [callback]
/// @returns {Real} ChromecastError
function chromecast_disconnect(_stop = true, _callback = undefined) {
    var _d = __chromecast_data();
    var _g = __chromecast_guard(false);
    if (_g != ChromecastError.Ok) return __chromecast_refuse(_g, _d.last_error, _callback);
    if (_d.session == 0) return __chromecast_refuse(ChromecastError.NotConnected, "there is no TV connected", _callback);
    if (_d.disconnect_request != 0) return __chromecast_refuse(ChromecastError.Busy, "already disconnecting", _callback);
    _d.disconnect_request = __chromecast_request("disconnect", _callback, CHROMECAST_TIMEOUT);
    __chromecast_hand_over(_d.disconnect_request, "disconnect", { stop: bool(_stop) });
    return ChromecastError.Ok;
}

// ---------------------------------------------------------------------------------------------------------------------
// Messages with the receiver page
// ---------------------------------------------------------------------------------------------------------------------

/// @function chromecast_message_send(data, [callback])
/// @description Sends a struct or array (as JSON) or a string to the receiver. Up to 64 KB; a few a second, not one a frame.
///   Never send what only this player may see: everything that reaches the TV can be shown.
/// @returns {Real} ChromecastError
function chromecast_message_send(_data, _callback = undefined) {
    var _d = __chromecast_data();
    var _g = __chromecast_guard(true);
    if (_g != ChromecastError.Ok) return __chromecast_refuse(_g, _d.last_error, _callback);
    if (!is_string(_data) && !is_struct(_data) && !is_array(_data)) return __chromecast_refuse(ChromecastError.InvalidArgument, "a message is a string, a struct or an array", _callback);
    var _text = is_string(_data) ? _data : json_stringify(_data);
    if (string_byte_length(_text) > CHROMECAST_MESSAGE_LIMIT) return __chromecast_refuse(ChromecastError.TooLarge, "a message can have 64 KB", _callback);
    return __chromecast_do("message", { channel: _d.channel, text: _text }, _callback);
}

// ---------------------------------------------------------------------------------------------------------------------
// Media
// ---------------------------------------------------------------------------------------------------------------------

/// @function chromecast_media_load(url, [options], [callback])
/// @description Plays a video or a song on the TV, or shows a picture. The TV itself loads the address: it has to reach it.
/// @param {String} url
/// @param {Struct} [options] content_type ("video/mp4"; default: from the address), title, subtitle, image (address of a
///   picture), autoplay (true), position (0, in seconds), live (false)
/// @param {Function} [callback]
/// @returns {Real} ChromecastError
function chromecast_media_load(_url, _options = {}, _callback = undefined) {
    var _g = __chromecast_guard(true);
    if (_g != ChromecastError.Ok) return __chromecast_refuse(_g, __chromecast_data().last_error, _callback);
    if (!is_string(_url) || (string_pos("http://", _url) != 1 && string_pos("https://", _url) != 1))
        return __chromecast_refuse(ChromecastError.InvalidArgument, "the TV needs an http:// or https:// address", _callback);
    return __chromecast_do("media_load", {
        url: _url, content_type: _options[$ "content_type"] ?? __chromecast_content_type(_url),
        title: _options[$ "title"] ?? "", subtitle: _options[$ "subtitle"] ?? "", image: _options[$ "image"] ?? "",
        autoplay: bool(_options[$ "autoplay"] ?? true), position: max(0, _options[$ "position"] ?? 0), live: bool(_options[$ "live"] ?? false)
    }, _callback);
}

/// @ignore
function __chromecast_content_type(_url) {
    var _cut = string_pos("?", _url);
    switch (string_lower(filename_ext(_cut > 0 ? string_copy(_url, 1, _cut - 1) : _url))) {
        case ".mp3": return "audio/mpeg";
        case ".ogg": return "audio/ogg";
        case ".wav": return "audio/wav";
        case ".m4a": return "audio/mp4";
        case ".webm": return "video/webm";
        case ".m3u8": return "application/x-mpegurl";
        case ".mpd": return "application/dash+xml";
        case ".png": return "image/png";
        case ".jpg":
        case ".jpeg": return "image/jpeg";
    }
    return "video/mp4";
}

/// @ignore
function __chromecast_media_command(_name, _params, _callback) {
    var _d = __chromecast_data();
    var _g = __chromecast_guard(true);
    if (_g != ChromecastError.Ok) return __chromecast_refuse(_g, _d.last_error, _callback);
    if (_d.media == undefined || _d.media.state == ChromecastMedia.None) return __chromecast_refuse(ChromecastError.NoMedia, "nothing is loaded", _callback);
    return __chromecast_do(_name, _params, _callback);
}

/// @function chromecast_media_play([callback])
/// @returns {Real} ChromecastError
function chromecast_media_play(_callback = undefined) { return __chromecast_media_command("media_play", {}, _callback); }
/// @function chromecast_media_pause([callback])
/// @returns {Real} ChromecastError
function chromecast_media_pause(_callback = undefined) { return __chromecast_media_command("media_pause", {}, _callback); }
/// @function chromecast_media_stop([callback])
/// @returns {Real} ChromecastError
function chromecast_media_stop(_callback = undefined) { return __chromecast_media_command("media_stop", {}, _callback); }
/// @function chromecast_media_seek(seconds, [callback])
/// @returns {Real} ChromecastError
function chromecast_media_seek(_seconds, _callback = undefined) { return __chromecast_media_command("media_seek", { position: max(0, _seconds) }, _callback); }

/// @function chromecast_media_get_status()
/// @returns {Struct} { state (ChromecastMedia), position, duration (seconds; 0 = unknown or live), url, title, error }
function chromecast_media_get_status() {
    var _d = __chromecast_data();
    if (_d.media == undefined) return __chromecast_no_media();
    var _m = variable_clone(_d.media);
    if (_m.state == ChromecastMedia.Playing) {
        _m.position += (current_time - _d.media_time) / 1000;
        if (_m.duration > 0) _m.position = min(_m.position, _m.duration);
    }
    return _m;
}

// ---------------------------------------------------------------------------------------------------------------------
// Volume
// ---------------------------------------------------------------------------------------------------------------------

/// @function chromecast_volume_set(volume, [callback])
/// @description The TV's own volume, 0 to 1
/// @returns {Real} ChromecastError
function chromecast_volume_set(_volume, _callback = undefined) {
    var _g = __chromecast_guard(true);
    if (_g != ChromecastError.Ok) return __chromecast_refuse(_g, __chromecast_data().last_error, _callback);
    if (!is_numeric(_volume) || is_nan(_volume)) return __chromecast_refuse(ChromecastError.InvalidArgument, "volume is a number from 0 to 1", _callback);
    return __chromecast_do("volume", { level: clamp(_volume, 0, 1) }, _callback);
}

/// @function chromecast_volume_get()
/// @returns {Real} 0 to 1
function chromecast_volume_get() { return __chromecast_data().volume; }

/// @function chromecast_mute_set(muted, [callback])
/// @returns {Real} ChromecastError
function chromecast_mute_set(_muted, _callback = undefined) {
    var _g = __chromecast_guard(true);
    if (_g != ChromecastError.Ok) return __chromecast_refuse(_g, __chromecast_data().last_error, _callback);
    return __chromecast_do("mute", { on: bool(_muted) }, _callback);
}

/// @function chromecast_mute_get()
/// @returns {Bool}
function chromecast_mute_get() { return __chromecast_data().muted; }

// ---------------------------------------------------------------------------------------------------------------------
// The simulated TV: chromecast_init({ simulate: true }). Works on every platform, sends nothing into the network.
// On Windows, macOS and Linux, and in a browser, the receiver page can run in a browser on the same computer.
// ---------------------------------------------------------------------------------------------------------------------

/// @function chromecast_simulation_is_enabled()
/// @returns {Bool}
function chromecast_simulation_is_enabled() { return __chromecast_data().sim != undefined; }

/// @ignore
function __chromecast_sim_guard(_connected) {
    var _d = __chromecast_data();
    if (_d.sim == undefined) return __chromecast_fail(ChromecastError.NotInitialized, "the simulated TV is off");
    if (_connected && _d.session < 2) return __chromecast_fail(ChromecastError.NotConnected, "there is no TV connected");
    return ChromecastError.Ok;
}

/// @function chromecast_simulation_set_receiver(on_message)
/// @description What the simulated receiver does with a message: function(text). Answer with chromecast_simulation_reply
/// @returns {Real} ChromecastError
function chromecast_simulation_set_receiver(_on_message) {
    var _g = __chromecast_sim_guard(false);
    if (_g == ChromecastError.Ok) __chromecast_data().sim.receiver = is_callable(_on_message) ? _on_message : undefined;
    return _g;
}

/// @function chromecast_simulation_reply(data)
/// @description A message from the simulated receiver to the game
/// @returns {Real} ChromecastError
function chromecast_simulation_reply(_data) {
    var _g = __chromecast_sim_guard(true);
    if (_g == ChromecastError.Ok) __chromecast_sim_post({ e: "message", channel: __chromecast_data().channel, text: is_string(_data) ? _data : json_stringify(_data) });
    return _g;
}

/// @function chromecast_simulation_fail_next(code)
/// @description The next command fails with this ChromecastError
/// @returns {Real} ChromecastError
function chromecast_simulation_fail_next(_code) {
    var _g = __chromecast_sim_guard(false);
    if (_g == ChromecastError.Ok) __chromecast_data().sim.fail = _code;
    return _g;
}

/// @function chromecast_simulation_set_connection(on)
/// @description false: the Wi-Fi drops (the session is suspended). true: it comes back (resumed)
/// @returns {Real} ChromecastError
function chromecast_simulation_set_connection(_on) {
    var _g = __chromecast_sim_guard(true);
    if (_g == ChromecastError.Ok) __chromecast_sim_post({ e: "session", kind: _on ? "resumed" : "suspended" });
    return _g;
}

/// @function chromecast_simulation_page_open([port], [folder])
/// @description Serves the receiver page of an included folder on this computer only (127.0.0.1) and returns its address: open
///   it in a browser (url_open) and it is the simulated TV's screen. An HTML5 game opens the page in a window itself: call it
///   in the step of a click, or the browser blocks it.
/// @param {Real} [port] 8765; 0 = any free one
/// @param {String} [folder] "receiver"
/// @returns {String} the address, or "" (chromecast_last_error)
function chromecast_simulation_page_open(_port = 8765, _folder = "receiver") {
    var _d = __chromecast_data();
    if (__chromecast_sim_guard(false) != ChromecastError.Ok) return "";
    if (!_d.has_native) { __chromecast_fail(ChromecastError.NotSupported, "not on this platform"); return ""; }
    var _web = os_browser != browser_not_a_browser;
    var _path = _web ? "html5game/" + _folder : working_directory + _folder;
    var _result = __chromecast_command(0, "page_open", json_stringify({ port: _port, folder: _path }));
    if (_result < 0) {
        __chromecast_fail(_result, _result == ChromecastError.NotSupported ? "the page only runs on a computer or in a browser"
            : (_web ? "the browser blocked the window" : "port " + string(_port) + " is not free, or the folder is missing"));
        return "";
    }
    _d.sim.serving = true;
    return _web ? _path + "/index.html" : "http://127.0.0.1:" + string(_result) + "/index.html";
}

/// @function chromecast_simulation_page_close()
function chromecast_simulation_page_close() {
    var _d = __chromecast_data();
    if (_d.sim == undefined || !_d.sim.serving) return;
    _d.sim.serving = false;
    _d.sim.page = false;
    __chromecast_command(0, "page_close", "{}");
}

/// @function chromecast_simulation_page_is_connected()
/// @returns {Bool}
function chromecast_simulation_page_is_connected() {
    var _sim = __chromecast_data().sim;
    return _sim != undefined && _sim.page;
}

/// @ignore
function __chromecast_sim_start() {
    var _d = __chromecast_data();
    _d.sim = {
        devices: [{ device_id: "sim:living-room", name: "Living room (simulated)", model: "Simulated TV" },
                  { device_id: "sim:kitchen", name: "Kitchen (simulated)", model: "Simulated display" }],
        receiver: undefined, fail: 0, level: 1, muted: false, page: false, serving: false,
        media: __chromecast_no_media(), media_time: 0, media_timer: undefined
    };
    // only for the page's events: nothing of Google's SDK is touched
    if (_d.has_native) __chromecast_start("{\"simulate\":true}", __chromecast_receiver());
}

/// @ignore
function __chromecast_sim_stop() {
    var _d = __chromecast_data();
    if (_d.sim.media_timer != undefined) call_cancel(_d.sim.media_timer);
    chromecast_simulation_page_close();
    if (_d.has_native) __chromecast_stop();
    _d.sim = undefined;
}

/// @ignore
/// An event a moment later, like from a real TV
function __chromecast_sim_post(_event, _seconds = 0.05) {
    call_later(_seconds, time_source_units_seconds, method({ event: _event, epoch: __chromecast_data().epoch }, function() {
        if (epoch == __chromecast_data().epoch) __chromecast_event(event);
    }));
}

/// @ignore
function __chromecast_sim_to_page(_type, _content) {
    if (__chromecast_data().sim.page) __chromecast_command(0, "page_text", json_stringify({ text: json_stringify({ type: _type, content: _content }) }));
}

/// @ignore
/// From the receiver page (receiver.js): { type: "message", content: "text" }
function __chromecast_sim_page_text(_text) {
    var _d = __chromecast_data();
    if (_d.session != 2) return;
    var _m = undefined;
    try { _m = json_parse(_text); } catch (_problem) { return; }
    if (is_struct(_m) && _m[$ "type"] == "message" && is_string(_m[$ "content"])) __chromecast_event({ e: "message", channel: _d.channel, text: _m.content });
}

/// @ignore
function __chromecast_sim_media_position() {
    var _sim = __chromecast_data().sim;
    return min(_sim.media.duration, _sim.media.position + (_sim.media.state == ChromecastMedia.Playing ? (current_time - _sim.media_time) / 1000 : 0));
}

/// @ignore
function __chromecast_sim_media_set(_state, _position) {
    var _sim = __chromecast_data().sim, _m = _sim.media;
    _m.state = _state;
    _m.position = _position;
    _sim.media_time = current_time;
    if (_sim.media_timer != undefined) call_cancel(_sim.media_timer);
    _sim.media_timer = undefined;
    if (_state == ChromecastMedia.Playing) {
        _sim.media_timer = call_later(max(0.05, _m.duration - _position), time_source_units_seconds, function() {
            var _s = __chromecast_data().sim;
            if (_s == undefined) return;
            _s.media_timer = undefined;
            __chromecast_sim_media_set(ChromecastMedia.Ended, _s.media.duration);
        });
    }
    __chromecast_sim_post({ e: "media", state: _state, position: _position, duration: _m.duration, url: _m.url, title: _m.title }, 0.02);
    __chromecast_sim_to_page("media", { state: _state, position: _position, url: _m.url, title: _m.title });
}

/// @ignore
function __chromecast_sim_connect(_rid, _device_id) {
    var _devices = __chromecast_data().sim.devices;
    for (var _i = 0; _i < array_length(_devices); _i++) {
        if (_devices[_i].device_id != _device_id) continue;
        __chromecast_sim_post({ e: "session", kind: "connecting", device: variable_clone(_devices[_i]) });
        __chromecast_sim_post({ e: "session", kind: "started", device: variable_clone(_devices[_i]) }, 0.4);
        return;
    }
    __chromecast_sim_post({ e: "response", rid: _rid, code: ChromecastError.DeviceNotFound, error: "no TV with this device_id" });
}

/// @ignore
function __chromecast_sim_command(_rid, _name, _p) {
    var _d = __chromecast_data(), _sim = _d.sim;
    if (_sim.fail != 0) {
        var _code = _sim.fail;
        _sim.fail = 0;
        if (_name == "connect") {
            __chromecast_sim_post({ e: "session", kind: "connecting", device: { device_id: _p.device_id, name: "", model: "" } });
            __chromecast_sim_post({ e: "session", kind: "failed", code: _code, error: "simulated failure" }, 0.2);
        }
        else __chromecast_sim_post({ e: "response", rid: _rid, code: _code, error: "simulated failure" });
        return;
    }
    switch (_name) {
        case "discovery_start": __chromecast_sim_post({ e: "devices", devices: variable_clone(_sim.devices) }, 0.2); break;
        // there is no window to show: takes the first TV, as if the player had tapped it
        case "picker": if (_d.session == 0) __chromecast_sim_connect(0, _sim.devices[0].device_id); break;
        // these two are answered by the session's events
        case "connect": __chromecast_sim_connect(_rid, _p.device_id); return;
        case "disconnect":
            if (_sim.media_timer != undefined) call_cancel(_sim.media_timer);
            _sim.media_timer = undefined;
            _sim.media = __chromecast_no_media();
            __chromecast_sim_to_page("media", { state: ChromecastMedia.None, position: 0, url: "", title: "" });
            __chromecast_sim_post({ e: "session", kind: "ended" }, 0.1);
            return;
        case "message":
            __chromecast_sim_to_page("message", _p.text);
            if (_sim.receiver != undefined) {
                call_later(0.02, time_source_units_seconds, method({ receiver: _sim.receiver, text: _p.text }, function() {
                    var _f = receiver;
                    _f(text);
                }));
            }
            break;
        case "media_load":
            _sim.media = { state: ChromecastMedia.Loading, position: _p.position, duration: 60, url: _p.url, title: _p.title };
            __chromecast_sim_media_set(_p.autoplay ? ChromecastMedia.Playing : ChromecastMedia.Paused, min(_p.position, 60));
            break;
        case "media_play": __chromecast_sim_media_set(ChromecastMedia.Playing, _sim.media.state == ChromecastMedia.Ended ? 0 : __chromecast_sim_media_position()); break;
        case "media_pause": __chromecast_sim_media_set(ChromecastMedia.Paused, __chromecast_sim_media_position()); break;
        case "media_seek": __chromecast_sim_media_set(_sim.media.state == ChromecastMedia.Ended ? ChromecastMedia.Paused : _sim.media.state, min(_p.position, _sim.media.duration)); break;
        case "media_stop": __chromecast_sim_media_set(ChromecastMedia.None, 0); break;
        case "volume": _sim.level = _p.level; __chromecast_sim_post({ e: "volume", level: _sim.level, muted: _sim.muted }); break;
        case "mute": _sim.muted = _p.on; __chromecast_sim_post({ e: "volume", level: _sim.level, muted: _sim.muted }); break;
    }
    __chromecast_sim_post({ e: "response", rid: _rid, code: ChromecastError.Ok }, 0.06);
}
