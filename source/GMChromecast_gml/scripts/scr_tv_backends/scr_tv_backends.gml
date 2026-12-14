// The TVs this demo knows, as structs of functions, so that the rest of the demo does not care which one it talks to.
// A game with both extensions returns both: [tv_backend_chromecast(), tv_backend_airplay()]. Functions, events and values have
// the same names and numbers in GMChromecast and GMAirPlay.

function tv_backends() { return [tv_backend_chromecast()]; }

function tv_backend_chromecast() {
    return {
        name: "Chromecast", version: chromecast_get_version, last_error: chromecast_last_error,
        start: chromecast_init, stop: chromecast_shutdown, is_supported: chromecast_is_supported, has: chromecast_has,
        get_state: chromecast_get_state, get_device: chromecast_get_device,
        picker_show: chromecast_picker_show, button_show: chromecast_button_show, button_hide: chromecast_button_hide,
        discovery_start: chromecast_discovery_start, devices_get: chromecast_devices_get, connect: chromecast_connect, disconnect: chromecast_disconnect,
        message_send: chromecast_message_send,
        // AirPlay: the game draws the TV's picture itself, and a film can be loaded before there is a TV
        screen_begin: undefined, screen_end: undefined, picture: undefined, media_first: false,
        media_load: chromecast_media_load, media_play: chromecast_media_play, media_pause: chromecast_media_pause, media_stop: chromecast_media_stop,
        media_seek: chromecast_media_seek, media_get_status: chromecast_media_get_status,
        volume_set: chromecast_volume_set, volume_get: chromecast_volume_get,
        simulated: chromecast_simulation_is_enabled, page_open: chromecast_simulation_page_open
    };
}
