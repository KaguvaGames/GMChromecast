ui_begin();
ui_top_bar(done ? (failed == 0 ? "All passed" : string(failed) + " FAILED") + " (" + string(passed) + " checks)" : "Testing...");
var _rows = floor((display_get_gui_height() - 110) / 20), _first = max(0, array_length(lines) - _rows);
for (var _i = _first; _i < array_length(lines); _i++)
    ui_text(16, 104 + (_i - _first) * 20, string_copy(lines[_i], 1, 150), 1, string_pos("FAIL", lines[_i]) == 1 ? $6060FF : UI_GREY);
