package ${YYAndroidPackageName};

import ${YYAndroidPackageName}.GMExtWire.GMFunction;

import android.app.Activity;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.ContextThemeWrapper;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;

import androidx.mediarouter.app.MediaRouteButton;
import androidx.mediarouter.app.MediaRouteChooserDialog;
import androidx.mediarouter.app.MediaRouteControllerDialog;
import androidx.mediarouter.media.MediaRouteSelector;
import androidx.mediarouter.media.MediaRouter;

import com.google.android.gms.cast.Cast;
import com.google.android.gms.cast.CastDevice;
import com.google.android.gms.cast.CastStatusCodes;
import com.google.android.gms.cast.MediaInfo;
import com.google.android.gms.cast.MediaLoadRequestData;
import com.google.android.gms.cast.MediaMetadata;
import com.google.android.gms.cast.MediaSeekOptions;
import com.google.android.gms.cast.MediaStatus;
import com.google.android.gms.cast.framework.CastContext;
import com.google.android.gms.cast.framework.CastSession;
import com.google.android.gms.cast.framework.CastState;
import com.google.android.gms.cast.framework.CastStateListener;
import com.google.android.gms.cast.framework.SessionManagerListener;
import com.google.android.gms.cast.framework.media.RemoteMediaClient;
import com.google.android.gms.common.ConnectionResult;
import com.google.android.gms.common.GoogleApiAvailability;
import com.google.android.gms.common.api.PendingResult;
import com.google.android.gms.common.api.Status;
import com.google.android.gms.common.images.WebImage;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * GMChromecast on Android: the commands of GMChromecast_Tools over the Cast Application Framework.
 *
 * GameMaker calls on its game thread; the Cast SDK wants the main thread. So every command is posted there, and every answer
 * and event goes back as one JSON text through GMFunction, which ExtensionCore queues for the game thread.
 * The requests themselves (one answer each, time limit) live in GMChromecast_Tools.
 */
public class GMChromecast extends GMChromecastInternal {

    private static final String TAG = "yoyo";

    // ChromecastError
    private static final int OK = 0, NOT_SUPPORTED = -2, INVALID_ARGUMENT = -3, NOT_CONNECTED = -5, CANCELLED = -7,
            DEVICE_NOT_FOUND = -8, TOO_LARGE = -9, TIMEOUT = -10, NETWORK_ERROR = -11, MEDIA_ERROR = -12, NO_MEDIA = -13,
            PLATFORM_MISSING = -14, RECEIVER_ERROR = -15, SDK_ERROR = -100;
    // ChromecastMedia
    private static final int M_NONE = 0, M_LOADING = 1, M_PLAYING = 2, M_PAUSED = 3, M_BUFFERING = 4, M_ENDED = 5, M_FAILED = 6;

    private final Handler main = new Handler(Looper.getMainLooper());
    private volatile GMFunction onEvent = null;
    private volatile boolean available = false;

    // Everything below belongs to the main thread
    private boolean running = false;
    private int epoch = 0;
    private String channel = "";
    private CastContext cast = null;
    private final List<Runnable> waiting = new ArrayList<>(); // commands from before the SDK was ready
    private ExecutorService loader = null;
    private CastSession session = null;
    private RemoteMediaClient media = null;
    private boolean suspended = false;
    private boolean discovering = false;
    private MediaRouteButton button = null;

    private static Activity activity() { return RunnerActivity.CurrentActivity; }

    // ---------------------------------------------------------------------------------------------------- raw functions

    @Override
    public String __chromecast_get_platform() { return "Cast Android SDK 22.3.1"; }

    @Override
    public boolean __chromecast_is_supported() {
        if (!available) {
            Activity a = activity();
            available = a != null && GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(a) == ConnectionResult.SUCCESS;
        }
        return available;
    }

    @Override
    public int __chromecast_start(String options, GMFunction on_event) {
        final JSONObject o;
        try {
            o = new JSONObject(options);
        } catch (JSONException e) {
            return INVALID_ARGUMENT;
        }
        if (o.optBoolean("simulate")) return OK; // the simulated TV lives in GML; its page needs a computer
        if (!__chromecast_is_supported()) return PLATFORM_MISSING;
        onEvent = on_event;
        main.post(() -> start(o));
        return OK;
    }

