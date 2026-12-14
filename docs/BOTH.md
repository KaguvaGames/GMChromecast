# One game, Chromecast and AirPlay

Install both extensions. Neither needs the other. Their functions, events and values match, so a game keeps the TVs in structs of
functions and the rest of its code does not care which one it talks to. The demo works this way: see `scr_tv_backends` in each repo.

## What is the same and what is not

| | GMChromecast | GMAirPlay |
|---|---|---|
| Who draws the TV's picture | a web page you write, on the TV (the receiver) | the game itself, on a second screen |
| What the game sends | data: `chromecast_message_send(struct)` | a picture: `airplay_screen_begin` ... `airplay_screen_end` |
| Who starts it | Cast button or picker, in the game | the player, in the Control Center (screen mirroring) |
| List of TVs | Android, iOS | second screens that are connected; not the TVs in the network |
| Video and music on the TV | yes | yes |
| TV's own volume | yes | no: only the volume of the video or music |
| Delay | a message takes a fraction of a second; the page animates by itself | that of screen mirroring: fine for a board, not for aiming |
| Needed from the maker | a receiver ID from Google for data (5 US dollars, once) | nothing |

`Messages` and `Screen` in `..._has(...)` tell the two apart at run time.

## The struct

```gml
function tv_list() {
    return [
        { start: chromecast_init, has: chromecast_has, connected: chromecast_is_connected, picker: chromecast_picker_show,
          send: chromecast_message_send, screen_begin: undefined, screen_end: undefined },
        { start: airplay_init, has: airplay_has, connected: airplay_is_connected, picker: airplay_picker_show,
          send: undefined, screen_begin: airplay_screen_begin, screen_end: airplay_screen_end }
    ];
}

// Create of a persistent object
tvs = tv_list();
on_tv = function(_e) {
    // ChromecastEvent and AirplayEvent have the same numbers
    if (_e.type == ChromecastEvent.SessionStarted) show_debug_message("On " + _e.device.name);
    if (_e.type == ChromecastEvent.MessageReceived && is_struct(_e.data) && _e.data[$ "type"] == "ready") board_changed();
};
for (var _i = 0; _i < array_length(tvs); _i++) tvs[_i].start({}, on_tv);

// when the board changes: the Chromecast gets data
board_changed = function() {
    for (var _i = 0; _i < array_length(tvs); _i++)
        if (tvs[_i].send != undefined && tvs[_i].connected()) tvs[_i].send({ type: "state", state: board_public() });
};

// Post Draw: AirPlay gets a picture
for (var _i = 0; _i < array_length(tvs); _i++) {
    if (tvs[_i].screen_begin == undefined) continue;
    var _tv = tvs[_i].screen_begin();
    if (_tv != undefined) {
        draw_clear(c_black);
        draw_board(_tv.width, _tv.height);
        tvs[_i].screen_end();
    }
}
```

`board_public()` must leave out everything that only one player may see. In the demo, `party_public()` builds it and the autotest
checks that no card is in it.

To make the demo itself use both: put both extensions in one project, copy the two functions `tv_backend_chromecast` and
`tv_backend_airplay` into one `scr_tv_backends`, and return both from `tv_backends()`. Such a project was built for macOS on 12 December 2026: it passed GMChromecast's autotest, and both simulated TVs
started. It was not built for phones; there, check that both extensions' Info.plist texts are in the app.
