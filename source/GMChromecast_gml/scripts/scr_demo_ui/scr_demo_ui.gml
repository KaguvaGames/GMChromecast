// The demo's drawing helpers, in units of 1/720 of the window's short side. The same file in GMChromecast and GMAirPlay.

#macro TV_AUTOTEST false
#macro Autotest:TV_AUTOTEST true
#macro RealTV:TV_AUTOTEST true
#macro TV_REAL_TV false
#macro RealTV:TV_REAL_TV true

#macro UI_BACK $1F1814
#macro UI_DARK $3A2E26
#macro UI_LIGHT $6A5240
#macro UI_ACCENT $28A0F0
#macro UI_GREY $C3B09F

/// Room for the camera hole of a phone held upright; GML can't ask how much it needs
function ui_top() {
    return (os_type == os_ios || os_type == os_android) && display_get_gui_height() > display_get_gui_width() * 1.8 ? 84 : 0;
}
/// Starts a page; obj_tv_app's Draw GUI, which comes last, ends it with ui_end
function ui_begin() {
    matrix_set(matrix_world, matrix_build(0, ui_top(), 0, 0, 0, 0, 1, 1, 1));
    draw_set_font(-1);
    draw_set_alpha(1);
    draw_set_colour(c_white);
    draw_set_halign(fa_left);
    draw_set_valign(fa_top);
}
function ui_end() { matrix_set(matrix_world, matrix_build_identity()); }
function ui_text(_x, _y, _text, _scale = 1.6, _colour = c_white, _halign = fa_left) {
    draw_set_halign(_halign);
    draw_text_transformed_colour(_x, _y, _text, _scale, _scale, 0, _colour, _colour, _colour, _colour, 1);
    draw_set_halign(fa_left);
}
function ui_panel(_x, _y, _w, _h, _colour = UI_DARK) {
    draw_roundrect_colour_ext(_x, _y, _x + _w, _y + _h, 20, 20, _colour, _colour, false);
}
/// Draws a button; true in the step it is tapped
function ui_button(_x, _y, _w, _h, _text, _on = true) {
    var _over = _on && point_in_rectangle(device_mouse_x_to_gui(0), device_mouse_y_to_gui(0) - ui_top(), _x, _y, _x + _w, _y + _h);
    ui_panel(_x, _y, _w, _h, _over && device_mouse_check_button(0, mb_left) ? UI_ACCENT : (_on ? UI_LIGHT : UI_DARK));
    draw_set_valign(fa_middle);
    ui_text(_x + _w / 2, _y + _h / 2, _text, min(1.7, (_w - 16) / max(1, string_width(_text))), _on ? c_white : UI_LIGHT, fa_center);
    draw_set_valign(fa_top);
    return _over && device_mouse_check_button_pressed(0, mb_left);
}
/// The bar on top of every page: back, title, the TV's state and the button to choose a TV
function ui_top_bar(_title) {
    var _w = display_get_gui_width();
    ui_panel(-20, -120, _w + 40, 212, UI_DARK);
    if (ui_button(12, 14, 110, 64, "Back")) obj_tv_app.leave = true;
    ui_text(140, 14, _title, 1.9);
    ui_text(140, 52, obj_tv_app.describe(), 1.3, obj_tv_app.connected() ? UI_ACCENT : UI_GREY);
    obj_tv_app.draw_tv_buttons(_w - 12, 14);
}
