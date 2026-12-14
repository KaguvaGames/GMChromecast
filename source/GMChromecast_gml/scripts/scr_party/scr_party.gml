// The party game, without anything about TVs. Everybody sees the map and the scores; only the player who holds the phone
// sees that player's cards. party_public() makes the part that may go to the TV. The same file in GMChromecast and GMAirPlay.

#macro PARTY_COLS 8
#macro PARTY_ROWS 5
#macro PARTY_ROUNDS 8
#macro PARTY_HAND 4

function party_cell_name(_cell) { return chr(ord("A") + _cell mod PARTY_COLS) + string(_cell div PARTY_COLS + 1); }

/// @param {Real} count players, 2 to 4
function party_new(_count) {
    var _names = ["RED", "BLUE", "GREEN", "GOLD"], _colours = ["#ff6b5e", "#5ab0ff", "#66d17a", "#ffc94d"];
    var _g = { cells: array_create(PARTY_COLS * PARTY_ROWS, -1), players: [], turn: 0, round_no: 1, over: false, last: "Take the map!", last_cell: -1 };
    for (var _i = 0; _i < _count; _i++) {
        var _p = { name: _names[_i], colour: _colours[_i], score: 0, hand: [] };
        repeat (PARTY_HAND) array_push(_p.hand, party_draw_card());
        array_push(_g.players, _p);
    }
    return _g;
}
function party_draw_card() { return { cell: irandom(PARTY_COLS * PARTY_ROWS - 1), points: irandom_range(1, 5) }; }

/// Whether three of the same owner lie in a row through this cell, across or down
function party_line(_g, _cell) {
    var _c = _cell mod PARTY_COLS, _r = _cell div PARTY_COLS, _owner = _g.cells[_cell];
    for (var _way = 0; _way < 2; _way++) {
        var _run = 0;
        for (var _k = -2; _k <= 2; _k++) {
            var _x = _way == 0 ? _c + _k : _c, _y = _way == 0 ? _r : _r + _k;
            var _same = _x >= 0 && _x < PARTY_COLS && _y >= 0 && _y < PARTY_ROWS && _g.cells[_y * PARTY_COLS + _x] == _owner;
            _run = _same ? _run + 1 : 0;
            if (_run == 3) return true;
        }
    }
    return false;
}

/// The player whose turn it is plays a card of the hand: takes that place, also from somebody else
function party_play(_g, _index) {
    if (_g.over) return;
    var _p = _g.players[_g.turn], _card = _p.hand[_index], _owner = _g.cells[_card.cell];
    var _points = _card.points, _text = _p.name + " takes " + party_cell_name(_card.cell);
    if (_owner >= 0 && _owner != _g.turn) {
        _g.players[_owner].score = max(0, _g.players[_owner].score - 2);
        _text += " from " + _g.players[_owner].name;
    }
    _g.cells[_card.cell] = _g.turn;
    if (_owner != _g.turn && party_line(_g, _card.cell)) {
        _points += 5;
        _text += ", three in a row";
    }
    _p.score += _points;
    _p.hand[_index] = party_draw_card();
    _g.last = _text + ": +" + string(_points);
    _g.last_cell = _card.cell;
    _g.turn++;
    if (_g.turn < array_length(_g.players)) return;
    _g.turn = 0;
    if (_g.round_no == PARTY_ROUNDS) _g.over = true;
    else _g.round_no++;
}

/// What everybody may see: never a hand
function party_public(_g) {
    var _players = [];
    for (var _i = 0; _i < array_length(_g.players); _i++)
        array_push(_players, { name: _g.players[_i].name, colour: _g.players[_i].colour, score: _g.players[_i].score });
    return { cols: PARTY_COLS, rows: PARTY_ROWS, cells: variable_clone(_g.cells), players: _players, turn: _g.turn, round: _g.round_no,
             rounds: PARTY_ROUNDS, over: _g.over, last: _g.last, last_cell: _g.last_cell };
}

/// "#rrggbb" to a GameMaker colour
function party_colour(_text) {
    static _digits = "0123456789abcdef";
    var _v = [0, 0, 0];
    for (var _i = 0; _i < 3; _i++)
        _v[_i] = (string_pos(string_char_at(_text, 2 + _i * 2), _digits) - 1) * 16 + string_pos(string_char_at(_text, 3 + _i * 2), _digits) - 1;
    return make_colour_rgb(_v[0], _v[1], _v[2]);
}

/// Draws the public state into a rectangle: the board on an AirPlay screen, and the small one on the phone without a TV
function party_draw(_s, _x, _y, _w, _h) {
    var _size = min(_w * 0.62 / _s.cols, _h / _s.rows), _gap = max(1, _size * 0.06), _k = _size / 60;
    draw_set_valign(fa_middle);
    for (var _i = 0; _i < array_length(_s.cells); _i++) {
        var _cx = _x + (_i mod _s.cols) * _size, _cy = _y + (_i div _s.cols) * _size, _owner = _s.cells[_i];
        if (_i == _s.last_cell) ui_panel(_cx, _cy, _size, _size, c_white);
        ui_panel(_cx + _gap, _cy + _gap, _size - _gap * 2, _size - _gap * 2, _owner >= 0 ? party_colour(_s.players[_owner].colour) : UI_DARK);
        ui_text(_cx + _size / 2, _cy + _size / 2, party_cell_name(_i), _k, _owner >= 0 ? UI_BACK : UI_LIGHT, fa_center);
    }
    var _tx = _x + _size * _s.cols + _size * 0.5, _tw = _x + _w - _tx;
    ui_text(_tx, _y + _size * 0.25, _s.over ? "Final score" : "Round " + string(_s.round) + " of " + string(_s.rounds), _k * 1.4, UI_GREY);
    for (var _i = 0; _i < array_length(_s.players); _i++) {
        var _p = _s.players[_i], _py = _y + _size * (0.65 + _i * 0.85);
        ui_panel(_tx, _py, _tw, _size * 0.75, !_s.over && _i == _s.turn ? UI_LIGHT : UI_DARK);
        ui_text(_tx + _size * 0.2, _py + _size * 0.38, _p.name, _k * 1.7, party_colour(_p.colour));
        ui_text(_tx + _tw - _size * 0.2, _py + _size * 0.38, string(_p.score), _k * 1.7, c_white, fa_right);
    }
    draw_set_valign(fa_top);
    draw_text_ext_transformed(_tx, _y + _size * 4.15, _s.last, -1, _tw / (_k * 1.1), _k * 1.1, _k * 1.1, 0);
}