    @Override
    public int __chromecast_command(double request, String name, String data) {
        if (name.startsWith("page_")) return NOT_SUPPORTED;
        final JSONObject p;
        try {
            p = new JSONObject(data);
        } catch (JSONException e) {
            return INVALID_ARGUMENT;
        }
        final int rid = (int) request;
        main.post(() -> {
            if (!running) return;
            if (cast == null) waiting.add(() -> run(rid, name, p));
            else run(rid, name, p);
        });
        return OK;
    }

    @Override
    public int __chromecast_stop() {
        onEvent = null;
        main.post(this::stop);
        return OK;
    }

    // ---------------------------------------------------------------------------------------------------------- events

    private void emit(Object... fields) {
        GMFunction f = onEvent;
        if (f == null) return;
        JSONObject o = new JSONObject();
        try {
            for (int i = 0; i + 1 < fields.length; i += 2) o.put((String) fields[i], fields[i + 1]);
        } catch (JSONException e) {
            Log.e(TAG, "GMChromecast: " + e);
            return;
        }
        f.call(o.toString());
    }

    private void answer(int rid, int code, String error, int sdk) {
        emit("e", "response", "rid", rid, "code", code, "error", error, "sdk", sdk);
    }

    private void answer(int rid) { answer(rid, OK, "", 0); }

    private void answer(int rid, PendingResult<?> result) {
        result.setResultCallback(r -> {
            Status s = r.getStatus();
            if (s.isSuccess()) answer(rid);
            else answer(rid, errorOf(s.getStatusCode()), textOf(s), s.getStatusCode());
        });
    }

    private static String textOf(Status s) {
        String text = s.getStatusMessage();
        return text != null && !text.isEmpty() ? text : CastStatusCodes.getStatusCodeString(s.getStatusCode());
    }

    private static int errorOf(int code) {
        switch (code) {
            case CastStatusCodes.SUCCESS: return OK;
            case CastStatusCodes.NETWORK_ERROR: return NETWORK_ERROR;
            case CastStatusCodes.TIMEOUT: return TIMEOUT;
            case CastStatusCodes.CANCELED: return CANCELLED;
            case CastStatusCodes.APPLICATION_NOT_FOUND:
            case CastStatusCodes.APPLICATION_NOT_RUNNING: return RECEIVER_ERROR;
            case CastStatusCodes.MESSAGE_TOO_LARGE: return TOO_LARGE;
            case CastStatusCodes.FAILED: return MEDIA_ERROR;
            default: return SDK_ERROR;
        }
    }

    private static JSONObject deviceOf(CastSession s) {
        CastDevice d = s == null ? null : s.getCastDevice();
        JSONObject o = new JSONObject();
        try {
            o.put("device_id", d == null ? "" : d.getDeviceId());
            o.put("name", d == null || d.getFriendlyName() == null ? "" : d.getFriendlyName());
            o.put("model", d == null || d.getModelName() == null ? "" : d.getModelName());
        } catch (JSONException ignored) {
        }
        return o;
    }

    // ------------------------------------------------------------------------------------------------- start and stop

    private void start(JSONObject o) {
        stop();
        running = true;
        channel = o.optString("channel");
        final String appId = o.optString("app_id");
        // read by the SDK when it starts, which happens here the first time
        GMChromecastOptions.appId = appId;
        GMChromecastOptions.resume = o.optBoolean("resume", true);
        GMChromecastOptions.stopOnExit = o.optBoolean("stop_on_exit", true);
        final int mine = ++epoch;
        if (loader == null) loader = Executors.newSingleThreadExecutor();
        CastContext.getSharedInstance(activity().getApplicationContext(), loader).addOnCompleteListener(task -> main.post(() -> {
            if (!running || mine != epoch) return;
            if (!task.isSuccessful()) {
                String why = String.valueOf(task.getException());
                Log.e(TAG, "GMChromecast: the Cast SDK did not start: " + why);
                emit("e", "session", "kind", "failed", "code", PLATFORM_MISSING, "error", "the Cast SDK did not start: " + why);
                waiting.clear(); // their time limit answers them
                return;
            }
            cast = task.getResult();
            if (!appId.equals(cast.getCastOptions().getReceiverApplicationId())) cast.setReceiverApplicationId(appId);
            cast.addCastStateListener(stateListener);
            cast.getSessionManager().addSessionManagerListener(sessionListener, CastSession.class);
            stateListener.onCastStateChanged(cast.getCastState());
            CastSession s = cast.getSessionManager().getCurrentCastSession();
            if (s != null && s.isConnected()) attach(s, "resumed");
            List<Runnable> list = new ArrayList<>(waiting);
            waiting.clear();
            for (Runnable r : list) r.run();
        }));
    }

