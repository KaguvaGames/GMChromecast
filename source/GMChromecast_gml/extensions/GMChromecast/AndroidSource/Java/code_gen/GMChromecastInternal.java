// ##### extgen :: Auto-generated file do not edit!! #####

package ${YYAndroidPackageName};

import java.nio.ByteBuffer;
import java.util.*;
import ${YYAndroidPackageName}.GMExtWire;
import ${YYAndroidPackageName}.GMExtWire.GMFunction;
import ${YYAndroidPackageName}.GMExtWire.GMValue;
import ${YYAndroidPackageName}.enums.*;

public abstract class GMChromecastInternal extends RunnerSocial implements GMChromecastInterface {

    private final GMExtWire.DispatchQueue __dispatch_queue = new GMExtWire.DispatchQueue();
    public double __EXT_NATIVE__GMChromecast_invocation_handler(ByteBuffer __ret_buffer, double __ret_buffer_length)
    {
        return __dispatch_queue.fetch(__ret_buffer);
    }

    public String __EXT_NATIVE____chromecast_get_platform()
    {
        String __result = __chromecast_get_platform();
        return __result;
    }

    public double __EXT_NATIVE____chromecast_is_supported()
    {
        boolean __result = __chromecast_is_supported();
        return __result ? 1.0 : 0.0;
    }

    public double __EXT_NATIVE____chromecast_start(ByteBuffer __arg_buffer, double __arg_buffer_length)
    {
        GMExtWire.order(__arg_buffer);

        // field: options, type: String
        String options = GMExtWire.readString(__arg_buffer);

        // field: on_event, type: Function
        GMFunction on_event = GMExtWire.readGMFunction(__arg_buffer, __dispatch_queue);

        int __result = __chromecast_start(options, on_event);
        return (double)__result;
    }

    public double __EXT_NATIVE____chromecast_command(double request, String name, String data)
    {
        int __result = __chromecast_command((double)request, name, data);
        return (double)__result;
    }

    public double __EXT_NATIVE____chromecast_stop()
    {
        int __result = __chromecast_stop();
        return (double)__result;
    }

}