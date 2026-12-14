"""Brings GMChromecast.yy up to date after an extgen run (extgen's patch mode owns only the native file's function list).

Sets, every time (safe to run again): the targets, GMChromecast.js with the same functions for HTML5, the extension
options, the iOS pod / Info.plist text, the Android manifest and gradle text, and the HTML5 fixes of ExtensionCore.
Run:  python tools/sync_yy.py"""
import copy, json, os, sys, uuid

N = "GMChromecast"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GML = os.path.join(ROOT, "source", N + "_gml")
YY = os.path.join(GML, "extensions", N, N + ".yy")
HTML5 = 32
LABEL, BOOL, STRING = 5, 0, 2

# 23.0.0 pulls in mediarouter 1.9, which needs Android Gradle plugin 9.1 and API 37; GameMaker 2024.14 has 8.8
CAST_ANDROID = "22.3.1"
CAST_IOS = "4.8.6"


def option(name, opt_type, default, display="", description=""):
    return {"$GMExtensionOption": "", "%Name": name, "defaultValue": default, "description": description,
            "displayName": display, "exportToINI": False, "extensionId": None,
            "guid": str(uuid.uuid5(uuid.NAMESPACE_URL, "gmchromecast-option-" + name)), "hidden": False, "listItems": [],
            "name": name, "optType": opt_type, "resourceType": "GMExtensionOption", "resourceVersion": "2.0"}


OPTIONS = [
    option("__label_receiver", LABEL, "Receiver:"),
    option("app_id", STRING, "CC1AD845", "Receiver app ID",
           "The application ID of your receiver page from the Google Cast developer console. CC1AD845 is Google's Default "
           "Media Receiver: it plays video, music and pictures, and ignores the game's messages."),
    option("__label_ios", LABEL, "iOS:"),
    option("ios_local_network", BOOL, "True", "Add the local network texts",
           "Adds NSLocalNetworkUsageDescription and NSBonjourServices to Info.plist: without them iOS finds no TV. Turn it "
           "off only when another extension adds them, and add _googlecast._tcp and _<app ID>._googlecast._tcp there."),
    option("ios_local_network_text", STRING, "This game looks for TVs in your network to show the game on them.",
           "Local network text", "iOS shows it when it asks the player for access to the local network."),
]

IOS = """
<YYIosCocoaPods>
pod 'google-cast-sdk', '%s'
</YYIosCocoaPods>

<YYIosPlist>
<toExpand condition='${YYEXTOPT_GMChromecast_ios_local_network}'>
<key>NSLocalNetworkUsageDescription</key>
<string>${YYEXTOPT_GMChromecast_ios_local_network_text}</string>
<key>NSBonjourServices</key>
<array>
<string>_googlecast._tcp</string>
<string>_${YYEXTOPT_GMChromecast_app_id}._googlecast._tcp</string>
</array>
</toExpand>
</YYIosPlist>
""" % CAST_IOS

# "app:" in front of the ID: the manifest would turn an ID such as 12345678 or 1E234567 into a number
ANDROID = """
<YYAndroidManifestManifestInject>
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
</YYAndroidManifestManifestInject>

<YYAndroidManifestApplicationInject>
<meta-data android:name="com.google.android.gms.cast.framework.OPTIONS_PROVIDER_CLASS_NAME" android:value="${YYAndroidPackageName}.GMChromecastOptions" />
<meta-data android:name="GMChromecast.app_id" android:value="app:${YYEXTOPT_GMChromecast_app_id}" />
</YYAndroidManifestApplicationInject>

<YYAndroidGradleDependencies>
implementation 'com.google.android.gms:play-services-cast-framework:%s'
implementation 'androidx.mediarouter:mediarouter:1.8.1'
</YYAndroidGradleDependencies>
""" % CAST_ANDROID


def framework(name, weak=False):
    return {"$GMExtensionFrameworkEntry": "", "%Name": name, "embed": 0, "name": name,
            "resourceType": "GMExtensionFrameworkEntry", "resourceVersion": "2.0", "weakReference": weak}


