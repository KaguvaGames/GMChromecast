/**
 * @function_partial __chromecast_get_platform
 * @returns {String}
 * @function_end
 */

/**
 * @function_partial __chromecast_is_supported
 * @returns {Bool}
 * @function_end
 */

/**
 * @function_partial __chromecast_start
 * @param {String} options
 * @param {Function} on_event
 * @returns {Real}
 * @function_end
 */

/**
 * @function_partial __chromecast_command
 * @param {Real} request
 * @param {String} name
 * @param {String} data
 * @returns {Real}
 * @function_end
 */

/**
 * @function_partial __chromecast_stop
 * @returns {Real}
 * @function_end
 */

/**
 * @enum_partial ChromecastError
 * @member Ok
 * @member NotInitialized
 * @member NotSupported
 * @member InvalidArgument
 * @member AlreadyInitialized
 * @member NotConnected
 * @member Busy
 * @member Cancelled
 * @member DeviceNotFound
 * @member TooLarge
 * @member Timeout
 * @member NetworkError
 * @member MediaError
 * @member NoMedia
 * @member PlatformMissing
 * @member ReceiverError
 * @member SdkError
 * @enum_end
 */

/**
 * @enum_partial ChromecastState
 * @member NotReady
 * @member NoDevices
 * @member Available
 * @member Connecting
 * @member Connected
 * @member Suspended
 * @enum_end
 */

/**
 * @enum_partial ChromecastEvent
 * @member StateChanged
 * @member DevicesChanged
 * @member SessionStarted
 * @member SessionResumed
 * @member SessionSuspended
 * @member SessionEnded
 * @member SessionFailed
 * @member MessageReceived
 * @member MediaStatus
 * @member VolumeChanged
 * @member SimulatedPage
 * @enum_end
 */

/**
 * @enum_partial ChromecastMedia
 * @member None
 * @member Loading
 * @member Playing
 * @member Paused
 * @member Buffering
 * @member Ended
 * @member Failed
 * @enum_end
 */

/**
 * @enum_partial ChromecastFeature
 * @member Picker
 * @member DeviceList
 * @member Messages
 * @member Screen
 * @member Media
 * @member Volume
 * @member Resume
 * @enum_end
 */

