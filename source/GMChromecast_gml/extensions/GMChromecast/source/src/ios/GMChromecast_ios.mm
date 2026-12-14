// GMChromecast on iOS: the commands of GMChromecast_Tools over Google's Cast SDK 4.8.6.
// Everything runs on the main thread, where GameMaker runs its game and the Cast SDK calls back. Answers and events go to GML
// as one JSON text each; the requests themselves (one answer each, time limit) live in GMChromecast_Tools.
#import "GMChromecast_ios.h"
#import "native/GMChromecastInternal_native.h"
#import <GoogleCast/GoogleCast.h>
#import <UIKit/UIKit.h>

using gm::wire::GMFunction;

namespace {
enum : int { kOk = 0, kNotSupported = -2, kInvalidArgument = -3, kNotConnected = -5, kCancelled = -7, kDeviceNotFound = -8,
    kTooLarge = -9, kTimeout = -10, kNetworkError = -11, kMediaError = -12, kNoMedia = -13, kReceiverError = -15, kSdkError = -100 };
enum : int { kNone = 0, kLoading, kPlaying, kPaused, kBuffering, kEnded, kFailed };

GMFunction g_event;

void emit(NSDictionary* event) {
    if (!g_event) return;
    NSData* data = [NSJSONSerialization dataWithJSONObject:event options:0 error:nil];
    if (data) g_event.call(std::string(static_cast<const char*>(data.bytes), data.length));
}

void answer(int rid, int code, NSString* error, NSInteger sdk) {
    emit(@{@"e" : @"response", @"rid" : @(rid), @"code" : @(code), @"error" : error ?: @"", @"sdk" : @(sdk)});
}

int error_of(NSError* error, int fallback) {
    switch (error.code) {
        case GCKErrorCodeNetworkError:
        case GCKErrorCodeNetworkNotReachable:
        case GCKErrorCodeChannelNotConnected:
        case GCKErrorCodeDeviceNotConnected:
        case GCKErrorCodeDisconnected: return kNetworkError;
        case GCKErrorCodeTimeout: return kTimeout;
        case GCKErrorCodeCancelled:
        case GCKErrorCodeReplaced:
        case GCKErrorCodeLaunchRequestCancelled: return kCancelled;
        case GCKErrorCodeMessageTooBig: return kTooLarge;
        case GCKErrorCodeApplicationNotFound:
        case GCKErrorCodeApplicationNotRunning: return kReceiverError;
        case GCKErrorCodeMediaLoadFailed:
        case GCKErrorCodeInvalidMediaPlayerState:
        case GCKErrorCodeMediaError: return kMediaError;
        case GCKErrorCodeNoMediaSession: return kNoMedia;
        default: return fallback;
    }
}

NSDictionary* device_of(GCKDevice* d) {
    return @{@"device_id" : d.uniqueID ?: @"", @"name" : d.friendlyName ?: @"", @"model" : d.modelName ?: @""};
}

UIViewController* top_controller() {
    UIWindow* window = nil;
    for (UIScene* scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] || scene.session.role != UIWindowSceneSessionRoleApplication) continue;
        for (UIWindow* w in static_cast<UIWindowScene*>(scene).windows)
            if (w.isKeyWindow || !window) window = w;
    }
    return window.rootViewController;
}
} // namespace

// Answers one request of the game when the SDK is done with it (the SDK keeps its delegate weakly: pending_ holds it)
@interface GMChromecastPending : NSObject <GCKRequestDelegate>
@property(nonatomic) int rid;
@property(nonatomic, strong) GCKRequest* request;
@end

static NSMutableSet<GMChromecastPending*>* g_pending;

@implementation GMChromecastPending
- (void)requestDidComplete:(GCKRequest*)request {
    answer(self.rid, kOk, @"", 0);
    [g_pending removeObject:self];
}
- (void)request:(GCKRequest*)request didFailWithError:(GCKError*)error {
    answer(self.rid, error_of(error, kSdkError), error.localizedDescription, error.code);
    [g_pending removeObject:self];
}
- (void)request:(GCKRequest*)request didAbortWithReason:(GCKRequestAbortReason)reason {
    answer(self.rid, kCancelled, @"replaced by a newer request", reason);
    [g_pending removeObject:self];
}
@end

