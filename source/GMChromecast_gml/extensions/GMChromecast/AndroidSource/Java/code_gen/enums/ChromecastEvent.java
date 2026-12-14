// ##### extgen :: Auto-generated file do not edit!! #####

package ${YYAndroidPackageName}.enums;

public enum ChromecastEvent
{
    StateChanged((int)0),
    DevicesChanged((int)1),
    SessionStarted((int)2),
    SessionResumed((int)3),
    SessionSuspended((int)4),
    SessionEnded((int)5),
    SessionFailed((int)6),
    MessageReceived((int)7),
    MediaStatus((int)8),
    VolumeChanged((int)9),
    SimulatedPage((int)12);

    private final int value;
    private ChromecastEvent(int v)
    {
        this.value = v;
    }
    public int value()
    {
        return this.value;
    }
    public static ChromecastEvent from(int v)
    {
        switch (v)
        {
            case 0:
                return ChromecastEvent.StateChanged;
            case 1:
                return ChromecastEvent.DevicesChanged;
            case 2:
                return ChromecastEvent.SessionStarted;
            case 3:
                return ChromecastEvent.SessionResumed;
            case 4:
                return ChromecastEvent.SessionSuspended;
            case 5:
                return ChromecastEvent.SessionEnded;
            case 6:
                return ChromecastEvent.SessionFailed;
            case 7:
                return ChromecastEvent.MessageReceived;
            case 8:
                return ChromecastEvent.MediaStatus;
            case 9:
                return ChromecastEvent.VolumeChanged;
            case 12:
                return ChromecastEvent.SimulatedPage;
            default:
                return null;
        }
    }
}