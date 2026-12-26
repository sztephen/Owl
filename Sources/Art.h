#import <Cocoa/Cocoa.h>
typedef NS_ENUM(NSInteger, OwlColor) { Snoozing, Awake, OpenOnly, Waiting, Warning };
NSImage *MenuOwl(OwlColor color);
void WriteIconSet(NSString *folder);
void DrawGlow(NSRect rect);
@interface Glow : NSObject
- (void)prepare;
- (void)previewIntensity:(double)value;
- (void)setIntensity:(double)intensity;
- (void)reset;
@end