    private void stop() {
        if (!running) return;
        running = false;
        epoch++;
        waiting.clear();
        stopDiscovery();
        hideButton();
        detach();
        if (cast != null) {
            cast.removeCastStateListener(stateListener);
            cast.getSessionManager().removeSessionManagerListener(sessionListener, CastSession.class);
            if (cast.getSessionManager().getCurrentSession() != null) cast.getSessionManager().endCurrentSession(GMChromecastOptions.stopOnExit);
            cast = null;
        }
        suspended = false;
    }

    private final CastStateListener stateListener = state -> emit("e", "found", "on", state != CastState.NO_DEVICES_AVAILABLE);

    private final SessionManagerListener<CastSession> sessionListener = new SessionManagerListener<CastSession>() {
        @Override public void onSessionStarting(CastSession s) { emit("e", "session", "kind", "connecting", "device", deviceOf(s)); }
        @Override public void onSessionStarted(CastSession s, String id) { attach(s, "started"); }
        @Override public void onSessionStartFailed(CastSession s, int code) { over(s, "failed", code, true); }
        @Override public void onSessionEnding(CastSession s) { }
        @Override public void onSessionEnded(CastSession s, int code) { over(s, "ended", code, false); }
        @Override public void onSessionResuming(CastSession s, String id) {
            if (!suspended) emit("e", "session", "kind", "connecting", "device", deviceOf(s));
        }
        @Override public void onSessionResumed(CastSession s, boolean wasSuspended) { attach(s, "resumed"); }
        @Override public void onSessionResumeFailed(CastSession s, int code) { over(s, suspended ? "ended" : "failed", code, true); }
        @Override public void onSessionSuspended(CastSession s, int reason) {
            suspended = true;
            emit("e", "session", "kind", "suspended");
        }
    };

    private void over(CastSession s, String kind, int code, boolean failed) {
        detach();
        suspended = false;
        int error = errorOf(code);
        if (error == MEDIA_ERROR || (failed && error == OK)) error = SDK_ERROR;
        emit("e", "session", "kind", kind, "device", deviceOf(s), "code", error, "error", error == OK ? "" : CastStatusCodes.getStatusCodeString(code), "sdk", code);
    }

    private void attach(CastSession s, String kind) {
        detach();
        suspended = false;
        session = s;
        emit("e", "session", "kind", kind, "device", deviceOf(s));
        try {
            s.setMessageReceivedCallbacks(channel, (device, namespace, text) -> emit("e", "message", "channel", namespace, "text", text));
        } catch (Exception e) {
            Log.e(TAG, "GMChromecast: no messages on " + channel + ": " + e);
        }
        s.addCastListener(castListener);
        sendVolume();
        media = s.getRemoteMediaClient();
        if (media != null) {
            media.registerCallback(mediaListener);
            if (media.getMediaStatus() != null) sendMedia();
        }
    }

    private void detach() {
        if (media != null) media.unregisterCallback(mediaListener);
        media = null;
        if (session != null) {
            session.removeCastListener(castListener);
            try {
                session.removeMessageReceivedCallbacks(channel);
            } catch (Exception ignored) { // already disconnected
            }
        }
        session = null;
    }

    private final Cast.Listener castListener = new Cast.Listener() {
        @Override public void onVolumeChanged() { sendVolume(); }
    };

    private void sendVolume() {
        if (session == null) return;
        try {
            double level = session.getVolume();
            emit("e", "volume", "level", Double.isNaN(level) ? 1.0 : level, "muted", session.isMute());
        } catch (Exception ignored) { // not connected any more: the session's own event follows
        }
    }

    private final RemoteMediaClient.Callback mediaListener = new RemoteMediaClient.Callback() {
        @Override public void onStatusUpdated() { sendMedia(); }
        @Override public void onMetadataUpdated() { sendMedia(); }
    };

