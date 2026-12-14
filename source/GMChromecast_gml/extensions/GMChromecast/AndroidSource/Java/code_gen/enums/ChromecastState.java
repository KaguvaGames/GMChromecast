// ##### extgen :: Auto-generated file do not edit!! #####

package ${YYAndroidPackageName}.enums;

public enum ChromecastState
{
    NotReady((int)0),
    NoDevices((int)1),
    Available((int)2),
    Connecting((int)3),
    Connected((int)4),
    Suspended((int)5);

    private final int value;
    private ChromecastState(int v)
    {
        this.value = v;
    }
    public int value()
    {
        return this.value;
    }
    public static ChromecastState from(int v)
    {
        switch (v)
        {
            case 0:
                return ChromecastState.NotReady;
            case 1:
                return ChromecastState.NoDevices;
            case 2:
                return ChromecastState.Available;
            case 3:
                return ChromecastState.Connecting;
            case 4:
                return ChromecastState.Connected;
            case 5:
                return ChromecastState.Suspended;
            default:
                return null;
        }
    }
}