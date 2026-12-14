# Testing GMChromecast

## Checked without a TV

Everything below ran on one computer. Nothing was sent to a TV, and no TV was looked for.

| | Result |
|---|---|
| Windows | 153 passed, 0 failed |
| macOS | 153 passed, 0 failed |
| Linux | 153 passed, 0 failed |
| HTML5, headless Edge, with a stand-in for Google's script (`?chromecast_mock=1`) | 173 passed, 0 failed in Edge, with a stand-in for Google's script |
| Android 15 emulator | 138 passed, 0 failed in an Android 15 emulator, with the simulated TV only |
| iOS | the app links for device and simulator with Google's SDK; not started |

The autotest covers: answers before `init`, finding, connecting, messages both ways up to the 64 KB limit, media, volume, a lost and a returning
connection, errors and timeouts, shutting down and starting again, the party game's rules and that no card goes to the TV. On computers it
also opens the sample receiver page in a real browser (a small Perl stand-in on the Mac) and plays through it.

## Not checked

- Anything with a real TV, on any platform: finding it, the Cast button and picker, connecting, messages, media, volume.
- Google's Android and iOS code beyond compiling, linking and the answers without a TV.
- The sample page inside Google's receiver framework.
- Google's real web sender script. The web tests use the stand-in.

## With a real TV

You need a TV with Google Cast and a phone in the same Wi-Fi. Steps 1 to 5 need no account.

1. Install the demo on the phone. iOS asks for the local network: allow it.
2. Demo > Remote control. The Cast button appears at the top right when a TV is found. Tap it and choose the TV.
3. Expect `Connected to <your TV>` in the log, and Google's player on the TV.
4. **Play a film**, Pause, +30 s, Stop; change the volume on the phone and with the TV's remote: the number on the phone follows.
5. Put the phone in flight mode for 10 seconds, then back: `suspended`, then `resumed`. Close the game and start it again: it joins the TV.
6. With your receiver's ID ([docs/RECEIVER.md](docs/RECEIVER.md)) in the extension options: Demo > Party map. The TV shows the map, the phone only
   the cards. Play a whole game.
7. Join with a second phone: it must see the same TV; `Leave TV` on one must behave as you expect for the other.
8. The web build, from an https address in Chrome: steps 2 to 6.

## Run the autotest

| | |
|---|---|
| Windows | `bash tools/windows/all.sh <out folder>` (copies to the Windows PC, builds and runs there) |
| macOS | `bash tools/mac/sync_mac.sh`, then on the Mac `bash tools/mac/run_mac.sh` |
| iOS, build only | on the Mac `bash tools/mac/ios_build.sh`; it fetches Google's SDK the first time |
| HTML5 | `bash tools/web/run_web.sh <out folder>` |
| Android | `tools/android/build_apk.ps1 -Config Autotest`, then install the APK: the test starts by itself |

In the demo, **Tests** runs the same thing. Results are in `gmchromecast_autotest_log.txt` in the save folder.
