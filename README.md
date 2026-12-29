# GMChromecast

A Chromecast, or a TV with Google Cast, as a GameMaker game's second screen. Find TVs, connect, exchange messages with a page on the TV,
play video and music there, set the volume, and come back to a running session. One GML API (`chromecast_*`) on Android, iOS and HTML5, and a
**simulated TV** on every platform, so most of a game can be made without one.

Its sister [GMAirPlay](https://github.com/KaguvaGames/GMAirPlay) has the same functions, events and values (`airplay_*`). How to support both: [docs/BOTH.md](docs/BOTH.md).

**It has never run with a real TV.** What was checked, and what you need to check: [TESTING.md](TESTING.md).

| Platform | What runs | Built | Autotest |
|---|---|---|---|
| Android 7+ | Google Cast SDK 22.3.1 | demo APK, Android 24 to 36, arm64, 18 MB | 138 passed, 0 failed in an Android 15 emulator, with the simulated TV only |
| iOS 16+ | Google Cast SDK 4.8.6 | app for device and simulator, unsigned | not run: Google's SDK would search the real network |
| HTML5 (Chrome, Edge) | Google's web sender | yes | 173 passed, 0 failed in Edge, with a stand-in for Google's script |
| Windows | simulated TV only | DLL (x64) | 153 passed, 0 failed |
| macOS | simulated TV only | dylib (arm64 + x86_64) | 153 passed, 0 failed |
| Linux | simulated TV only | `.so` (x64, Ubuntu 22.04) | 153 passed, 0 failed |

Windows, macOS and Linux can't cast: Google's terms rule out a sender without its SDK, and there is no SDK for them. Details:
[docs/PLATFORMS.md](docs/PLATFORMS.md).

## When to use it

**A good choice for:**

- Board and party games where phones or a browser keep private cards and a Google Cast TV shows the table.
- Playing a film or music from a web address on the TV, with no TV page of your own.

**Better with something else:**

- Fast action on the TV: the TV shows a web page you write and feed with messages, so a computer on a cable is simpler.
- Games on Windows, Mac or Linux: they can't cast. For phones as controllers of a computer game, use GMPhoneController.
- A release soon: it has never run with a real TV, and game data needs a Google registration (5 US dollars, once).

## Quick start

1. Put these in your game: the extensions `GMChromecast` and `ExtensionCore`, the scripts `GMChromecast_API`, `GMChromecast_Tools`,
   `ExtensionCore_api`, `ExtensionCore_exports`, and the included files `receiver/`.
2. In a persistent object's Create:

```gml
on_tv = function(_e) {
    switch (_e.type) {
        case ChromecastEvent.SessionStarted: show_debug_message("On " + _e.device.name); break;
        case ChromecastEvent.SessionEnded:   show_debug_message("Back on the phone"); break;
        case ChromecastEvent.MessageReceived:
            // the page on the TV is ready: send it everything
            if (is_struct(_e.data) && _e.data[$ "type"] == "ready") chromecast_message_send({ type: "state", state: board_public() });
            break;
    }
};
chromecast_init({ simulate: !chromecast_is_supported() }, on_tv);
chromecast_button_show(display_get_gui_width() - 80, 16, 64, 64);      // Google's Cast button
```

3. Whenever the board changes: `if (chromecast_is_connected()) chromecast_message_send({ type: "state", state: board_public() });`

With the simulated TV there is no Google button: call `chromecast_picker_show()`, and on a computer
`url_open(chromecast_simulation_page_open())` shows the TV's page in a browser.

In a browser `chromecast_is_supported()` can be false for the first second, until Google's script has loaded: ask again a little later.

Video or music needs no page of your own:

```gml
chromecast_media_load("https://example.com/film.mp4", { title: "The film" }, function(_r) {
    if (!_r.success) show_debug_message(_r.error);
});
```

**For game data you need your own receiver page and a Google Cast developer registration (5 US dollars, once).** The sample page, how to
change it and how to publish it: [docs/RECEIVER.md](docs/RECEIVER.md).

## Extension options

| | |
|---|---|
| Receiver app ID | your receiver's ID. Default `CC1AD845`, Google's media player |
| Add the local network texts | iOS finds no TV without them |
| Local network text | what iOS shows when it asks the player |

## Documentation

- [docs/GMChromecast.md](docs/GMChromecast.md): every function, event and value
- [docs/RECEIVER.md](docs/RECEIVER.md): the page on the TV
- [docs/BOTH.md](docs/BOTH.md): Chromecast and AirPlay in one game
- [docs/PLATFORMS.md](docs/PLATFORMS.md): how it works, limits, working on it
- [TESTING.md](TESTING.md): what was checked, and the checklist with a real TV

## The demo

`source/GMChromecast_gml`. **Party map:** two to four players pass one phone. Each sees only their own cards; the TV shows the map and the scores.
**Remote control:** a film, the volume, and messages. **Tests:** the autotest. The film's address is Google's public sample; replace it if it goes away.

GMChromecast: free to use, also in games you sell. Your game's credits must say "Uses GMChromecast by Kaguva Games". See [LICENSE](LICENSE).
The Google Cast SDKs come from Google when you build and have their own terms.

## Support

GMChromecast is free, also in games that you sell (see the licence). If it helps your game, you can support Kaguva Games
on Ko-fi: https://ko-fi.com/kaguva. Tips pay for new extensions and test devices. They are never required.