@interface GMChromecastBridge : NSObject <GCKSessionManagerListener, GCKDiscoveryManagerListener, GCKGenericChannelDelegate, GCKRemoteMediaClientListener>
@property(nonatomic) BOOL running;
@property(nonatomic) BOOL suspended;
@property(nonatomic) BOOL resume;
@property(nonatomic) BOOL stopOnExit;
@property(nonatomic, copy) NSString* appId;
@property(nonatomic, copy) NSString* channelName;
@property(nonatomic, strong) GCKGenericChannel* channel;
@property(nonatomic, strong) GCKCastSession* session;
@property(nonatomic, strong) GCKRemoteMediaClient* media;
@property(nonatomic, strong) GCKUICastButton* button;
@end

@implementation GMChromecastBridge

+ (GMChromecastBridge*)shared {
    static GMChromecastBridge* bridge = [GMChromecastBridge new];
    return bridge;
}

- (int)start:(NSDictionary*)o {
    NSString* appId = o[@"app_id"];
    if (![GCKCastContext isSharedInstanceInitialized]) {
        GCKDiscoveryCriteria* criteria = [[GCKDiscoveryCriteria alloc] initWithApplicationID:appId];
        GCKCastOptions* options = [[GCKCastOptions alloc] initWithDiscoveryCriteria:criteria];
        options.physicalVolumeButtonsWillControlDeviceVolume = NO; // they belong to the game
        // iOS asks for the local network when the search starts: not before the player touches the Cast button
        options.startDiscoveryAfterFirstTapOnCastButton = YES;
        options.stopReceiverApplicationWhenEndingSession = [o[@"stop_on_exit"] boolValue];
        GCKError* error = nil;
        if (![GCKCastContext setSharedInstanceWithOptions:options error:&error]) {
            NSLog(@"GMChromecast: %@", error.localizedDescription);
            return error.code == GCKErrorCodeInvalidRequest ? kInvalidArgument : kSdkError;
        }
        self.appId = appId;
    } else if (self.appId && ![self.appId isEqualToString:appId]) {
        NSLog(@"GMChromecast: the Cast SDK takes one app ID per start of the game (%@)", self.appId);
        return kInvalidArgument;
    }
    self.channelName = o[@"channel"];
    self.resume = [o[@"resume"] boolValue];
    self.stopOnExit = [o[@"stop_on_exit"] boolValue];
    self.running = YES;
    GCKCastContext* context = GCKCastContext.sharedInstance;
    [context.sessionManager addListener:self];
    [context.discoveryManager addListener:self];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(castState) name:kGCKCastStateDidChangeNotification object:context];
    [self castState];
    GCKCastSession* s = context.sessionManager.currentCastSession;
    if (s && s.connectionState == GCKConnectionStateConnected) [self attach:s kind:@"resumed"];
    return kOk;
}

- (void)stop {
    if (!self.running) return;
    self.running = NO;
    GCKCastContext* context = GCKCastContext.sharedInstance;
    [self hideButton];
    [self detach];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [context.sessionManager removeListener:self];
    [context.discoveryManager removeListener:self];
    if (context.sessionManager.currentSession) [context.sessionManager endSessionAndStopCasting:self.stopOnExit];
    [g_pending removeAllObjects];
    self.suspended = NO;
}

- (void)castState {
    emit(@{@"e" : @"found", @"on" : @(GCKCastContext.sharedInstance.castState != GCKCastStateNoDevicesAvailable)});
}

// ---------------------------------------------------------------------------------------------------------- session

- (void)attach:(GCKCastSession*)s kind:(NSString*)kind {
    [self detach];
    self.suspended = NO;
    self.session = s;
    emit(@{@"e" : @"session", @"kind" : kind, @"device" : device_of(s.device)});
    self.channel = [[GCKGenericChannel alloc] initWithNamespace:self.channelName];
    self.channel.delegate = self;
    [s addChannel:self.channel];
    emit(@{@"e" : @"volume", @"level" : @(s.currentDeviceVolume), @"muted" : @(s.currentDeviceMuted)});
    self.media = s.remoteMediaClient;
    [self.media addListener:self];
    if (self.media.mediaStatus) [self sendMedia];
}

