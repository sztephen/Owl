#import <Cocoa/Cocoa.h>

typedef NS_ENUM(NSInteger, PowerState) { Off, Authorizing, ClosedLid, DisplayOnly, Restoring, Recovery };
NSInteger SleepDisabled(void);
NSString *ProtectionReason(void);
@interface Power : NSObject
@property(readonly) PowerState state;
@property(copy) void (^changed)(void);
@property(readonly,copy) NSString *message;
- (void)start:(BOOL)closed;
- (void)stop;
- (void)endSession;
@property(readonly) BOOL approved;
- (void)recover;
- (void)check;
@end

@interface Hinge : NSObject
- (NSInteger)angle;
- (void)close;
@end
double Intensity(NSInteger angle, NSInteger limit);
