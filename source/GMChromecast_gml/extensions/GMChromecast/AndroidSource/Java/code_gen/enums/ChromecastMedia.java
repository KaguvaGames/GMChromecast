// ##### extgen :: Auto-generated file do not edit!! #####

package ${YYAndroidPackageName}.enums;

public enum ChromecastMedia
{
    None((int)0),
    Loading((int)1),
    Playing((int)2),
    Paused((int)3),
    Buffering((int)4),
    Ended((int)5),
    Failed((int)6);

    private final int value;
    private ChromecastMedia(int v)
    {
        this.value = v;
    }
    public int value()
    {
        return this.value;
    }
    public static ChromecastMedia from(int v)
    {
        switch (v)
        {
            case 0:
                return ChromecastMedia.None;
            case 1:
                return ChromecastMedia.Loading;
            case 2:
                return ChromecastMedia.Playing;
            case 3:
                return ChromecastMedia.Paused;
            case 4:
                return ChromecastMedia.Buffering;
            case 5:
                return ChromecastMedia.Ended;
            case 6:
                return ChromecastMedia.Failed;
            default:
                return null;
        }
    }
}