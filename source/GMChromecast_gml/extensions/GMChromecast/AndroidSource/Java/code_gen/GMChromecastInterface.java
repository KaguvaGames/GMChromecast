// ##### extgen :: Auto-generated file do not edit!! #####

package ${YYAndroidPackageName};
import ${YYAndroidPackageName}.GMExtWire.GMFunction;
import ${YYAndroidPackageName}.GMExtWire.GMValue;
import ${YYAndroidPackageName}.enums.*;

public interface GMChromecastInterface {
    public String __chromecast_get_platform();
    public boolean __chromecast_is_supported();
    public int __chromecast_start(String options, GMFunction on_event);
    public int __chromecast_command(double request, String name, String data);
    public int __chromecast_stop();
}