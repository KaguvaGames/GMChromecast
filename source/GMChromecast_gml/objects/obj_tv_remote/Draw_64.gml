ui_begin();
ui_top_bar("Remote control");
var _tv = obj_tv_app.current();
if (_tv == undefined) exit;
var _on = _tv.get_state() == 4, _x = 20, _y = 110, _b = 150, _right = display_get_gui_width() - 460;
if (!_on && _tv.has(2))     // DeviceList
{
    if (ui_button(_right, _y, 440, 64, "Find TVs")) _tv.discovery_start();
    var _list = _tv.devices_get();
    for (var _i = 0; _i < min(4, array_length(_list)); _i++)
        if (ui_button(_right, _y + 72 + _i * 72, 440, 64, _list[_i].name)) _tv.connect(_list[_i].device_id, answered);
}
if (_on || _tv.media_first)   // AirPlay: first the film, then the TV to play it on
{
    if (_on && _tv.has(4) && ui_button(_x, _y, 220, 64, "Send a text")) _tv.message_send({ type: "text", text: "Hello TV, number " + string(++counter) }, answered);
    if (_tv.has(16))        // Media
    {
        var _m = _tv.media_get_status(), _my = _y + 80;
        if (ui_button(_x, _my, 220, 64, "Play a film")) _tv.media_load(REMOTE_FILM, { title: "Big Buck Bunny" }, answered);
        if (_m.state != 0)
        {
            if (ui_button(_x + 230, _my, _b, 64, _m.state == 2 ? "Pause" : "Go on"))
            {
                if (_m.state == 2) _tv.media_pause(answered);
                else _tv.media_play(answered);
            }
            if (ui_button(_x + 240 + _b, _my, _b, 64, "+30 s")) _tv.media_seek(_m.position + 30, answered);
            if (ui_button(_x + 250 + _b * 2, _my, _b, 64, "Stop")) _tv.media_stop(answered);
            ui_text(_x, _my + 72, _m.title + "  " + string(floor(_m.position)) + " / " + string(floor(_m.duration)) + " s", 1.4, UI_GREY);
        }
    }
    if (_tv.has(32))        // Volume
    {
        var _vy = _y + 190;
        if (ui_button(_x, _vy, 100, 64, "-")) _tv.volume_set(_tv.volume_get() - 0.1, answered);
        if (ui_button(_x + 110, _vy, 100, 64, "+")) _tv.volume_set(_tv.volume_get() + 0.1, answered);
        ui_text(_x + 230, _vy + 18, "Volume " + string(round(_tv.volume_get() * 100)) + "%", 1.5);
    }
}
var _lines = obj_tv_app.lines;
for (var _i = 0; _i < array_length(_lines); _i++) ui_text(20, 410 + _i * 24, string_copy(_lines[_i], 1, 110), 1.2, UI_GREY);