# Two HTML5 problems of the generated dispatcher and ExtensionCore, found with GMMaps:
#  1. the HTML5 compiler does not know an extension function as a value: call it from a GML function;
#  2. the HTML5 runner reads a buffer_string only up to the buffer's used size, which the extension's bytes never move.
DISPATCHER_OLD = "new __GMNativeFunctionDispatcher(__%s_invocation_handler, " % N
DISPATCHER_NEW = """new __GMNativeFunctionDispatcher(function(_buffer, _size) {
        // tools/sync_yy.py: HTML5 can't pass an extension function as a value, and reads strings only up to the
        // buffer's used size, which the extension's bytes don't move.
        var _n = __%s_invocation_handler(_buffer, _size);
        if (_n > 0 && os_browser != browser_not_a_browser)
        {
            var _async = __ext_core_get_async_buffer();
            buffer_poke(_async, 0, buffer_u8, 254);
            buffer_set_used_size(_async, _n);
        }
        return _n;
    }, """ % N

# ExtensionCore: in an HTML5 build ptr() of a function is 0 and ds_map takes every int64 key for the same key, so all
# callbacks would share one handle. The same text as in GMMaps and GMTapTap, so the copies of ExtensionCore stay equal.
CORE_PATCHES = [
    ("static __next_handle",
     "    var _handle = int64(ptr(_callable));\n",
     "    var _handle = int64(ptr(_callable));\n"
     "    // GMMaps (tools/sync_yy.py): ptr() of a function is 0 in HTML5 builds; give each registration its own number\n"
     "    static __next_handle = 0;\n"
     "    if (_handle == 0) _handle = int64(++__next_handle);\n"),
    ("var _key = os_browser",
     "    var _ref = ds_map_find_value(_map, _handle);\n",
     "    // GMMaps (tools/sync_yy.py): ds_map treats every int64 key as one key in HTML5 builds: key by the text there\n"
     "    var _key = os_browser != browser_not_a_browser ? string(_handle) : _handle;\n"
     "    var _ref = ds_map_find_value(_map, _key);\n"),
    ("ds_map_add(_map, _key, _ref);", "ds_map_add(_map, _handle, _ref);", "ds_map_add(_map, _key, _ref);"),
    ("GMMaps: the same key as",
     "\t    var _handle = buffer_read(_buf, buffer_u64);\n",
     "\t    var _handle = buffer_read(_buf, buffer_u64);\n"
     "\t    if (os_browser != browser_not_a_browser) _handle = string(_handle); // GMMaps: the same key as __ext_core_function_register\n"),
]


def patch(path, patches):
    with open(path, encoding="utf-8", newline="") as f:
        text = f.read()
    crlf, changed = "\r\n" in text, 0
    for marker, old, new in patches:
        if marker in text:
            continue
        if crlf:
            old, new = old.replace("\n", "\r\n"), new.replace("\n", "\r\n")
        if text.count(old) != 1:
            sys.exit("%s changed (%r): check the HTML5 patches in tools/sync_yy.py" % (os.path.basename(path), marker))
        text, changed = text.replace(old, new), changed + 1
    if changed:
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text)
    print("%s: %d HTML5 patch(es) applied, %d already in" % (os.path.basename(path), changed, len(patches) - changed))


def main():
    with open(YY, encoding="utf-8") as f:
        d = json.load(f)
    native = next(f for f in d["files"] if f["filename"] == N + ".ext")
    native["copyToTargets"] = 9223372036854775807 & ~HTML5
    native["final"] = "__chromecast_stop"
    if not any(f["name"] == "__chromecast_stop" for f in native["functions"]):
        sys.exit(N + ".yy has no __chromecast_stop: run extgen first")
    js = copy.deepcopy(native)
    js.update(filename=N + ".js", copyToTargets=HTML5, kind=5, ProxyFiles=[], final="")
    for fn in js["functions"]:
        fn["kind"] = 5
    d["files"] = [native, js]
    d["description"] = "Google Cast: a TV as the game's second screen (Android, iOS, HTML5)"
    d["options"] = OPTIONS
    d["ioscodeinjection"] = IOS.replace("\n", "\r\n")
    d["androidcodeinjection"] = ANDROID.replace("\n", "\r\n")
    d["androidPermissions"] = []
    d["iosSystemFrameworkEntries"] = [framework(n + ".framework") for n in ("Foundation", "UIKit")]
    d["iosThirdPartyFrameworkEntries"] = [framework(N + ".xcframework")]
    with open(YY, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print("%s.yy: %d functions, %d options" % (N, len(native["functions"]), len(OPTIONS)))
    patch(os.path.join(GML, "scripts", "ExtensionCore_api", "ExtensionCore_api.gml"), CORE_PATCHES)
    patch(os.path.join(GML, "scripts", N + "_API", N + "_API.gml"), [("tools/sync_yy.py: HTML5 can't", DISPATCHER_OLD, DISPATCHER_NEW)])


if __name__ == "__main__":
    sys.exit(main())
