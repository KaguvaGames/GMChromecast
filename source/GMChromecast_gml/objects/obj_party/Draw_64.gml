ui_begin();
ui_top_bar("Party map");
var _w = display_get_gui_width(), _h = display_get_gui_height(), _mid = _w / 2;
if (game == undefined)
{
    ui_text(_mid, 170, "How many players?", 2.4, c_white, fa_center);
    for (var _i = 2; _i <= 4; _i++) if (ui_button(_mid - 270 + (_i - 2) * 190, 250, 160, 120, string(_i))) begin_game(_i);
    exit;
}
// without a TV the map is here, small; with one, only its last line
var _top = 110;
if (!obj_tv_app.connected())
{
    var _mw = min(_w - 40, 840), _mh = min(_mw * 0.62 / PARTY_COLS * PARTY_ROWS, 320);
    party_draw(party_public(game), _mid - _mw / 2, _top, _mw, _mh);
    _top += _mh + 16;
}
else
{
    ui_text(_mid, _top + 20, game.last, 1.7, UI_GREY, fa_center);
    _top += 90;
}
if (game.over)
{
    var _best = 0;
    for (var _i = 1; _i < array_length(game.players); _i++) if (game.players[_i].score > game.players[_best].score) _best = _i;
    ui_text(_mid, _top, game.players[_best].name + " wins!", 3, party_colour(game.players[_best].colour), fa_center);
    if (ui_button(_mid - 160, _top + 80, 320, 90, "Play again")) begin_game(array_length(game.players));
    exit;
}
var _p = game.players[game.turn], _colour = party_colour(_p.colour);
if (covered)
{
    ui_text(_mid, _top + 10, "Pass the phone to " + _p.name, 2.4, _colour, fa_center);
    if (ui_button(_mid - 200, _top + 80, 400, 110, "I am " + _p.name)) covered = false;
    exit;
}
ui_text(_mid, _top, _p.name + ": choose a card", 1.8, _colour, fa_center);
var _cw = min(170, (_w - 60) / PARTY_HAND - 12), _x = _mid - (PARTY_HAND * (_cw + 12) - 12) / 2, _y = _top + 44;
for (var _i = 0; _i < PARTY_HAND; _i++)
{
    var _card = _p.hand[_i], _cx = _x + _i * (_cw + 12), _owner = game.cells[_card.cell];
    if (_i == chosen) ui_panel(_cx - 6, _y - 6, _cw + 12, 130, _colour);
    if (ui_button(_cx, _y, _cw, 118, "")) chosen = _i;
    ui_text(_cx + _cw / 2, _y + 8, party_cell_name(_card.cell), 2.8, c_white, fa_center);
    ui_text(_cx + _cw / 2, _y + 56, "+" + string(_card.points), 1.9, UI_ACCENT, fa_center);
    ui_text(_cx + _cw / 2, _y + 90, _owner < 0 ? "free" : (_owner == game.turn ? "yours" : game.players[_owner].name), 1.2, UI_GREY, fa_center);
}
if (chosen >= 0 && ui_button(_mid - 150, _y + 136, 300, 66, "Play it")) play();
