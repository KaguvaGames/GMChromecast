package ${YYAndroidPackageName};

import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;

import com.google.android.gms.cast.framework.CastOptions;
import com.google.android.gms.cast.framework.OptionsProvider;
import com.google.android.gms.cast.framework.SessionProvider;
import com.google.android.gms.cast.framework.media.CastMediaOptions;

import java.util.List;

/**
 * What the Cast SDK asks for when it starts (named in AndroidManifest.xml, see tools/sync_yy.py).
 *
 * chromecast_init fills the fields below before it starts the SDK. Google Play services can also wake the app by itself, to
 * get back a session: then there is no chromecast_init yet and the app ID comes from the extension option.
 */
public class GMChromecastOptions implements OptionsProvider {

    static volatile String appId = null;
    static volatile boolean resume = true;
    static volatile boolean stopOnExit = true;

    @Override
    public CastOptions getCastOptions(Context context) {
        // no notification, lock screen or media session: a game's second screen is not a music player
        CastMediaOptions media = new CastMediaOptions.Builder()
                .setNotificationOptions(null)
                .setMediaSessionEnabled(false)
                .build();
        return new CastOptions.Builder()
                .setReceiverApplicationId(appId != null ? appId : manifestAppId(context))
                .setResumeSavedSession(resume)
                .setEnableReconnectionService(resume)
                .setStopReceiverApplicationWhenEndingSession(stopOnExit)
                .setCastMediaOptions(media)
                .build();
    }

    @Override
    public List<SessionProvider> getAdditionalSessionProviders(Context context) {
        return null;
    }

    static String manifestAppId(Context context) {
        try {
            ApplicationInfo info = context.getPackageManager().getApplicationInfo(context.getPackageName(), PackageManager.GET_META_DATA);
            String value = info.metaData == null ? null : info.metaData.getString("GMChromecast.app_id");
            if (value != null && value.startsWith("app:") && value.length() > 4) return value.substring(4);
        } catch (PackageManager.NameNotFoundException ignored) {
        }
        return "CC1AD845";
    }
}
