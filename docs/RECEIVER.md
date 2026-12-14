# The receiver page

On a Chromecast the TV shows a web page: the receiver. The game sends it data and it draws. A sample is in the demo's included files:
`datafiles/receiver/` (`index.html`, `receiver.css`, `receiver.js`). It shows a shared map, the scores and whose turn it is.

Google's **Default Media Receiver** (`CC1AD845`, the extension option's default) needs no page and no account. It plays video, music and
pictures, and ignores the game's messages. For game data you need your own receiver.

## Work on it without a TV

1. Start the game with `chromecast_init({ simulate: true })` and connect.
2. On Windows, macOS or Linux call `url_open(chromecast_simulation_page_open())`: a browser on the same computer shows the page, and it
   is the simulated TV. The server answers only to 127.0.0.1. An HTML5 game opens the page in a window itself: call the function in the
   step of a click.
3. For the looks alone, open `index.html?demo=1` in a browser: a board with no game.

## Messages

`chromecast_message_send(struct)` arrives as JSON. The sample understands:

| From the game | |
|---|---|
| `{ type: "state", state: {...} }` | the whole board: always everything, so a TV that joins late is right at once |
| `{ type: "text", text: "..." }` | one line, large |
| `{ type: "ping", n: 1 }` | answered with `{ type: "pong", n: 1, view: "..." }` |

| To the game (`MessageReceived`) | |
|---|---|
| `{ type: "ready" }` | a game connected: send the whole board |

The channel is `urn:x-cast:com.gamemaker.tv` in both the page (`CHANNEL`) and the game (`chromecast_init`'s `channel`). Change both together.

## Put it on a real TV

This costs 5 US dollars once, and only you can do it: Google asks for an account and for its terms to be accepted. Check the steps at
https://developers.google.com/cast/docs/registration, they may have changed.

1. Put the folder on a web server. Testing can use http; publishing needs **https**.
2. Register at https://cast.google.com/publish.
3. Add a **Custom Receiver** with the address of `index.html`. You get an **application ID** (8 characters).
4. Put the ID in the extension option **Receiver app ID**. iOS also puts it in Info.plist, so set it there, not only in `chromecast_init`.
5. Until you publish, only registered TVs start the receiver. Add your Chromecast by its serial number, wait about 15 minutes and restart it.
6. To look inside the page on the TV, open `chrome://inspect` in Chrome on a computer in the same network.
7. Publish the receiver before you release the game.

## Google's rules that concern a game

From Google's Cast SDK terms and design checklist, read in December 2026; read them yourself before a release.

- Show Google's own Cast button (`chromecast_button_show`) at the top of every screen that has something to cast.
- Never connect to a TV without the player choosing it.
- The receiver protects the screen from burn-in. The sample moves its picture a little and gets darker after ten minutes without news.
- The receiver stores nothing on the TV and writes nothing personal in its log.
- TVs registered for development must not be given to others.