- (void)detach {
    [self.media removeListener:self];
    self.media = nil;
    if (self.channel) [self.session removeChannel:self.channel];
    self.channel = nil;
    self.session = nil;
}

- (void)over:(GCKSession*)s kind:(NSString*)kind error:(NSError*)error {
    [self detach];
    self.suspended = NO;
    // ended by the player or by the game: no error, or "cancelled" / "not running any more"
    BOOL ended = [kind isEqualToString:@"ended"];
    int code = error ? error_of(error, kSdkError) : (ended ? kOk : kSdkError);
    if (ended && (code == kCancelled || error.code == GCKErrorCodeApplicationNotRunning)) code = kOk;
    emit(@{@"e" : @"session", @"kind" : kind, @"device" : device_of(s.device), @"code" : @(code),
           @"error" : code == kOk ? @"" : (error.localizedDescription ?: @"the session could not be started"), @"sdk" : @(error.code)});
}

- (void)sessionManager:(GCKSessionManager*)m willStartCastSession:(GCKCastSession*)s {
    emit(@{@"e" : @"session", @"kind" : @"connecting", @"device" : device_of(s.device)});
}
- (void)sessionManager:(GCKSessionManager*)m didStartCastSession:(GCKCastSession*)s { [self attach:s kind:@"started"]; }
- (void)sessionManager:(GCKSessionManager*)m didFailToStartCastSession:(GCKCastSession*)s withError:(NSError*)error { [self over:s kind:@"failed" error:error]; }
- (void)sessionManager:(GCKSessionManager*)m didEndCastSession:(GCKCastSession*)s withError:(NSError*)error { [self over:s kind:@"ended" error:error]; }
- (void)sessionManager:(GCKSessionManager*)m didSuspendCastSession:(GCKCastSession*)s withReason:(GCKConnectionSuspendReason)reason {
    self.suspended = YES;
    emit(@{@"e" : @"session", @"kind" : @"suspended"});
}
- (void)sessionManager:(GCKSessionManager*)m willResumeCastSession:(GCKCastSession*)s {
    if (!self.suspended) emit(@{@"e" : @"session", @"kind" : @"connecting", @"device" : device_of(s.device)});
}
- (void)sessionManager:(GCKSessionManager*)m didResumeCastSession:(GCKCastSession*)s {
    // the SDK has no switch for it: a session from before this start of the game is left when { resume: false }
    if (!self.suspended && !self.resume) [m endSessionAndStopCasting:NO];
    else [self attach:s kind:@"resumed"];
}
- (void)sessionManager:(GCKSessionManager*)m castSession:(GCKCastSession*)s didReceiveDeviceVolume:(float)volume muted:(BOOL)muted {
    if (s == self.session) emit(@{@"e" : @"volume", @"level" : @(volume), @"muted" : @(muted)});
}

- (void)castChannel:(GCKGenericChannel*)c didReceiveTextMessage:(NSString*)text withNamespace:(NSString*)name {
    emit(@{@"e" : @"message", @"channel" : name, @"text" : text});
}

// ------------------------------------------------------------------------------------------------------------ media

- (void)remoteMediaClient:(GCKRemoteMediaClient*)client didUpdateMediaStatus:(GCKMediaStatus*)status { [self sendMedia]; }

- (void)sendMedia {
    GCKMediaStatus* s = self.media.mediaStatus;
    int state = kNone;
    switch (s ? s.playerState : GCKMediaPlayerStateUnknown) {
        case GCKMediaPlayerStatePlaying: state = kPlaying; break;
        case GCKMediaPlayerStatePaused: state = kPaused; break;
        case GCKMediaPlayerStateBuffering: state = kBuffering; break;
        case GCKMediaPlayerStateLoading: state = kLoading; break;
        case GCKMediaPlayerStateIdle:
            if (s.idleReason == GCKMediaPlayerIdleReasonFinished) state = kEnded;
            else if (s.idleReason == GCKMediaPlayerIdleReasonError) state = kFailed;
            break;
        default: break;
    }
    GCKMediaInformation* info = s.mediaInformation;
    NSTimeInterval duration = info.streamType == GCKMediaStreamTypeLive || !isfinite(info.streamDuration) ? 0 : MAX(0, info.streamDuration);
    NSTimeInterval position = state == kEnded ? duration : self.media.approximateStreamPosition;
    emit(@{@"e" : @"media", @"state" : @(state), @"position" : @(isfinite(position) ? MAX(0, position) : 0), @"duration" : @(duration),
           @"url" : info.contentURL.absoluteString ?: info.contentID ?: @"", @"title" : [info.metadata stringForKey:kGCKMetadataKeyTitle] ?: @"",
           @"error" : state == kFailed ? @"the TV could not play it" : @""});
}

