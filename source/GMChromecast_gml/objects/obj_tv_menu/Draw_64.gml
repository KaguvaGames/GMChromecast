/// The first page
ui_begin();
var _w = display_get_gui_width(), _x = _w / 2 - 290, _tv = obj_tv_app.current();
obj_tv_app.draw_tv_buttons(_w - 12, 14);
ui_text(_w / 2, 110, "Party map", 4.4, UI_ACCENT, fa_center);
ui_text(_w / 2, 190, "Cards on the phone, the map on the TV", 1.6, UI_GREY, fa_center);
if (ui_button(_x, 250, 580, 84, "Play")) room_goto(rm_party);
if (ui_button(_x, 350, 580, 84, "Remote control")) room_goto(rm_tv_remote);
if (ui_button(_x, 450, 580, 84, "Self test")) room_goto(rm_tv_tests);
ui_text(_w / 2, 560, obj_tv_app.describe(), 1.5, obj_tv_app.connected() ? UI_ACCENT : UI_GREY, fa_center);
if (_tv != undefined) ui_text(_w / 2, 592, _tv.version(), 1.2, UI_LIGHT, fa_center);
