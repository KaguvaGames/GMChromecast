// GMChromecast for HTML5: the commands of GMChromecast_Tools over Google's Cast Web Sender (Chrome and Edge).
//
// Google's script (gstatic.com) is loaded the first time the game asks chromecast_is_supported() or calls chromecast_init, so
// a game that never does sends nothing to Google.
//
// Test mock: with ?chromecast_mock=1 in the page's address a small fake of Google's script is used instead (the end of this
// file), which finds two TVs that do not exist. Nothing reaches the network.
//
// Arguments: __chromecast_start gets an ExtensionCore buffer (u32 length + text + NUL, then the callback's u64 handle), the
// others plain values. Events are queued as packets and fetched by ExtensionCore once a frame.

(function () {
    "use strict";

    // ChromecastError
    var OK = 0, NOT_SUPPORTED = -2, INVALID_ARGUMENT = -3, NOT_CONNECTED = -5, CANCELLED = -7, TIMEOUT = -10, NETWORK_ERROR = -11,
        MEDIA_ERROR = -12, NO_MEDIA = -13, PLATFORM_MISSING = -14, RECEIVER_ERROR = -15, SDK_ERROR = -100;
    // ChromecastMedia
    var M_NONE = 0, M_LOADING = 1, M_PLAYING = 2, M_PAUSED = 3, M_BUFFERING = 4, M_ENDED = 5, M_FAILED = 6;
    var SENDER = "https://www.gstatic.com/cv/js/sender/v1/cast_sender.js?loadCastFramework=1";

    var mocked = /[?&]chromecast_mock=1/.test(location.search);
    var st = {
        queue: [], handle: null, running: false, simulate: false,
        asked: false, loaded: false, options: null, context: null,
        session: null, player: null, controller: null, ended: false, launcher: null, tv: null, tvOpen: false
    };

    // ---------------------------------------------------------------------------------------------------------- events

    function packet(handle, command, text) {
        var bytes = [];
        function u32(x) { bytes.push(x & 255, (x >>> 8) & 255, (x >>> 16) & 255, (x >>> 24) & 255); }
        u32(handle.lo); u32(handle.hi);
        bytes.push(command);
        if (command === 1) {                    // call with one argument: array (254) of 1, string (11)
            var t = new TextEncoder().encode(text);
            bytes.push(254, 1, 0, 11);
            u32(t.length);
            var head = new Uint8Array(bytes.length + t.length + 1);
            head.set(bytes); head.set(t, bytes.length);
            return head;
        }
        return new Uint8Array(bytes);
    }
    function emit(event) { if (st.handle) st.queue.push(packet(st.handle, 1, JSON.stringify(event))); }
    function answer(rid, code, error, sdk) { if (rid) emit({ e: "response", rid: rid, code: code, error: error || "", sdk: sdk || 0 }); }

    // chrome.cast.ErrorCode (a word) or chrome.cast.Error ({ code, description })
    function errorOf(e) {
        switch (e && e.code ? e.code : e) {
            case "cancel": return CANCELLED;
            case "timeout": return TIMEOUT;
            case "channel_error": return NETWORK_ERROR;
            case "session_error":
            case "receiver_unavailable": return RECEIVER_ERROR;
            case "load_media_failed": return MEDIA_ERROR;
            case "api_not_initialized":
            case "extension_missing": return PLATFORM_MISSING;
            case "invalid_parameter": return INVALID_ARGUMENT;
            default: return SDK_ERROR;
        }
    }
    function textOf(e) { return e && e.description ? e.code + ": " + e.description : String(e && e.code ? e.code : e); }
    function wait(rid, promise) {
        Promise.resolve(promise).then(function (error) {    // loadMedia and sendMessage resolve with an error word, or nothing
            if (error) answer(rid, errorOf(error), textOf(error)); else answer(rid, OK);
        }, function (error) { answer(rid, errorOf(error), textOf(error)); });
    }

    // ------------------------------------------------------------------------------------------------ Google's script

    function load() {
        if (st.asked) return;
        st.asked = true;
        window.__onGCastApiAvailable = function (available) {
            st.loaded = !!(available && window.cast && window.cast.framework && window.chrome && window.chrome.cast);
        };
        if (mocked) { installMock(); return; }
        var s = document.createElement("script");
        s.src = SENDER;
        s.async = true;
        s.onerror = function () { console.warn("GMChromecast: Google's Cast script could not be loaded"); };
        document.head.appendChild(s);
    }

    function deviceOf(s) {
        var d = s && s.getCastDevice ? s.getCastDevice() : null;
        return { device_id: d && d.label || "", name: d && d.friendlyName || "", model: "" };   // a browser keeps the model to itself
    }

    function start(o) {
        var F = cast.framework;
        st.options = o;
        st.context = F.CastContext.getInstance();
        st.context.setOptions({
            receiverApplicationId: o.app_id,
            autoJoinPolicy: o.resume ? chrome.cast.AutoJoinPolicy.ORIGIN_SCOPED : chrome.cast.AutoJoinPolicy.PAGE_SCOPED,
            resumeSavedSession: !!o.resume
        });
        st.context.addEventListener(F.CastContextEventType.CAST_STATE_CHANGED, onCastState);
        st.context.addEventListener(F.CastContextEventType.SESSION_STATE_CHANGED, onSession);
        onCastState({ castState: st.context.getCastState() });
        var s = st.context.getCurrentSession();
        if (s) attach(s, "resumed");
    }

    function stop() {
        hideButton();
        if (st.context) {
            var F = cast.framework;
            st.context.removeEventListener(F.CastContextEventType.CAST_STATE_CHANGED, onCastState);
            st.context.removeEventListener(F.CastContextEventType.SESSION_STATE_CHANGED, onSession);
            detach();
            if (st.context.getCurrentSession()) st.context.endCurrentSession(!!st.options.stop_on_exit);
        }
        st.context = null;
    }

    function onCastState(e) { emit({ e: "found", on: e.castState !== cast.framework.CastState.NO_DEVICES_AVAILABLE }); }

    function onSession(e) {
        var S = cast.framework.SessionState, s = e.session;
        switch (e.sessionState) {
            case S.SESSION_STARTING: emit({ e: "session", kind: "connecting", device: deviceOf(s) }); break;
            case S.SESSION_STARTED: attach(s, "started"); break;
            case S.SESSION_RESUMED: attach(s, "resumed"); break;
            case S.SESSION_START_FAILED:
                detach();
                emit({ e: "session", kind: "failed", code: errorOf(e.errorCode), error: String(e.errorCode || "the session could not be started") });
                break;
            case S.SESSION_ENDED:
                detach();
                emit({ e: "session", kind: "ended", code: e.errorCode && e.errorCode !== "cancel" ? errorOf(e.errorCode) : OK, error: String(e.errorCode || "") });
                break;
        }
    }

    // ---------------------------------------------------------------------------------------------------------- session

    function onMessage(channel, text) { emit({ e: "message", channel: channel, text: typeof text === "string" ? text : JSON.stringify(text) }); }
    function onVolume() { if (st.session) emit({ e: "volume", level: st.session.getVolume(), muted: !!st.session.isMute() }); }

    function attach(s, kind) {
        var F = cast.framework;
        detach();
        st.session = s;
        emit({ e: "session", kind: kind, device: deviceOf(s) });
        s.addMessageListener(st.options.channel, onMessage);
        s.addEventListener(F.SessionEventType.VOLUME_CHANGED, onVolume);
        onVolume();
        st.player = new F.RemotePlayer();
        st.controller = new F.RemotePlayerController(st.player);
        st.controller.addEventListener(F.RemotePlayerEventType.PLAYER_STATE_CHANGED, onMedia);
        st.controller.addEventListener(F.RemotePlayerEventType.IS_MEDIA_LOADED_CHANGED, onMedia);
        st.controller.addEventListener(F.RemotePlayerEventType.MEDIA_INFO_CHANGED, onMedia);
        if (s.getMediaSession()) onMedia();
    }

    function detach() {
        if (st.controller) {
            var T = cast.framework.RemotePlayerEventType;
            st.controller.removeEventListener(T.PLAYER_STATE_CHANGED, onMedia);
            st.controller.removeEventListener(T.IS_MEDIA_LOADED_CHANGED, onMedia);
            st.controller.removeEventListener(T.MEDIA_INFO_CHANGED, onMedia);
        }
        if (st.session) {
            st.session.removeMessageListener(st.options.channel, onMessage);
            st.session.removeEventListener(cast.framework.SessionEventType.VOLUME_CHANGED, onVolume);
        }
        st.session = st.player = st.controller = null;
    }

    function onMedia() {
        if (!st.session) return;
        var m = st.session.getMediaSession(), info = m && m.media, state = M_NONE, P = chrome.cast.media.PlayerState, I = chrome.cast.media.IdleReason;
        if (m) {
            if (m.playerState === P.PLAYING) state = M_PLAYING;
            else if (m.playerState === P.PAUSED) state = M_PAUSED;
            else if (m.playerState === P.BUFFERING) state = M_BUFFERING;
            else if (m.playerState === "LOADING") state = M_LOADING;
            else if (m.idleReason === I.FINISHED) state = M_ENDED;
            else if (m.idleReason === I.ERROR) state = M_FAILED;
        }
        var live = info && info.streamType === chrome.cast.media.StreamType.LIVE, duration = !live && info && info.duration > 0 ? info.duration : 0;
        emit({
            e: "media", state: state, position: state === M_ENDED ? duration : m && m.getEstimatedTime ? m.getEstimatedTime() || 0 : 0, duration: duration,
            url: info && (info.contentUrl || info.contentId) || "", title: info && info.metadata && info.metadata.title || "",
            error: state === M_FAILED ? "the TV could not play it" : ""
        });
    }

    function loadRequest(p) {
        var M = chrome.cast.media, info = new M.MediaInfo(p.url, p.content_type), picture = p.content_type.indexOf("image/") === 0;
        info.contentUrl = p.url;
        info.streamType = picture ? M.StreamType.OTHER : p.live ? M.StreamType.LIVE : M.StreamType.BUFFERED;
        info.metadata = picture ? new M.PhotoMediaMetadata() : p.content_type.indexOf("audio/") === 0 ? new M.MusicTrackMediaMetadata() : new M.GenericMediaMetadata();
        info.metadata.title = p.title;
        info.metadata.subtitle = p.subtitle;
        if (p.image) info.metadata.images = [new chrome.cast.Image(p.image)];
        var r = new M.LoadRequest(info);
        r.autoplay = p.autoplay;
        r.currentTime = p.position;
        return r;
    }

    function mediaCommand(rid, name, p) {
        var m = st.session.getMediaSession();
        if (!m) { answer(rid, NO_MEDIA, "nothing is loaded"); return; }
        var done = function () { answer(rid, OK); }, failed = function (e) { answer(rid, errorOf(e), textOf(e)); };
        if (name === "media_play") m.play(null, done, failed);
        else if (name === "media_pause") m.pause(null, done, failed);
        else if (name === "media_stop") m.stop(null, done, failed);
        else { var r = new chrome.cast.media.SeekRequest(); r.currentTime = p.position; m.seek(r, done, failed); }
    }

    // --------------------------------------------------------------------------------------------------- the Cast button

    function canvas() { return document.getElementById("canvas") || document.querySelector("canvas"); }

    function showButton(p) {
        if (!st.launcher) {
            st.launcher = document.createElement(mocked ? "button" : "google-cast-launcher");
            st.launcher.id = "gmchromecast_button";
            st.launcher.style.cssText = "position:fixed;z-index:10;border:0;background:none;padding:0;cursor:pointer;--connected-color:#4fc3f7;--disconnected-color:#fff";
            if (mocked) st.launcher.onclick = function () { if (st.context) st.context.requestSession().catch(function () {}); };
            document.body.appendChild(st.launcher);
        }
        var r = canvas().getBoundingClientRect(), s = st.launcher.style;
        s.left = r.left + p.left * r.width + "px";
        s.top = r.top + p.top * r.height + "px";
        s.width = p.width * r.width + "px";
        s.height = p.height * r.height + "px";
    }
    function hideButton() {
        if (st.launcher) st.launcher.remove();
        st.launcher = null;
    }

    // -------------------------------------------------------------------- the simulated TV's page, in a window of its own

    window.addEventListener("message", function (e) {
        if (!st.tv || e.source !== st.tv || e.origin !== location.origin || typeof e.data !== "string") return;
        if (!st.tvOpen) {
            st.tvOpen = true;
            emit({ e: "page", on: true });
        }
        if (e.data !== "hello") emit({ e: "page_text", text: e.data });
    });
    setInterval(function () {
        if (st.tv && st.tv.closed) pageGone();
    }, 500);
    function pageGone() {
        var was = st.tvOpen;
        st.tv = null;
        st.tvOpen = false;
        if (was) emit({ e: "page", on: false });
    }

    // --------------------------------------------------------------------------------------------------------- commands

    function command(rid, name, p) {
        switch (name) {
            case "page_open":
                st.tv = window.open(p.folder + "/index.html", "gmchromecast_tv", "width=960,height=540");
                st.tvOpen = false;
                return st.tv ? 1 : CANCELLED;
            case "page_close": if (st.tv) st.tv.close(); pageGone(); return OK;
            case "page_text": if (st.tvOpen) st.tv.postMessage(p.text, location.origin); return OK;
        }
        if (!st.context) return NOT_SUPPORTED;
        switch (name) {
            case "picker":
                st.context.requestSession().then(function (e) { if (e) answer(rid, errorOf(e), textOf(e)); else answer(rid, OK); },
                    function (e) { answer(rid, errorOf(e), textOf(e)); });
                return OK;
            case "button": showButton(p); answer(rid, OK); return OK;
            case "button_hide": hideButton(); answer(rid, OK); return OK;
            case "discovery_stop": answer(rid, OK); return OK;
            case "disconnect": st.context.endCurrentSession(!!p.stop); return OK;    // answered by the session's events
            case "discovery_start":
            case "connect": return NOT_SUPPORTED;                                     // a browser keeps the list to itself
        }
        if (!st.session) { answer(rid, NOT_CONNECTED, "there is no TV connected"); return OK; }
        switch (name) {
            case "message": wait(rid, st.session.sendMessage(st.options.channel, p.text)); return OK;
            case "volume": wait(rid, st.session.setVolume(p.level)); return OK;
            case "mute": wait(rid, st.session.setMute(p.on)); return OK;
            case "media_load": wait(rid, st.session.loadMedia(loadRequest(p))); return OK;
            case "media_play": case "media_pause": case "media_stop": case "media_seek": mediaCommand(rid, name, p); return OK;
        }
        return NOT_SUPPORTED;
    }

    // ---------------------------------------------------------------------------------------------------- raw functions

    function bufferOf(p) { return p instanceof ArrayBuffer ? p : p && p.buffer instanceof ArrayBuffer ? p.buffer : null; }
    function release() {
        if (st.handle) st.queue.push(packet(st.handle, 2));
        st.handle = null;
    }
    var api = {};

    api.__EXT_NATIVE____chromecast_get_platform = function () {
        return mocked ? "Cast Web Sender (mock)" : "Cast Web Sender" + (window.chrome && chrome.cast && chrome.cast.VERSION ? " " + chrome.cast.VERSION.join(".") : "");
    };
    api.__EXT_NATIVE____chromecast_is_supported = function () { load(); return st.loaded ? 1 : 0; };

    api.__EXT_NATIVE____chromecast_start = function (args) {
        var ab = bufferOf(args);
        if (!ab) return SDK_ERROR;
        var v = new DataView(ab), n = v.getUint32(0, true), at = 4 + n + 1, o;
        release();
        st.handle = { lo: v.getUint32(at, true), hi: v.getUint32(at + 4, true) };
        try { o = JSON.parse(new TextDecoder().decode(new Uint8Array(ab, 4, n))); } catch (e) { release(); return INVALID_ARGUMENT; }
        if (o.simulate) return OK;
        if (!st.loaded) { release(); return PLATFORM_MISSING; }
        try { start(o); } catch (e) { console.error("GMChromecast: " + e); stop(); release(); return SDK_ERROR; }
        return OK;
    };

    api.__EXT_NATIVE____chromecast_command = function (rid, name, data) {
        try { return command(+rid, name, JSON.parse(data)); }
        catch (e) { console.error("GMChromecast: " + name + ": " + e); return SDK_ERROR; }
    };

    api.__EXT_NATIVE____chromecast_stop = function () {
        stop();
        if (st.tv) st.tv.close();
        st.tv = null;
        st.tvOpen = false;
        release();
        return OK;
    };

    // ExtensionCore asks every frame: [254, u16 count, packets...]. What does not fit waits for the next frame; a packet
    // larger than the whole buffer answers -size, and ExtensionCore comes back with a larger one.
    api.__EXT_NATIVE__GMChromecast_invocation_handler = function (p, size) {
        if (st.queue.length === 0) return 0;
        var ab = bufferOf(p);
        if (!ab) return 0;
        var room = Math.min(size, ab.byteLength), count = 0, need = 3;
        while (count < st.queue.length && need + st.queue[count].length <= room) need += st.queue[count++].length;
        if (count === 0) return -st.queue[0].length;
        var u8 = new Uint8Array(ab), at = 3;
        u8[0] = 254; u8[1] = count & 255; u8[2] = count >>> 8;
        for (var k = 0; k < count; k++) { u8.set(st.queue[k], at); at += st.queue[k].length; }
        st.queue.splice(0, count);
        return need;
    };

    for (var f in api) window[f] = api[f];       // GameMaker calls extension functions as globals

    // ------------------------------------------------------------------------------------------------------------ mock

    // A stand-in for cast_sender.js: the same names and the same order of events, two TVs that do not exist. Its receiver
    // answers every message with { echo: <the message> }. window.GMCHROMECAST_MOCK lets a test cause trouble:
    // .cancel = true (the next picker is closed), .fail = "session_error" (the next session fails), .drop() (the TV goes away).
    // A game does the same with the messages { mock: "cancel" }, { mock: "fail" } and { mock: "drop" }.
    function installMock() {
        function Emitter() { this.map = {}; }
        Emitter.prototype.addEventListener = function (t, f) { (this.map[t] = this.map[t] || []).push(f); };
        Emitter.prototype.removeEventListener = function (t, f) { this.map[t] = (this.map[t] || []).filter(function (x) { return x !== f; }); };
        Emitter.prototype.fire = function (t, e) { (this.map[t] || []).slice().forEach(function (f) { f(e); }); };
        var ctl = window.GMCHROMECAST_MOCK = { cancel: false, fail: "", options: null, log: [], drop: function () { end("channel_error"); } };
        var castState = "NOT_CONNECTED", session = null, context = new Emitter();
        function later(f, ms) { setTimeout(f, ms || 30); }
        function setCast(s) { castState = s; context.fire("caststatechanged", { castState: s }); }
        function setSession(s, code) { context.fire("sessionstatechanged", { session: session, sessionState: s, errorCode: code }); }
        function end(code) {
            if (!session) return;
            session.over = true;
            setSession("SESSION_ENDED", code);
            session = null;
            setCast("NOT_CONNECTED");
        }

        function Media(request) {
            this.media = request.media;
            this.media.duration = 60;
            this.playerState = request.autoplay ? "PLAYING" : "PAUSED";
            this.idleReason = null;
            this.at = request.currentTime || 0;
            this.since = Date.now();
        }
        Media.prototype.getEstimatedTime = function () { return this.at + (this.playerState === "PLAYING" ? (Date.now() - this.since) / 1000 : 0); };
        Media.prototype.set = function (state, at, ok) {
            var me = this;
            later(function () { me.at = at; me.since = Date.now(); if (state) me.playerState = state; session.players.fire("playerStateChanged", {}); ok(); });
        };
        Media.prototype.play = function (r, ok) { this.set("PLAYING", this.getEstimatedTime(), ok); };
        Media.prototype.pause = function (r, ok) { this.set("PAUSED", this.getEstimatedTime(), ok); };
        Media.prototype.seek = function (r, ok) { this.set("", r.currentTime, ok); };
        Media.prototype.stop = function (r, ok) { this.idleReason = "CANCELLED"; this.set("IDLE", 0, ok); };

        function Session() { Emitter.call(this); this.players = new Emitter(); this.listeners = {}; this.volume = 0.5; this.mute = false; this.over = false; this.current = null; }
        Session.prototype = Object.create(Emitter.prototype);
        Session.prototype.getCastDevice = function () { return { label: "mock-1", friendlyName: "Mock TV" }; };
        Session.prototype.addMessageListener = function (ns, f) { this.listeners[ns] = f; };
        Session.prototype.removeMessageListener = function (ns) { delete this.listeners[ns]; };
        Session.prototype.sendMessage = function (ns, text) {
            var me = this;
            ctl.log.push(text);
            return new Promise(function (ok) {
                later(function () {
                    ok();
                    var m; try { m = JSON.parse(text); } catch (e) { m = text; }
                    if (m.mock === "cancel") ctl.cancel = true;
                    if (m.mock === "fail") ctl.fail = "session_error";
                    if (m.mock === "drop") ctl.drop();
                    later(function () { if (me.listeners[ns]) me.listeners[ns](ns, JSON.stringify({ echo: m })); });
                });
            });
        };
        Session.prototype.getVolume = function () { return this.volume; };
        Session.prototype.isMute = function () { return this.mute; };
        Session.prototype.setVolume = function (v) { var me = this; return new Promise(function (ok) { later(function () { me.volume = v; me.fire("volumechanged", {}); ok(); }); }); };
        Session.prototype.setMute = function (v) { var me = this; return new Promise(function (ok) { later(function () { me.mute = v; me.fire("volumechanged", {}); ok(); }); }); };
        Session.prototype.getMediaSession = function () { return this.current; };
        Session.prototype.loadMedia = function (request) {
            var me = this;
            return new Promise(function (ok, no) {
                later(function () {
                    if (/missing/.test(request.media.contentId)) { no("load_media_failed"); return; }
                    me.current = new Media(request);
                    me.players.fire("isMediaLoadedChanged", {});
                    ok();
                });
            });
        };

        context.setOptions = function (o) { ctl.options = o; };
        context.getCastState = function () { return castState; };
        context.getCurrentSession = function () { return session; };
        context.endCurrentSession = function () { later(function () { end(); }); };
        context.requestSession = function () {
            return new Promise(function (ok, no) {
                later(function () {
                    if (ctl.cancel) { ctl.cancel = false; no("cancel"); return; }
                    if (session) { ok(); return; }
                    session = new Session();
                    setCast("CONNECTING"); setSession("SESSION_STARTING");
                    later(function () {
                        if (ctl.fail) {
                            var code = ctl.fail;
                            ctl.fail = "";
                            setSession("SESSION_START_FAILED", code);
                            session = null;
                            setCast("NOT_CONNECTED");
                            no(code);
                            return;
                        }
                        setCast("CONNECTED"); setSession("SESSION_STARTED");
                        ok();
                    }, 100);
                });
            });
        };

        function Bag(a, b) { this.contentId = a; this.contentType = b; }
        window.chrome = window.chrome || {};
        window.chrome.cast = {
            AutoJoinPolicy: { ORIGIN_SCOPED: "origin_scoped", PAGE_SCOPED: "page_scoped" },
            Image: function (url) { this.url = url; },
            media: {
                PlayerState: { IDLE: "IDLE", PLAYING: "PLAYING", PAUSED: "PAUSED", BUFFERING: "BUFFERING" },
                IdleReason: { CANCELLED: "CANCELLED", INTERRUPTED: "INTERRUPTED", FINISHED: "FINISHED", ERROR: "ERROR" },
                StreamType: { BUFFERED: "BUFFERED", LIVE: "LIVE", OTHER: "OTHER" },
                MediaInfo: Bag, GenericMediaMetadata: Bag, MusicTrackMediaMetadata: Bag, PhotoMediaMetadata: Bag, SeekRequest: Bag,
                LoadRequest: function (info) { this.media = info; }
            }
        };
        window.cast = {
            framework: {
                CastContext: { getInstance: function () { return context; } },
                CastContextEventType: { CAST_STATE_CHANGED: "caststatechanged", SESSION_STATE_CHANGED: "sessionstatechanged" },
                CastState: { NO_DEVICES_AVAILABLE: "NO_DEVICES_AVAILABLE", NOT_CONNECTED: "NOT_CONNECTED" },
                SessionState: {
                    SESSION_STARTING: "SESSION_STARTING", SESSION_STARTED: "SESSION_STARTED", SESSION_START_FAILED: "SESSION_START_FAILED",
                    SESSION_ENDED: "SESSION_ENDED", SESSION_RESUMED: "SESSION_RESUMED"
                },
                SessionEventType: { VOLUME_CHANGED: "volumechanged" },
                RemotePlayerEventType: { PLAYER_STATE_CHANGED: "playerStateChanged", IS_MEDIA_LOADED_CHANGED: "isMediaLoadedChanged", MEDIA_INFO_CHANGED: "mediaInfoChanged" },
                RemotePlayer: function () {},
                RemotePlayerController: function () { return session.players; }
            }
        };
        later(function () { window.__onGCastApiAvailable(true); }, 200);
    }
})();