- (GCKRequest*)load:(NSDictionary*)p {
    NSString* type = p[@"content_type"];
    GCKMediaMetadata* metadata = [[GCKMediaMetadata alloc] initWithMetadataType:[type hasPrefix:@"audio/"] ? GCKMediaMetadataTypeMusicTrack
        : [type hasPrefix:@"image/"] ? GCKMediaMetadataTypePhoto : GCKMediaMetadataTypeGeneric];
    [metadata setString:p[@"title"] forKey:kGCKMetadataKeyTitle];
    [metadata setString:p[@"subtitle"] forKey:kGCKMetadataKeySubtitle];
    NSURL* image = [p[@"image"] length] ? [NSURL URLWithString:p[@"image"]] : nil;
    if (image) [metadata addImage:[[GCKImage alloc] initWithURL:image width:480 height:360]];
    NSURL* url = [NSURL URLWithString:p[@"url"]];
    if (!url) return nil;
    GCKMediaInformationBuilder* b = [[GCKMediaInformationBuilder alloc] initWithContentURL:url];
    b.contentType = type;
    b.streamType = [type hasPrefix:@"image/"] ? GCKMediaStreamTypeNone : [p[@"live"] boolValue] ? GCKMediaStreamTypeLive : GCKMediaStreamTypeBuffered;
    b.metadata = metadata;
    GCKMediaLoadOptions* options = [GCKMediaLoadOptions new];
    options.autoplay = [p[@"autoplay"] boolValue];
    options.playPosition = [p[@"position"] doubleValue];
    return [self.media loadMedia:[b build] withOptions:options];
}

// --------------------------------------------------------------------------------------------------------- commands

- (void)wait:(int)rid for:(GCKRequest*)request {
    if (!request) {
        answer(rid, kInvalidArgument, @"not possible with these values", 0);
        return;
    }
    GMChromecastPending* p = [GMChromecastPending new];
    p.rid = rid;
    p.request = request;
    if (!g_pending) g_pending = [NSMutableSet new];
    [g_pending addObject:p];
    request.delegate = p;
}

- (void)run:(int)rid name:(NSString*)name with:(NSDictionary*)p {
    GCKCastContext* context = GCKCastContext.sharedInstance;
    if ([name isEqualToString:@"discovery_start"]) {
        [context.discoveryManager startDiscovery];
        [self didUpdateDeviceList];
        answer(rid, kOk, @"", 0);
    } else if ([name isEqualToString:@"discovery_stop"]) {
        [context.discoveryManager stopDiscovery];
        answer(rid, kOk, @"", 0);
    } else if ([name isEqualToString:@"picker"]) {
        [context.discoveryManager startDiscovery]; // without the Cast button nothing else would start it
        [context presentCastDialog];
        answer(rid, kOk, @"", 0);
    } else if ([name isEqualToString:@"button"]) {
        [self showButton:p];
        answer(rid, kOk, @"", 0);
    } else if ([name isEqualToString:@"button_hide"]) {
        [self hideButton];
        answer(rid, kOk, @"", 0);
    } else if ([name isEqualToString:@"connect"]) { // answered by the session's events, like disconnect
        GCKDevice* device = [context.discoveryManager deviceWithUniqueID:p[@"device_id"]];
        if (!device) answer(rid, kDeviceNotFound, @"no TV with this device_id", 0);
        else if (![context.sessionManager startSessionWithDevice:device]) answer(rid, kSdkError, @"the SDK refused to start a session", 0);
    } else if ([name isEqualToString:@"disconnect"]) {
        if (![context.sessionManager endSessionAndStopCasting:[p[@"stop"] boolValue]]) answer(rid, kNotConnected, @"there is no TV connected", 0);
    } else if (!self.session) {
        answer(rid, kNotConnected, @"there is no TV connected", 0);
    } else if ([name isEqualToString:@"message"]) {
        GCKError* error = nil;
        if ([self.channel sendTextMessage:p[@"text"] error:&error]) answer(rid, kOk, @"", 0);
        else answer(rid, error_of(error, kSdkError), error.localizedDescription ?: @"the message was not sent", error.code);
    } else if ([name isEqualToString:@"volume"]) {
        [self wait:rid for:[self.session setDeviceVolume:[p[@"level"] floatValue]]];
    } else if ([name isEqualToString:@"mute"]) {
        [self wait:rid for:[self.session setDeviceMuted:[p[@"on"] boolValue]]];
    } else if ([name isEqualToString:@"media_load"]) {
        [self wait:rid for:[self load:p]];
    } else if (!self.media.mediaStatus) {
        answer(rid, kNoMedia, @"nothing is loaded", 0);
    } else if ([name isEqualToString:@"media_play"]) {
        [self wait:rid for:[self.media play]];
    } else if ([name isEqualToString:@"media_pause"]) {
        [self wait:rid for:[self.media pause]];
    } else if ([name isEqualToString:@"media_stop"]) {
        [self wait:rid for:[self.media stop]];
    } else if ([name isEqualToString:@"media_seek"]) {
        GCKMediaSeekOptions* options = [GCKMediaSeekOptions new];
        options.interval = [p[@"position"] doubleValue];
        [self wait:rid for:[self.media seekWithOptions:options]];
    } else {
        answer(rid, kNotSupported, [@"unknown command " stringByAppendingString:name], 0);
    }
}

