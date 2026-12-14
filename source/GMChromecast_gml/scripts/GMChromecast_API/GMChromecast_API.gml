// ##### extgen :: Auto-generated file do not edit!! #####

// #####################################################################
// # Macros
// #####################################################################

// #####################################################################
// # Enums
// #####################################################################

enum ChromecastError
{
    Ok = 0,
    NotInitialized = -1,
    NotSupported = -2,
    InvalidArgument = -3,
    AlreadyInitialized = -4,
    NotConnected = -5,
    Busy = -6,
    Cancelled = -7,
    DeviceNotFound = -8,
    TooLarge = -9,
    Timeout = -10,
    NetworkError = -11,
    MediaError = -12,
    NoMedia = -13,
    PlatformMissing = -14,
    ReceiverError = -15,
    SdkError = -100
}

enum ChromecastState
{
    NotReady = 0,
    NoDevices = 1,
    Available = 2,
    Connecting = 3,
    Connected = 4,
    Suspended = 5
}

enum ChromecastEvent
{
    StateChanged = 0,
    DevicesChanged = 1,
    SessionStarted = 2,
    SessionResumed = 3,
    SessionSuspended = 4,
    SessionEnded = 5,
    SessionFailed = 6,
    MessageReceived = 7,
    MediaStatus = 8,
    VolumeChanged = 9,
    SimulatedPage = 12
}

enum ChromecastMedia
{
    None = 0,
    Loading = 1,
    Playing = 2,
    Paused = 3,
    Buffering = 4,
    Ended = 5,
    Failed = 6
}

enum ChromecastFeature
{
    Picker = 1,
    DeviceList = 2,
    Messages = 4,
    Screen = 8,
    Media = 16,
    Volume = 32,
    Resume = 64
}

// #####################################################################
// # Constructors
// #####################################################################

// #####################################################################
// # Codecs
// #####################################################################

// #####################################################################
// # Functions
// #####################################################################

// Skipping function __chromecast_get_platform (no wrapper is required)


// Skipping function __chromecast_is_supported (no wrapper is required)


/**
 * @param {String} _options
 * @param {Function} _on_event
 * @returns {Real}
 */
function __chromecast_start(_options, _on_event)
{
    var __available__ = __GMChromecast_is_available();
    if (!__available__) return;

    var __dispatcher__ = __GMChromecast_get_dispatcher();

    var __args_buffer__ = __ext_core_get_args_buffer();

    // param: _options, type: String
    if (!is_string(_options)) show_error($"{_GMFUNCTION_} :: _options expected string", true);
    buffer_write(__args_buffer__, buffer_u32, string_byte_length(_options));
    buffer_write(__args_buffer__, buffer_string, _options);

    // param: _on_event, type: Function
    if (!is_callable(_on_event)) show_error($"{_GMFUNCTION_} :: _on_event expected callable type", true);
    var _on_event_handle = __ext_core_function_register(_on_event, __dispatcher__);
    buffer_write(__args_buffer__, buffer_u64, _on_event_handle);

    var __return_value__ = ____chromecast_start(buffer_get_address(__args_buffer__), buffer_tell(__args_buffer__));

    return __return_value__;
}

// Skipping function __chromecast_command (no wrapper is required)


// Skipping function __chromecast_stop (no wrapper is required)


/// @ignore
function __GMChromecast_get_decoders()
{
    static __decoders__ = [];
    return __decoders__;
}
/// @ignore
function __GMChromecast_get_dispatcher()
{
    static __dispatcher__ = new __GMNativeFunctionDispatcher(function(_buffer, _size) {
        // tools/sync_yy.py: HTML5 can't pass an extension function as a value, and reads strings only up to the
        // buffer's used size, which the extension's bytes don't move.
        var _n = __GMChromecast_invocation_handler(_buffer, _size);
        if (_n > 0 && os_browser != browser_not_a_browser)
        {
            var _async = __ext_core_get_async_buffer();
            buffer_poke(_async, 0, buffer_u8, 254);
            buffer_set_used_size(_async, _n);
        }
        return _n;
    }, __GMChromecast_get_decoders());
    return __dispatcher__;
}
/// @ignore
function __GMChromecast_is_available()
{
    static __available__ = extension_exists("GMChromecast");
    return __available__;
}
// #####################################################################
// # Exports
// #####################################################################

#export ChromecastError, ChromecastState, ChromecastEvent, ChromecastMedia, ChromecastFeature, __chromecast_start
