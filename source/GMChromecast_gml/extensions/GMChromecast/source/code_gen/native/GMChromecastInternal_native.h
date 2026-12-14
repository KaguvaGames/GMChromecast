// ##### extgen :: Auto-generated file do not edit!! #####

#pragma once
#include <cstdint>
#include <string_view>
#include <vector>
#include <array>
#include <optional>
#include "core/GMExtWire.h"

namespace gm_consts
{
}


namespace gm_enums
{
    enum class ChromecastError : std::int32_t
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
    };

    enum class ChromecastState : std::int32_t
    {
        NotReady = 0,
        NoDevices = 1,
        Available = 2,
        Connecting = 3,
        Connected = 4,
        Suspended = 5
    };

    enum class ChromecastEvent : std::int32_t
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
    };

    enum class ChromecastMedia : std::int32_t
    {
        None = 0,
        Loading = 1,
        Playing = 2,
        Paused = 3,
        Buffering = 4,
        Ended = 5,
        Failed = 6
    };

    enum class ChromecastFeature : std::int32_t
    {
        Picker = 1,
        DeviceList = 2,
        Messages = 4,
        Screen = 8,
        Media = 16,
        Volume = 32,
        Resume = 64
    };

}


namespace gm_structs
{

}

namespace gm::wire::codec
{
}

namespace gm::wire::details
{
}

std::string __chromecast_get_platform();
bool __chromecast_is_supported();
std::int32_t __chromecast_start(std::string_view options, const gm::wire::GMFunction& on_event);
std::int32_t __chromecast_command(double request, std::string_view name, std::string_view data);
std::int32_t __chromecast_stop();
