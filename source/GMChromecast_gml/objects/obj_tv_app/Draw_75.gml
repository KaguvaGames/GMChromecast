/// A TV that takes pictures (AirPlay) gets the board drawn here; one that takes data (Chromecast) draws it itself
for (var _i = 0; _i < array_length(tvs); _i++)
{
    if (!running[_i] || tvs[_i].screen_begin == undefined) continue;
    var _size = tvs[_i].screen_begin();     // undefined while there is no TV
    if (_size == undefined) continue;
    ui_begin();
    draw_clear(UI_BACK);
    var _m = _size.height * 0.08;
    if (state != undefined) party_draw(state, _m, _m, _size.width - _m * 2, _size.height - _m * 2);
    else ui_text(_size.width / 2, _size.height * 0.45, "Waiting for the game", _size.height / 250, UI_GREY, fa_center);
    tvs[_i].screen_end();
}
