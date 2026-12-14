/// The simulated TV of GMAirPlay, whose picture the game draws itself
ui_end();
var _tv = current();
if (!show_picture || _tv == undefined || _tv.picture == undefined) exit;
var _s = _tv.picture();
if (!surface_exists(_s)) exit;
var _w = display_get_gui_width() * 0.34, _k = _w / surface_get_width(_s), _h = surface_get_height(_s) * _k;
var _x = display_get_gui_width() - _w - 24, _y = display_get_gui_height() - _h - 24;
ui_panel(_x - 10, _y - 10, _w + 20, _h + 20, $303030);
draw_surface_ext(_s, _x, _y, _k, _k, 0, c_white, 1);
