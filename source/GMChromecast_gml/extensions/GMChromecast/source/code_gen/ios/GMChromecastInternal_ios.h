// ##### extgen :: Auto-generated file do not edit!! #####

#import <Foundation/Foundation.h>

@interface GMChromecastInternal : NSObject
- (char*)__EXT_NATIVE____chromecast_get_platform;
- (double)__EXT_NATIVE____chromecast_is_supported;
- (double)__EXT_NATIVE____chromecast_start:(char*)__arg_buffer arg1:(double)__arg_buffer_length;
- (double)__EXT_NATIVE____chromecast_command:(double)request arg1:(char*)name arg2:(char*)data;
- (double)__EXT_NATIVE____chromecast_stop;
- (double)__EXT_NATIVE__GMChromecast_invocation_handler:(char*)__ret_buffer arg1:(double)__ret_buffer_length;
@end

