# GMChromecast: functions

## How calls answer

- Every function can be called on every platform. One that can't do its job returns an error code; nothing crashes.
- A function that can fail returns a `ChromecastError` at once. `Ok` means accepted. `chromecast_last_error()` says in words why a call was refused.
- A function with a `callback` calls it exactly once, always on a later frame, with
  `{ success, code, error, sdk_code }`. That also holds when the call was refused at once, when there is no answer
  (`Timeout` after 30 s), and when the game calls `chromecast_shutdown` first (`Cancelled`).
- Everything else comes as an event to the function given to `chromecast_init` or `chromecast_set_listener`.
- Bind callbacks to a struct or to a persistent object: an ordinary instance may be gone when the answer comes.

### Start and stop

#### `chromecast_init([options], [on_event])`

Starts Google Cast. Call it once, early; nothing is shown and nothing is sent to a TV.

- **options** (Struct)
  - `app_id`: the receiver's application ID. Default: the extension option "Receiver app ID"
  - `channel`: the namespace for messages, "urn:x-cast:..." (the same as in the receiver page)
  - `resume`: true (default): when the game is started again while the TV is still running it, join it again stop_on_exit true (default): ending the session also closes the receiver on the TV
  - `simulate`: true: use the simulated TV instead of Google Cast (default false)
- **on_event** (Function): function(event); see ChromecastEvent

#### `chromecast_shutdown()`

