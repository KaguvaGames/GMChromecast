// ##### extgen :: Auto-generated file do not edit!! #####

package ${YYAndroidPackageName}.enums;

public enum ChromecastFeature
{
    Picker((int)1),
    DeviceList((int)2),
    Messages((int)4),
    Screen((int)8),
    Media((int)16),
    Volume((int)32),
    Resume((int)64);

    private final int value;
    private ChromecastFeature(int v)
    {
        this.value = v;
    }
    public int value()
    {
        return this.value;
    }
    public static ChromecastFeature from(int v)
    {
        switch (v)
        {
            case 1:
                return ChromecastFeature.Picker;
            case 2:
                return ChromecastFeature.DeviceList;
            case 4:
                return ChromecastFeature.Messages;
            case 8:
                return ChromecastFeature.Screen;
            case 16:
                return ChromecastFeature.Media;
            case 32:
                return ChromecastFeature.Volume;
            case 64:
                return ChromecastFeature.Resume;
            default:
                return null;
        }
    }
}