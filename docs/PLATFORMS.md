# How it works on each platform

| | What runs | Limits |
|---|---|---|
| **Android** | Google's `play-services-cast-framework` 22.3.1 through Gradle; `GMChromecast.java` | Android 7 (API 24) or newer, Google Play services. `app_id`, `resume` and `stop_on_exit` are fixed at the first start of the SDK. No notification or lock-screen controls |
| **iOS** | Google Cast SDK 4.8.6 (pod `google-cast-sdk`); `GMChromecast_ios.mm` | iOS 16 or newer. One app ID per start of the game. The player must allow the local network |
| **HTML5** | Google's web sender, loaded from gstatic.com at the first `chromecast_is_supported()` or `chromecast_init()` | Chrome and Edge. No list of TVs: only the picker, in the step of a click |
| **Windows, macOS, Linux** | only the simulated TV, and the page server on 127.0.0.1 | `chromecast_is_supported()` is false. See below |

Android stays at 22.3.1: 23.0.0 needs Android Gradle plugin 9.1 and API 37, and GameMaker 2024.14 builds with 8.8. The version is
`CAST_ANDROID` in `tools/sync_yy.py`.

## Why there is no real casting on Windows, macOS and Linux

Google has no Cast SDK for desktop programs. The protocol itself is known: TLS on port 8009, protobuf messages whose definition Google
publishes in its open-source `openscreen`, and TVs found through mDNS. MIT-licensed programs such as pychromecast speak it, and so does VLC.
It would be practical to write here, but Google's *Google Cast SDK Additional Developer Terms* (read in December 2026) stand against it:

- 3.4.2: an app must not create a way for applications to cast to a Cast device without including the Google Cast SDK;
- 3.2: no building of functions equivalent to the SDK's APIs.

Anyone who registers a receiver has accepted those terms, and a game needs a receiver for its data. So GMChromecast does not do it. A player
on a PC can cast from the HTML5 build in Chrome or Edge.

## Between the GML and the native code

The public functions are in the script `GMChromecast_Tools`: they check arguments, count answers, keep the state and contain the simulated TV.
Below them are five raw functions, the same on every platform. `spec.gmidl` defines them and extgen writes the glue.

| Raw function | |
|---|---|
| `__chromecast_get_platform()` | text for `chromecast_get_version` |
| `__chromecast_is_supported()` | |
| `__chromecast_start(options_json, on_event)` | `on_event(json)` is extgen's callback, called on the game's thread |
| `__chromecast_command(request, name, data_json)` | answered with the event `response` and the same number |
| `__chromecast_stop()` | |

Commands: `discovery_start`, `discovery_stop`, `picker`, `button`, `button_hide`, `connect`, `disconnect`, `message`, `media_load`,
`media_play`, `media_pause`, `media_stop`, `media_seek`, `volume`, `mute`.
Events: `response`, `found`, `devices`, `session`, `message`, `media`, `volume`, `page`, `page_text`.

## Working on it

1. Change `spec.gmidl`, `src/`, `AndroidSource/Java/GMChromecast*.java`, `GMChromecast.js` or the scripts. Never `code_gen` or the function
   list in `GMChromecast.yy`.
2. After a change of `spec.gmidl`: `bash tools/extgen_on_mac.sh`. It runs `tools/sync_yy.py`, which puts back what extgen doesn't know.
3. Run the tests: [TESTING.md](../TESTING.md).
