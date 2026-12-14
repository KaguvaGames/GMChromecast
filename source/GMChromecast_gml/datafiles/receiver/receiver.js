// The receiver's code. It runs in three places, with the same messages:
//   on a TV          through Google's Cast receiver framework
//   in a browser     on the computer that runs the game with chromecast_init({ simulate: true }), through a WebSocket to it
//   in a window      opened by an HTML5 game with the simulated TV, through postMessage
//
// From the game (chromecast_message_send):  { type: "state", state: {...} }   the shared map and the scores
//                                           { type: "text", text: "..." }     one line, large
//                                           { type: "ping", n: 1 }            answered with { type: "pong", n: 1, view }
// To the game:                              { type: "ready" }                 a game connected: send me everything
//
// Google's rules for receivers: protect the screen from burn-in, store nothing on the TV, log nothing personal.
(function () {
    "use strict";

    var CHANNEL = "urn:x-cast:com.gamemaker.tv"; // the same as chromecast_init's channel
    var FRAMEWORK = "https://www.gstatic.com/cast/sdk/libs/caf_receiver/v3/cast_receiver_framework.js";

    function $(id) { return document.getElementById(id); }
    var stage = $("stage"), send = function () {}, lastMessage = Date.now();

    // ------------------------------------------------------------------------------------------------- the game's views

    function show(view) { stage.className = view; }

    function showState(s) {
        show("game");
        var map = $("map");
        if (map.children.length !== s.cells.length) {
            map.textContent = "";
            map.style.gridTemplateColumns = "repeat(" + s.cols + ", 1fr)";
            s.cells.forEach(function (_, i) {
                var d = document.createElement("div");
                d.textContent = String.fromCharCode(65 + i % s.cols) + (Math.floor(i / s.cols) + 1);
                map.appendChild(d);
            });
        }
        s.cells.forEach(function (owner, i) {
            var d = map.children[i];
            d.className = (owner >= 0 ? "owned" : "") + (i === s.last_cell ? " last" : "");
            d.style.background = owner >= 0 ? s.players[owner].colour : "";
        });
        $("round").textContent = s.over ? "Final score" : "Round " + s.round + " of " + s.rounds;
        var scores = $("scores");
        scores.textContent = "";
        s.players.map(function (p, i) { return { p: p, i: i }; }).sort(function (a, b) { return b.p.score - a.p.score || a.i - b.i; }).forEach(function (e) {
            var li = document.createElement("li"), name = document.createElement("span"), score = document.createElement("span");
            name.textContent = e.p.name;          // textContent: a name from the game is never read as HTML
            score.textContent = e.p.score;
            li.style.setProperty("--c", e.p.colour);
            if (!s.over && e.i === s.turn) li.className = "turn";
            li.append(name, score);
            scores.appendChild(li);
        });
        $("last").textContent = s.last;
    }

    function onMessage(text) {
        var m;
        try { m = typeof text === "string" ? JSON.parse(text) : text; } catch (e) { m = { type: "text", text: text }; }
        if (!m) return;
        lastMessage = Date.now();
        stage.classList.remove("dim");
        if (m.type === "state") showState(m.state);
        else if (m.type === "text") { $("text_text").textContent = String(m.text); show("text"); }
        else if (m.type === "ping") send({ type: "pong", n: m.n, view: stage.className, round: $("round").textContent });
    }

    // Burn-in: the picture wanders by a few pixels every minute, and gets darker after ten minutes without news
    var step = 0;
    setInterval(function () {
        step++;
        stage.style.transform = "translate(" + Math.round(8 * Math.sin(step * 2.4)) + "px," + Math.round(6 * Math.cos(step * 2.4)) + "px)";
        if (Date.now() - lastMessage > 600000) stage.classList.add("dim");
    }, 60000);

    // ----------------------------------------------------------------------------------------------------------- on a TV

    function startOnTv() {
        var F = cast.framework, context = F.CastReceiverContext.getInstance(), player = context.getPlayerManager();
        send = function (data, to) { context.sendCustomMessage(CHANNEL, to, JSON.stringify(data)); };
        context.addCustomMessageListener(CHANNEL, function (e) { onMessage(e.data); });
        context.addEventListener(F.system.EventType.SENDER_CONNECTED, function (e) { send({ type: "ready" }, e.senderId); });
        // media plays in Google's own player, over the game's views
        player.addEventListener(F.events.EventType.PLAYER_LOADING, function () { document.body.classList.add("playing"); });
        player.addEventListener(F.events.EventType.MEDIA_FINISHED, function () { document.body.classList.remove("playing"); });
        var options = new F.CastReceiverOptions();
        options.disableIdleTimeout = true;       // a board shows for a long time without any media
        options.customNamespaces = {};
        options.customNamespaces[CHANNEL] = F.system.MessageType.STRING;
        context.start(options);
    }

    // ------------------------------------------------------------------------------------------------ as the simulated TV

    function fromGame(text) {                    // { type: "message" | "media", content }
        var m = JSON.parse(text);
        if (m.type === "message") onMessage(m.content);
        else if (m.type === "media") $("media").textContent = m.content.state === 0 ? "" :
            "media: " + (m.content.title || m.content.url) + " (" + ["", "loading", "playing", "paused", "buffering", "ended", "failed"][m.content.state] + ")";
    }
    function wrap(data) { return JSON.stringify({ type: "message", content: JSON.stringify(data) }); }

    function startInWindow() {
        window.addEventListener("message", function (e) { if (e.source === window.opener && e.origin === location.origin) fromGame(e.data); });
        send = function (data) { window.opener.postMessage(wrap(data), location.origin); };
        window.opener.postMessage("hello", location.origin);
        send({ type: "ready" });
    }

    function startInBrowser() {
        var ws = new WebSocket("ws://" + location.host + "/tv");
        ws.onopen = function () {
            send = function (data) { ws.send(wrap(data)); };
            $("idle_text").textContent = "Simulated TV: connect in the game";
            send({ type: "ready" });
        };
        ws.onmessage = function (e) { fromGame(e.data); };
        ws.onclose = function () {
            send = function () {};
            show("idle");
            $("idle_text").textContent = "The game is not running";
            setTimeout(startInBrowser, 1000);
        };
    }

    // ?demo=1 shows a board without any game, to work on the looks
    function demo() {
        var cells = [];
        for (var i = 0; i < 40; i++) cells.push([1, 2, 3, 10, 11, 19].indexOf(i) >= 0 ? 0 : [5, 6, 14, 22, 30].indexOf(i) >= 0 ? 1 : [24, 25, 33].indexOf(i) >= 0 ? 2 : -1);
        onMessage({ type: "state", state: { cols: 8, rows: 5, cells: cells, last_cell: 14, turn: 2, round: 5, rounds: 8, over: false, last: "BLUE takes G2: +4",
            players: [{ name: "RED", colour: "#ff6b5e", score: 31 }, { name: "BLUE", colour: "#5ab0ff", score: 24 }, { name: "GREEN", colour: "#66d17a", score: 18 }] } });
    }

    // On the simulated TV nothing is loaded from Google
    if (/[?&]demo=1/.test(location.search)) demo();
    else if (window.opener) startInWindow();
    else if (location.hostname === "127.0.0.1" || location.hostname === "localhost") startInBrowser();
    else {
        var s = document.createElement("script");
        s.src = FRAMEWORK;
        s.onload = startOnTv;
        document.head.appendChild(s);
    }
})();