    private void sendMedia() {
        if (media == null) return;
        MediaStatus s = media.getMediaStatus();
        MediaInfo info = media.getMediaInfo();
        int state = M_NONE;
        if (s != null) {
            switch (s.getPlayerState()) {
                case MediaStatus.PLAYER_STATE_PLAYING: state = M_PLAYING; break;
                case MediaStatus.PLAYER_STATE_PAUSED: state = M_PAUSED; break;
                case MediaStatus.PLAYER_STATE_BUFFERING: state = M_BUFFERING; break;
                case MediaStatus.PLAYER_STATE_LOADING: state = M_LOADING; break;
                case MediaStatus.PLAYER_STATE_IDLE:
                    if (s.getIdleReason() == MediaStatus.IDLE_REASON_FINISHED) state = M_ENDED;
                    else if (s.getIdleReason() == MediaStatus.IDLE_REASON_ERROR) state = M_FAILED;
                    break;
                default: break;
            }
        }
        String url = "", title = "";
        double duration = 0;
        if (info != null) {
            url = info.getContentUrl() != null ? info.getContentUrl() : info.getContentId();
            if (info.getMetadata() != null && info.getMetadata().getString(MediaMetadata.KEY_TITLE) != null) title = info.getMetadata().getString(MediaMetadata.KEY_TITLE);
            if (info.getStreamType() != MediaInfo.STREAM_TYPE_LIVE) duration = Math.max(0, info.getStreamDuration()) / 1000.0;
        }
        emit("e", "media", "state", state, "position", state == M_ENDED ? duration : media.getApproximateStreamPosition() / 1000.0,
                "duration", duration, "url", url == null ? "" : url, "title", title, "error", state == M_FAILED ? "the TV could not play it" : "");
    }

    // ------------------------------------------------------------------------------------------------------- commands

    private void run(int rid, String name, JSONObject p) {
        try {
            switch (name) {
                case "discovery_start": startDiscovery(); answer(rid); return;
                case "discovery_stop": stopDiscovery(); answer(rid); return;
                case "picker": showPicker(); answer(rid); return;
                case "button": showButton(p); answer(rid); return;
                case "button_hide": hideButton(); answer(rid); return;
                case "connect": connect(rid, p.optString("device_id")); return;        // answered by the session's events
                case "disconnect": cast.getSessionManager().endCurrentSession(p.optBoolean("stop", true)); return; // the same
                default: break;
            }
            if (session == null || !session.isConnected()) {
                answer(rid, NOT_CONNECTED, "there is no TV connected", 0);
                return;
            }
            switch (name) {
                case "message": answer(rid, session.sendMessage(channel, p.getString("text"))); return;
                case "volume": session.setVolume(p.getDouble("level")); answer(rid); return;
                case "mute": session.setMute(p.getBoolean("on")); answer(rid); return;
                default: break;
            }
            if (media == null || (!name.equals("media_load") && !media.hasMediaSession())) {
                answer(rid, NO_MEDIA, "nothing is loaded", 0);
                return;
            }
            switch (name) {
                case "media_load": answer(rid, media.load(loadRequest(p))); return;
                case "media_play": answer(rid, media.play()); return;
                case "media_pause": answer(rid, media.pause()); return;
                case "media_stop": answer(rid, media.stop()); return;
                case "media_seek":
                    answer(rid, media.seek(new MediaSeekOptions.Builder().setPosition((long) (p.getDouble("position") * 1000)).build()));
                    return;
                default: answer(rid, NOT_SUPPORTED, "unknown command " + name, 0);
            }
        } catch (Exception e) {
            answer(rid, SDK_ERROR, name + ": " + e, 0);
        }
    }

    private static MediaLoadRequestData loadRequest(JSONObject p) throws JSONException {
        String type = p.getString("content_type");
        MediaMetadata m = new MediaMetadata(type.startsWith("audio/") ? MediaMetadata.MEDIA_TYPE_MUSIC_TRACK
                : type.startsWith("image/") ? MediaMetadata.MEDIA_TYPE_PHOTO : MediaMetadata.MEDIA_TYPE_GENERIC);
        m.putString(MediaMetadata.KEY_TITLE, p.optString("title"));
        m.putString(MediaMetadata.KEY_SUBTITLE, p.optString("subtitle"));
        if (!p.optString("image").isEmpty()) m.addImage(new WebImage(Uri.parse(p.getString("image"))));
        String url = p.getString("url");
        MediaInfo info = new MediaInfo.Builder(url)
                .setContentUrl(url)
                .setContentType(type)
                .setStreamType(type.startsWith("image/") ? MediaInfo.STREAM_TYPE_NONE : p.optBoolean("live") ? MediaInfo.STREAM_TYPE_LIVE : MediaInfo.STREAM_TYPE_BUFFERED)
                .setMetadata(m)
                .build();
        return new MediaLoadRequestData.Builder().setMediaInfo(info).setAutoplay(p.optBoolean("autoplay", true))
                .setCurrentTime((long) (p.optDouble("position", 0) * 1000)).build();
    }

    // ---------------------------------------------------------------------------------------- finding and choosing a TV