- (void)didUpdateDeviceList {
    GCKDiscoveryManager* d = GCKCastContext.sharedInstance.discoveryManager;
    NSMutableArray* list = [NSMutableArray array];
    for (NSUInteger i = 0; i < d.deviceCount; i++) [list addObject:device_of([d deviceAtIndex:i])];
    emit(@{@"e" : @"devices", @"devices" : list});
}

- (void)showButton:(NSDictionary*)p {
    UIView* root = top_controller().view;
    if (!root) return;
    if (!self.button) {
        self.button = [[GCKUICastButton alloc] initWithFrame:CGRectZero];
        self.button.tintColor = UIColor.whiteColor;
    }
    CGSize size = root.bounds.size;
    self.button.frame = CGRectMake([p[@"left"] doubleValue] * size.width, [p[@"top"] doubleValue] * size.height,
                                   [p[@"width"] doubleValue] * size.width, [p[@"height"] doubleValue] * size.height);
    if (self.button.superview != root) [root addSubview:self.button];
}

- (void)hideButton {
    [self.button removeFromSuperview];
    self.button = nil;
}

@end

@implementation GMChromecast
@end

// ---------------------------------------------------------------------------------------------------- raw functions

static NSDictionary* parse(std::string_view text) {
    NSData* data = [NSData dataWithBytes:text.data() length:text.size()];
    id o = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [o isKindOfClass:NSDictionary.class] ? o : nil;
}

std::string __chromecast_get_platform() { return "Cast iOS SDK " + std::string(kGCKFrameworkVersion.UTF8String ?: "4.8"); }

bool __chromecast_is_supported() { return true; }

std::int32_t __chromecast_start(std::string_view options, const GMFunction& on_event) {
    NSDictionary* o = parse(options);
    if (!o) return kInvalidArgument;
    if ([o[@"simulate"] boolValue]) return kOk; // the simulated TV lives in GML; its page needs a computer
    g_event = on_event;
    const int code = [GMChromecastBridge.shared start:o];
    if (code != kOk) g_event = GMFunction();
    return code;
}

std::int32_t __chromecast_command(double request, std::string_view name, std::string_view data) {
    NSString* n = [[NSString alloc] initWithBytes:name.data() length:name.size() encoding:NSUTF8StringEncoding];
    if ([n hasPrefix:@"page_"]) return kNotSupported;
    NSDictionary* p = parse(data);
    if (!p || !GMChromecastBridge.shared.running) return kInvalidArgument;
    [GMChromecastBridge.shared run:static_cast<int>(request) name:n with:p];
    return kOk;
}

std::int32_t __chromecast_stop() {
    g_event = GMFunction();
    [GMChromecastBridge.shared stop];
    return kOk;
}
