#import "Art.h"
#import "Power.h"
#import <ServiceManagement/ServiceManagement.h>

static NSArray<NSNumber *> *GlowAngles(void) { return @[@20,@35,@50,@55,@65,@70,@75,@90]; }

@interface Owl : NSObject <NSApplicationDelegate>
@end

@implementation Owl {
    NSStatusItem *_item;
    Power *_power;
    Hinge *_hinge;
    Glow *_glow;
    NSTimer *_sensorTimer;
    NSInteger _degrees, _limit;
    dispatch_queue_t _readQueue;
    BOOL _reading;
    NSUInteger _generation;
    NSTimeInterval _lastMotion, _previewUntil;
    BOOL _quitting;
}
static NSTimeInterval Now(void) { return NSProcessInfo.processInfo.systemUptime; }
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    _power=[Power new]; _hinge=[Hinge new]; _glow=[Glow new];
    _readQueue=dispatch_queue_create("local.stephen.Owl.hinge",DISPATCH_QUEUE_SERIAL);
    _limit=[NSUserDefaults.standardUserDefaults integerForKey:@"GlowAngle"];
    if(![GlowAngles() containsObject:@(_limit)]) _limit=65;
    _degrees=-1;
    _item=[NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    NSStatusBarButton *b=_item.button;
    b.target=self; b.action=@selector(click:);
    [b sendActionOn:NSEventMaskLeftMouseUp|NSEventMaskRightMouseUp];
    __weak Owl *owner=self;
    _power.changed=^{ [owner refresh]; };
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(thermal:) name:NSProcessInfoThermalStateDidChangeNotification object:nil];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(wake:) name:NSWorkspaceDidWakeNotification object:nil];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(locked:) name:NSWorkspaceSessionDidResignActiveNotification object:nil];
    [self refresh];
}
- (void)locked:(NSNotification *)note { [_power endSession]; }
- (void)thermal:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(),^{ [self->_power check]; });
}
- (void)wake:(NSNotification *)note { [_power check]; [self refresh]; }
- (void)applicationDidChangeScreenParameters:(NSNotification *)notification {
    [_glow reset]; [self updateGlow];
}
- (BOOL)isBlue { return _power.state==ClosedLid; }
- (NSString *)status {
    switch(_power.state) {
        case Off: return @"Owl is off";
        case Authorizing: return _power.approved ? @"Turning on…" : @"Waiting for approval…";
        case Restoring: return @"Restoring sleep…";
        case ClosedLid: return @"Awake with lid open or closed";
        case DisplayOnly: return @"Awake with lid open only";
        case Recovery: return @"Sleep needs attention";
    }
}
- (void)refresh {
    OwlColor color=Snoozing;
    switch(_power.state) {
        case Off: break;
        case Authorizing: case Restoring: color=Waiting; break;
        case Recovery: color=Warning; break;
        case DisplayOnly: color=OpenOnly; break;
        case ClosedLid: color=Awake; break;
    }
    NSStatusBarButton *b=_item.button;
    b.image=MenuOwl(color);
    NSString *detail=_power.message ? [@"\n" stringByAppendingString:_power.message] : @"";
    b.toolTip=[NSString stringWithFormat:@"%@%@\nClick to toggle • Right-click for options",self.status,detail];
    [b setAccessibilityLabel:[@"Owl — " stringByAppendingString:self.status]];
    [_sensorTimer invalidate]; _sensorTimer=nil; _generation++; _reading=NO;
    if(self.isBlue) [self sample:nil];
    else {
        Hinge *sensor=_hinge;
        dispatch_async(_readQueue,^{ [sensor close]; });
        _degrees=-1; _previewUntil=0; [_glow previewIntensity:0];
    }
    if(_quitting && (_power.state==Off || _power.state==Recovery)) {
        _quitting=NO;
        [NSApp replyToApplicationShouldTerminate:_power.state==Off];
    }
}
- (void)updateGlow {
    if(Now()<_previewUntil) { [_glow previewIntensity:1]; return; }
    double target=self.isBlue ? Intensity(_degrees,_limit) : 0;
    if(_previewUntil) { _previewUntil=0; [_glow previewIntensity:target]; }
    else [_glow setIntensity:target];
}
- (void)sample:(NSTimer *)timer {
    if(_reading || !self.isBlue) return;
    _reading=YES;
    NSUInteger token=_generation;
    dispatch_async(_readQueue,^{
        NSInteger n=self->_hinge.angle;
        dispatch_async(dispatch_get_main_queue(),^{
            if(token!=self->_generation) return;
            self->_reading=NO;
            [self applyAngle:n];
        });
    });
}
- (void)applyAngle:(NSInteger)n {
    if(n!=_degrees) {
        if(_degrees>=0 && n>=0) _lastMotion=Now();
        if(n>_limit && n<_limit+20 && _degrees>=_limit+20) [_glow prepare];
        _degrees=n;
        [self updateGlow];
    }
    BOOL moving=Now()-_lastMotion<.55;
    NSTimeInterval delay=n<0 ? 3 : (moving ? 1./60 : (n<5 ? .4 : (n<_limit+15 ? 1./16 : .1)));
    if(_sensorTimer && fabs(_sensorTimer.timeInterval-delay)<.001) return;
    [_sensorTimer invalidate];
    _sensorTimer=[NSTimer timerWithTimeInterval:delay target:self selector:@selector(sample:) userInfo:nil repeats:YES];
    _sensorTimer.tolerance=delay*.08;
    [NSRunLoop.mainRunLoop addTimer:_sensorTimer forMode:NSRunLoopCommonModes];
}
- (void)click:(id)sender {
    NSEvent *event=NSApp.currentEvent;
    if(event.type==NSEventTypeRightMouseUp || (event.modifierFlags & (NSEventModifierFlagControl|NSEventModifierFlagOption))) {
        [self showMenu]; return;
    }
    [self toggle:sender];
}
- (void)toggle:(id)sender {
    switch(_power.state) {
        case Off: [_power start:YES]; break;
        case ClosedLid: case DisplayOnly: case Authorizing: [_power stop]; break;
        case Restoring: break;
        case Recovery: [_power recover]; break;
    }
}
- (void)openOnly:(id)sender { [_power start:NO]; }
- (void)preview:(id)sender {
    _previewUntil=Now()+3;
    [self updateGlow];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{ [self updateGlow]; });
}
- (void)threshold:(NSMenuItem *)item {
    _limit=item.tag;
    [NSUserDefaults.standardUserDefaults setInteger:_limit forKey:@"GlowAngle"];
    [self updateGlow];
}
- (void)login:(id)sender {
    SMAppService *service=SMAppService.mainAppService;
    NSError *error=nil;
    if(service.status==SMAppServiceStatusRequiresApproval) { [SMAppService openSystemSettingsLoginItems]; return; }
    if(service.status==SMAppServiceStatusEnabled) [service unregisterAndReturnError:&error];
    else [service registerAndReturnError:&error];
    if(error) [NSApp presentError:error];
    else if(service.status==SMAppServiceStatusRequiresApproval) [SMAppService openSystemSettingsLoginItems];
}
- (void)endApproval:(id)sender { [_power endSession]; }
- (void)quit:(id)sender { [NSApp terminate:sender]; }
- (NSMenuItem *)add:(NSString *)text action:(SEL)action to:(NSMenu *)menu {
    NSMenuItem *item=[menu addItemWithTitle:text action:action keyEquivalent:@""];
    item.target=self;
    item.enabled=action!=NULL;
    return item;
}
- (NSMenu *)options {
    NSMenu *menu=[NSMenu new]; menu.autoenablesItems=NO;
    [self add:self.status action:NULL to:menu];
    if(_power.message) [self add:_power.message action:NULL to:menu];
    if(_power.state==ClosedLid) [self add:@"Turn off before putting Mac in a bag" action:NULL to:menu];
    [menu addItem:NSMenuItem.separatorItem];
    switch(_power.state) {
        case Off:
            [self add:@"Keep Awake with Lid Closed" action:@selector(toggle:) to:menu];
            [self add:@"Keep Awake with Lid Open Only" action:@selector(openOnly:) to:menu]; break;
        case Recovery: [self add:@"Restore Normal Sleep…" action:@selector(toggle:) to:menu]; break;
        case Authorizing: [self add:@"Cancel" action:@selector(toggle:) to:menu]; break;
        case Restoring: break;
        default: [self add:@"Turn Off Owl" action:@selector(toggle:) to:menu];
    }
    [menu addItem:NSMenuItem.separatorItem];
    Hinge *snapshot=self.isBlue ? nil : [Hinge new];
    NSInteger current=self.isBlue?_degrees:snapshot.angle;
    [snapshot close];
    [self add:current<0 ? @"Lid sensor unavailable" : [NSString stringWithFormat:@"Lid angle   %ld°",current] action:NULL to:menu];
    NSMenu *angles=[NSMenu new];
    for(NSNumber *angle in GlowAngles()) {
        NSMenuItem *choice=[self add:[NSString stringWithFormat:@"%@°",angle] action:@selector(threshold:) to:angles];
        choice.tag=angle.integerValue; choice.state=choice.tag==_limit;
    }
    NSMenuItem *angleItem=[self add:@"Start Blue Grid At" action:NULL to:menu];
    angleItem.submenu=angles; angleItem.enabled=YES;
    [self add:@"Preview Blue Grid" action:@selector(preview:) to:menu];
    [menu addItem:NSMenuItem.separatorItem];
    SMAppServiceStatus login=SMAppService.mainAppService.status;
    NSMenuItem *start=[self add:login==SMAppServiceStatusRequiresApproval?@"Approve in Login Items…":@"Open at Login" action:@selector(login:) to:menu];
    start.state=login==SMAppServiceStatusEnabled;
    if(_power.approved && _power.state==Off) [self add:@"End Approval" action:@selector(endApproval:) to:menu];
    [self add:@"Quit Owl" action:@selector(quit:) to:menu].keyEquivalent=@"q";
    return menu;
}
- (void)showMenu {
    NSMenu *menu=[self options];
    [_item.button highlight:YES];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSMinY(_item.button.bounds)-3) inView:_item.button];
    [_item.button highlight:NO];
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    if(_power.state==Authorizing || _power.state==ClosedLid || _power.state==Restoring) {
        [_power stop];
        if(_power.state==Restoring) { _quitting=YES; return NSTerminateLater; }
    }
    return NSTerminateNow;
}
- (void)applicationWillTerminate:(NSNotification *)notification { [_power endSession]; [_glow reset]; }
@end

#ifndef OWL_TEST
int main(int argc, const char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        if(argc>1 && !strcmp(argv[1],"--make-icon")) { WriteIconSet(@".build/Owl.iconset"); return 0; }
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        __attribute__((objc_precise_lifetime)) Owl *delegate=[Owl new];
        NSApp.delegate=delegate;
        [NSApp run];
        (void)delegate;
    }
    return 0;
}
#endif
