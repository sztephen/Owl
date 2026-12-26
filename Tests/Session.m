#define OWL_TEST 1
#import "main.m"
#include <assert.h>
#include <signal.h>
#include <sys/socket.h>
#include <sys/un.h>
#undef assert
#define assert(condition) do { if (!(condition)) { NSLog(@"Failed check at line %d: %s",__LINE__,#condition); abort(); } } while (0)
static void untilWithin(double seconds, BOOL (^done)(void)) {
    NSDate *timeout=[NSDate dateWithTimeIntervalSinceNow:seconds];
    while(!done() && timeout.timeIntervalSinceNow>0)
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.002]];
    assert(done());
}
static void until(BOOL (^done)(void)) { untilWithin(6,done); }
static pid_t guardPid(Power *power) {
    pid_t pid=0; socklen_t size=sizeof pid;
    assert(getsockopt([[power valueForKey:@"peer"] intValue],SOL_LOCAL,LOCAL_PEERPID,&pid,&size)==0 && pid>0);
    return pid;
}
static BOOL running(pid_t pid) { return kill(pid,0)==0; }
static BOOL ended(Power *power, pid_t guard) {
    return power.state==Off && [[power valueForKey:@"peer"] intValue]<0 && !running(guard);
}
static pid_t begin(Power *power) {
    [power start:YES];
    until(^BOOL{ return power.state==ClosedLid; });
    return guardPid(power);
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
        // The approval process must exit while the guard keeps its access.
        until(^BOOL{ return ![power valueForKey:@"task"]; });
        pid_t guard=guardPid(power);
        assert(power.approved && running(guard));
        [power start:NO]; assert(power.state==DisplayOnly); [power stop];
        for(int i=0;i<4;i++) {
            [power start:YES];
            until(^BOOL{ return power.state==ClosedLid; });
            assert(![power valueForKey:@"task"] && guardPid(power)==guard && power.approved);
            [power check];
            [power stop];
            until(^BOOL{ return power.state==Off; });
            assert(SleepDisabled()==0 && power.approved);
        }
        assert([[owl options] itemWithTitle:@"End Approval"]);
        [power endSession];
        assert(!power.approved);
        until(^BOOL{ return ended(power,guard); });
        assert(SleepDisabled()==0);
        NSLog(@"Five cycles, one simulated authorization, session closed");

        guard=begin(power);
        [power endSession];
        until(^BOOL{ return ended(power,guard); });
        assert(SleepDisabled()==0);

        guard=begin(power);
        kill(guard,SIGTERM);
        until(^BOOL{ return ended(power,guard); });
        assert(!power.approved && SleepDisabled()==0);

        guard=begin(power);
        kill(guard,SIGKILL);
        until(^BOOL{ return power.state==Recovery; });
        assert(!power.approved && SleepDisabled()==1);
        [power recover];
        until(^BOOL{ return power.state==Off; });
        assert(SleepDisabled()==0);
        NSLog(@"Ended, stopped and killed guards all recovered");

        [power start:YES]; [power stop];
        until(^BOOL{ return power.state==Off; });
        setenv("OWL_TEST_APPROVAL","decline",1);
        [power start:YES];
        until(^BOOL{ return power.state==Off; });
        assert(!power.approved && [power.message containsString:@"wasn’t enabled"]);
        setenv("OWL_TEST_APPROVAL","lost",1);
        [power start:YES];
        until(^BOOL{ return ![power valueForKey:@"task"]; });
        assert(power.state==Authorizing);
        [power stop]; assert(power.state==Off);
        [power start:YES];
        untilWithin(12,^BOOL{ return power.state==Off; });
        assert([power.message isEqual:@"Approval timed out"] && SleepDisabled()==0);
        unsetenv("OWL_TEST_APPROVAL");
        guard=begin(power);
        [power endSession];
        until(^BOOL{ return ended(power,guard); });
        NSLog(@"Cancelled, declined and lost approvals all recovered");
    }
}
