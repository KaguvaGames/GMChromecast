// ##### extgen :: Auto-generated file do not edit!! #####

package ${YYAndroidPackageName}.enums;

public enum ChromecastError
{
    Ok((int)0),
    NotInitialized((int)-1),
    NotSupported((int)-2),
    InvalidArgument((int)-3),
    AlreadyInitialized((int)-4),
    NotConnected((int)-5),
    Busy((int)-6),
    Cancelled((int)-7),
    DeviceNotFound((int)-8),
    TooLarge((int)-9),
    Timeout((int)-10),
    NetworkError((int)-11),
    MediaError((int)-12),
    NoMedia((int)-13),
    PlatformMissing((int)-14),
    ReceiverError((int)-15),
    SdkError((int)-100);

    private final int value;
    private ChromecastError(int v)
    {
        this.value = v;
    }
    public int value()
    {
        return this.value;
    }
    public static ChromecastError from(int v)
    {
        switch (v)
        {
            case 0:
                return ChromecastError.Ok;
            case -1:
                return ChromecastError.NotInitialized;
            case -2:
                return ChromecastError.NotSupported;
            case -3:
                return ChromecastError.InvalidArgument;
            case -4:
                return ChromecastError.AlreadyInitialized;
            case -5:
                return ChromecastError.NotConnected;
            case -6:
                return ChromecastError.Busy;
            case -7:
                return ChromecastError.Cancelled;
            case -8:
                return ChromecastError.DeviceNotFound;
            case -9:
                return ChromecastError.TooLarge;
            case -10:
                return ChromecastError.Timeout;
            case -11:
                return ChromecastError.NetworkError;
            case -12:
                return ChromecastError.MediaError;
            case -13:
                return ChromecastError.NoMedia;
            case -14:
                return ChromecastError.PlatformMissing;
            case -15:
                return ChromecastError.ReceiverError;
            case -100:
                return ChromecastError.SdkError;
            default:
                return null;
        }
    }
}