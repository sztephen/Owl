#define OWL_TEST 1
#import "main.m"
#include <assert.h>
#undef assert
#define assert(condition) do { if (!(condition)) { NSLog(@"Failed check at line %d: %s",__LINE__,#condition); abort(); } } while (0)
static void until(BOOL (^done)(void)) {
    NSDate *timeout=[NSDate dateWithTimeIntervalSinceNow:6];
    while(!done() && timeout.timeIntervalSinceNow>0)
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.002]];
    assert(done());
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        Owl *owl=[Owl new];
        [NSApp finishLaunching];
        [owl applicationDidFinishLaunching:[NSNotification notificationWithName:NSApplicationDidFinishLaunchingNotification object:NSApp]];
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.4]];
        NSStatusItem *item=[owl valueForKey:@"item"];
        NSMenu *menu=[owl options];
        assert(item.isVisible && item.button.window.frame.size.height>0 && item.button.image.isTemplate);
        assert([menu itemWithTitle:@"Preview Blue Grid"] && [menu itemWithTitle:@"Start Blue Grid At"].submenu.numberOfItems==8);
        if(![NSUserDefaults.standardUserDefaults objectForKey:@"GlowAngle"])
            assert([[menu itemWithTitle:@"Start Blue Grid At"].submenu itemWithTitle:@"65°"].state==NSControlStateValueOn);
        NSLog(@"Owl status item %@, menu has %ld entries",NSStringFromRect(item.button.window.frame),menu.numberOfItems);
        Power *power=[owl valueForKey:@"power"];
        assert(power.state==Off);
        if(ProtectionReason()) return 0;
        [power start:YES];
        assert(power.state==Authorizing);
        until(^BOOL{ return power.state!=Authorizing; });
        NSLog(@"Session state %ld, %@",power.state,power.message ?: @"no errors");
        assert(power.state==ClosedLid && !item.button.image.isTemplate);
        assert([owl options].numberOfItems>5);
        until(^BOOL{ return [[owl valueForKey:@"degrees"] integerValue]>=0; });
        Glow *glow=[owl valueForKey:@"glow"];
        [glow setIntensity:Intensity(65,65)];
        NSWindow *overlay=[glow valueForKey:@"window"];
        assert(overlay.visible && overlay.ignoresMouseEvents && !overlay.isKeyWindow);
        assert(CGDisplayIsBuiltin([overlay.screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue]));
        until(^BOOL{ return ![[glow valueForKey:@"animating"] boolValue]; });
        NSView *mesh=[glow valueForKey:@"mesh"];
        assert(fabs(mesh.alphaValue-.12)<.001);
        double fadeStart=Now();
        [glow setIntensity:Intensity(60,65)];
        assert(mesh.alphaValue<.121);
        __block int changes=0;
        __block double previous=mesh.alphaValue;
        until(^BOOL{
            assert(mesh.alphaValue>=previous-.00001);
            if(mesh.alphaValue>previous) changes++;
            previous=mesh.alphaValue;
            return ![[glow valueForKey:@"animating"] boolValue];
        });
        NSLog(@"Hinge fade sampled at %d distinct levels over %.3f s",changes,Now()-fadeStart);
        assert(changes>8 && fabs(mesh.alphaValue-Intensity(60,65))<.001);
        [power stop];
        until(^BOOL{ return !overlay.visible; });
        until(^BOOL{ return power.state==Off; });
        assert(item.button.image.isTemplate && SleepDisabled()==0);
        NSTask *guard=[power valueForKey:@"task"];
        assert(power.approved && guard.running);
        [power start:NO]; assert(power.state==DisplayOnly); [power stop];
        for(int i=0;i<4;i++) {
            [power start:YES];
            until(^BOOL{ return power.state==ClosedLid; });
            assert([power valueForKey:@"task"]==guard && power.approved);
            [power check];
            [power stop];
            until(^BOOL{ return power.state==Off; });
            assert(SleepDisabled()==0 && power.approved);
        }
        assert([[owl options] itemWithTitle:@"End Approval"]);
        [power endSession];
        until(^BOOL{ return !guard.running; });
        assert(!power.approved && SleepDisabled()==0);
        NSLog(@"Five cycles, one simulated authorization, session closed");
    }
}