Leaves the TV and stops. Callbacks that still wait get Cancelled. chromecast_init can be called again (on iOS with the same app_id only: Google's SDK takes it once per start of the game).

#### `chromecast_is_initialized()`

Returns Bool.

#### `chromecast_is_supported()`

Whether this device can cast: Android with Google Play services, iOS, Chrome and Edge. In a browser it can be false for the first second, until Google's script has loaded.

Returns Bool.

#### `chromecast_get_features()`

Returns Real: ChromecastFeature flags.

#### `chromecast_has(feature)`

- **feature** (Real): ChromecastFeature

Returns Bool.

#### `chromecast_get_version()`

Returns String: for example "GMChromecast 1.0.0 (Cast Android 22.3.1)".

#### `chromecast_last_error()`

Returns String: why the last call that failed did.

#### `chromecast_set_listener(on_event)`

- **on_event** (Function): function(event), or undefined. Events from before the first listener are kept (64) and come at once

### Finding and choosing a TV

#### `chromecast_get_state()`

Returns Real: ChromecastState.

#### `chromecast_is_connected()`

Returns Bool.

#### `chromecast_get_device()`

Returns Struct, Undefined: the TV of the session: { device_id, name, model }.

#### `chromecast_discovery_start()`

Looks for TVs in the local network, for chromecast_devices_get. The Cast button and the picker do it by themselves. iOS asks the player for the local network the first time: call it when the player wants to cast.

#### `chromecast_discovery_stop()`

#### `chromecast_devices_get()`

Returns Array<Struct>: the TVs found so far: { device_id, name, model }.

#### `chromecast_picker_show()`

Opens Google's window to choose a TV; while connected, the one to see and leave it. In a browser, call it in the step of a tap or click, or the browser refuses. The choice comes as events.

#### `chromecast_button_show(x, y, width, height)`

Shows Google's own Cast button over the game, at a place in the GUI layer. Google's terms ask for this button on every screen with something to cast. Call it again to move it.

#### `chromecast_button_hide()`

#### `chromecast_connect(device_id, [callback])`

Connects to a TV of chromecast_devices_get and starts the receiver on it. Only after the player chose it.

#### `chromecast_disconnect([stop], [callback])`

- **stop** (Bool): true (default): the receiver closes. false: the TV goes on, for other phones or for later

### Messages with the receiver page

#### `chromecast_message_send(data, [callback])`

Sends a struct or array (as JSON) or a string to the receiver. Up to 64 KB; a few a second, not one a frame. Never send what only this player may see: everything that reaches the TV can be shown.

### Media

#### `chromecast_media_load(url, [options], [callback])`

Plays a video or a song on the TV, or shows a picture. The TV itself loads the address: it has to reach it.

- **options** (Struct): content_type ("video/mp4"; default: from the address), title, subtitle, image (address of a picture), autoplay (true), position (0, in seconds), live (false)

#### `chromecast_media_play([callback])`

#### `chromecast_media_pause([callback])`

#### `chromecast_media_stop([callback])`

#### `chromecast_media_seek(seconds, [callback])`

#### `chromecast_media_get_status()`

Returns Struct: { state (ChromecastMedia), position, duration (seconds; 0 = unknown or live), url, title, error }.

### Volume

#### `chromecast_volume_set(volume, [callback])`

The TV's own volume, 0 to 1.

#### `chromecast_volume_get()`

Returns Real: 0 to 1.

#### `chromecast_mute_set(muted, [callback])`

#### `chromecast_mute_get()`

Returns Bool.

### The simulated TV: chromecast_init({ simulate: true }). Works on every platform, sends nothing into the network.

#### `chromecast_simulation_is_enabled()`

Returns Bool.

#### `chromecast_simulation_set_receiver(on_message)`

What the simulated receiver does with a message: function(text). Answer with chromecast_simulation_reply.

#### `chromecast_simulation_reply(data)`

A message from the simulated receiver to the game.

#### `chromecast_simulation_fail_next(code)`

The next command fails with this ChromecastError.

#### `chromecast_simulation_set_connection(on)`

false: the Wi-Fi drops (the session is suspended). true: it comes back (resumed).

#### `chromecast_simulation_page_open([port], [folder])`

Serves the receiver page of an included folder on this computer only (127.0.0.1) and returns its address: open it in a browser (url_open) and it is the simulated TV's screen. An HTML5 game opens the page in a window itself: call it in the step of a click, or the browser blocks it.

- **port** (Real): 8765; 0 = any free one
- **folder** (String): "receiver"

Returns String: the address, or "" (chromecast_last_error).

#### `chromecast_simulation_page_close()`

#### `chromecast_simulation_page_is_connected()`

Returns Bool.

## Values

Events, codes and states have the same names and numbers in GMChromecast (`Chromecast...`) and GMAirPlay (`Airplay...`).

| `ChromecastEvent` | | Fields of the event | Sent by GMChromecast |
|---|---|---|---|
| `StateChanged` | 0 | `state`, `previous` | yes |
| `DevicesChanged` | 1 | `devices` | yes |
| `SessionStarted` | 2 | `device` | yes |
| `SessionResumed` | 3 | `device` | yes |
| `SessionSuspended` | 4 | `device` | yes |
| `SessionEnded` | 5 | `device`, `code`, `error`, `sdk_code` | yes |
| `SessionFailed` | 6 | `device`, `code`, `error`, `sdk_code` | yes |
| `MessageReceived` | 7 | `text`, `data` (the JSON as a struct or array, or undefined), `channel` | yes |
| `MediaStatus` | 8 | `status` (as in `chromecast_media_get_status`) | yes |
| `VolumeChanged` | 9 | `volume`, `muted` | yes |
| `ScreenConnected` | 10 | `screen` (as in `airplay_screen_get`) | no |
| `ScreenDisconnected` | 11 | | no |
| `SimulatedPage` | 12 | `connected` | yes |

Every event also has `type`.

| `ChromecastError` | | |
|---|---|---|
| `Ok` | 0 | |
| `NotInitialized` | -1 | `chromecast_init` has not been called |
| `NotSupported` | -2 | not on this platform or device |
| `InvalidArgument` | -3 | |
| `AlreadyInitialized` | -4 | |
| `NotConnected` | -5 | there is no TV |
| `Busy` | -6 | another connection is being made |
| `Cancelled` | -7 | by the player, or by `chromecast_shutdown` |
| `DeviceNotFound` | -8 | |
| `TooLarge` | -9 | a message over 64 KB |
| `Timeout` | -10 | no answer in 30 seconds |
| `NetworkError` | -11 | |
| `MediaError` | -12 | the address can't be played |
| `NoMedia` | -13 | nothing is loaded |
| `PlatformMissing` | -14 | Google Play services or Google's web script is missing |
| `ReceiverError` | -15 | the receiver page did not start or answer |
| `SdkError` | -100 | anything else: see `sdk_code` and `error` |

| `ChromecastState` | | | `ChromecastMedia` | | | `ChromecastFeature` | |
|---|---|---|---|---|---|---|---|
| `NotReady` | 0 | | `None` | 0 | | `Picker` | 1 |
| `NoDevices` | 1 | | `Loading` | 1 | | `DeviceList` | 2 |
| `Available` | 2 | | `Playing` | 2 | | `Messages` | 4 |
| `Connecting` | 3 | | `Paused` | 3 | | `Screen` | 8 |
| `Connected` | 4 | | `Buffering` | 4 | | `Media` | 16 |
| `Suspended` | 5 | | `Ended` | 5 | | `Volume` | 32 |
| | | | `Failed` | 6 | | `Resume` | 64 |
