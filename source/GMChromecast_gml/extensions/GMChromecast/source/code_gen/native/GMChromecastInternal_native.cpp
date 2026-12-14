// ##### extgen :: Auto-generated file do not edit!! #####

#include "GMChromecastInternal_native.h"
#include "GMChromecastInternal_exports.h"

using namespace gm_structs;
using namespace gm::wire::codec;

static gm::runtime::DispatchQueue __dispatch_queue;

// Internal function used for fetching dispatched function calls to GML
GMEXPORT double __EXT_NATIVE__GMChromecast_invocation_handler(char* __ret_buffer, double __ret_buffer_length)
{
    gm::byteio::BufferWriter __bw{ __ret_buffer, static_cast<size_t>(__ret_buffer_length) };
    return __dispatch_queue.fetch(__bw);
}

GMEXPORT char* __EXT_NATIVE____chromecast_get_platform()
{
    static std::string __result;
    __result = __chromecast_get_platform();
    return (char*)__result.c_str();
}

GMEXPORT double __EXT_NATIVE____chromecast_is_supported()
{
    auto&& __result = __chromecast_is_supported();
    return static_cast<double>(__result);
}

GMEXPORT double __EXT_NATIVE____chromecast_start(char* __arg_buffer, double __arg_buffer_length)
{
    gm::byteio::BufferReader __br{__arg_buffer, static_cast<size_t>(__arg_buffer_length)};

    // field: options, type: String
    std::string_view options = gm::wire::codec::readValue<std::string_view>(__br);

    // field: on_event, type: Function
    gm::wire::GMFunction on_event = gm::wire::codec::readFunction(__br, &__dispatch_queue);

    auto&& __result = __chromecast_start(options, on_event);
    return static_cast<double>(__result);
}

GMEXPORT double __EXT_NATIVE____chromecast_command(double request, char* name, char* data)
{
    auto&& __result = __chromecast_command(static_cast<double>(request), name, data);
    return static_cast<double>(__result);
}

GMEXPORT double __EXT_NATIVE____chromecast_stop()
{
    auto&& __result = __chromecast_stop();
    return static_cast<double>(__result);
}