    private MediaRouteSelector selector() {
        MediaRouteSelector s = cast.getMergedSelector();
        return s != null ? s : MediaRouteSelector.EMPTY;
    }

    private final MediaRouter.Callback routes = new MediaRouter.Callback() {
        @Override public void onRouteAdded(MediaRouter r, MediaRouter.RouteInfo route) { sendDevices(); }
        @Override public void onRouteRemoved(MediaRouter r, MediaRouter.RouteInfo route) { sendDevices(); }
        @Override public void onRouteChanged(MediaRouter r, MediaRouter.RouteInfo route) { sendDevices(); }
    };
    private String lastDevices = "";

    private void startDiscovery() {
        if (!discovering) {
            MediaRouter.getInstance(activity()).addCallback(selector(), routes,
                    MediaRouter.CALLBACK_FLAG_REQUEST_DISCOVERY | MediaRouter.CALLBACK_FLAG_PERFORM_ACTIVE_SCAN);
            discovering = true;
        }
        lastDevices = "";
        sendDevices();
    }

    private void stopDiscovery() {
        if (discovering) MediaRouter.getInstance(activity()).removeCallback(routes);
        discovering = false;
    }

    private List<MediaRouter.RouteInfo> castRoutes() {
        List<MediaRouter.RouteInfo> list = new ArrayList<>();
        for (MediaRouter.RouteInfo r : MediaRouter.getInstance(activity()).getRoutes())
            if (!r.isDefault() && r.isEnabled() && r.matchesSelector(selector())) list.add(r);
        return list;
    }

    // the Cast device behind a route, so that the ID is the same one the session reports
    private static String idOf(MediaRouter.RouteInfo r) {
        CastDevice d = CastDevice.getFromBundle(r.getExtras());
        return d != null ? d.getDeviceId() : r.getId();
    }

    private void sendDevices() {
        if (cast == null) return;
        JSONArray list = new JSONArray();
        try {
            for (MediaRouter.RouteInfo r : castRoutes()) {
                CastDevice d = CastDevice.getFromBundle(r.getExtras());
                JSONObject o = new JSONObject();
                o.put("device_id", idOf(r));
                o.put("name", r.getName());
                o.put("model", d != null && d.getModelName() != null ? d.getModelName() : "");
                list.put(o);
            }
        } catch (JSONException ignored) {
        }
        String text = list.toString();
        if (text.equals(lastDevices)) return; // a route changes often (volume ...), the list does not
        lastDevices = text;
        emit("e", "devices", "devices", list);
    }

    private void connect(int rid, String id) {
        for (MediaRouter.RouteInfo r : castRoutes()) {
            if (!idOf(r).equals(id)) continue;
            MediaRouter.getInstance(activity()).selectRoute(r); // the Cast SDK starts the session
            return;
        }
        answer(rid, DEVICE_NOT_FOUND, "no TV with this device_id", 0);
    }

    private ContextThemeWrapper themed() { return new ContextThemeWrapper(activity(), androidx.appcompat.R.style.Theme_AppCompat); }

    private void showPicker() {
        if (cast.getSessionManager().getCurrentCastSession() != null) {
            new MediaRouteControllerDialog(themed()).show();
            return;
        }
        MediaRouteChooserDialog dialog = new MediaRouteChooserDialog(themed());
        dialog.setRouteSelector(selector());
        dialog.show();
    }

    private void showButton(JSONObject p) {
        // Dialogs of our own: MediaRouteButton's are fragments, which take the game's theme and fail without an AppCompat one
        if (button == null) {
            button = new MediaRouteButton(themed()) {
                @Override public boolean performClick() {
                    if (cast != null) showPicker();
                    return true;
                }
            };
            button.setRouteSelector(selector());
        }
        View root = activity().getWindow().getDecorView();
        int w = Math.max(1, root.getWidth()), h = Math.max(1, root.getHeight());
        FrameLayout.LayoutParams at = new FrameLayout.LayoutParams(Math.max(1, (int) (p.optDouble("width") * w)), Math.max(1, (int) (p.optDouble("height") * h)));
        at.leftMargin = (int) (p.optDouble("left") * w);
        at.topMargin = (int) (p.optDouble("top") * h);
        if (button.getParent() == null) activity().addContentView(button, at);
        else button.setLayoutParams(at);
    }

    private void hideButton() {
        if (button != null && button.getParent() instanceof ViewGroup) ((ViewGroup) button.getParent()).removeView(button);
        button = null;
    }
}
