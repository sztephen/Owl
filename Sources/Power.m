#import "Power.h"
#import <IOKit/hid/IOHIDManager.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#import <IOKit/ps/IOPowerSources.h>
#import <IOKit/ps/IOPSKeys.h>
#import <sys/socket.h>
#import <sys/un.h>
#import <fcntl.h>
#import <unistd.h>
#import "Guard.inc"

@implementation Hinge {
    IOHIDDeviceRef _device;
}
- (void)close {
    if(_device) {
        IOHIDDeviceClose(_device,0); CFRelease(_device); _device=NULL;
    }
}
- (void)dealloc { [self close]; }
- (NSInteger)angle {
    if(!_device) {
        IOHIDManagerRef m=IOHIDManagerCreate(NULL,0);
        if(!m) return -1;
        IOHIDManagerSetDeviceMatching(m,(__bridge CFDictionaryRef)@{@"PrimaryUsagePage":@32,@"PrimaryUsage":@138,@"VendorID":@1452});
        NSSet *devices=CFBridgingRelease(IOHIDManagerCopyDevices(m));
        for(id item in devices) {
            IOHIDDeviceRef d=(__bridge IOHIDDeviceRef)item;
            if(IOHIDDeviceOpen(d,0)==kIOReturnSuccess) {
                _device=(IOHIDDeviceRef)CFRetain(d); break;
            }
        }
        CFRelease(m);
        if(!_device) return -1;
    }
    uint8_t buf[16]={0};
    CFIndex n=sizeof buf;
    if(IOHIDDeviceGetReport(_device,kIOHIDReportTypeFeature,1,buf,&n)!=kIOReturnSuccess || n<3 || buf[0]!=1) {
        [self close]; return -1;
    }
    int degrees=buf[1] | (buf[2]<<8);
    return degrees<=180 ? degrees : -1;
}
@end

double Intensity(NSInteger angle, NSInteger limit) {
    if(angle<0 || angle>limit || limit<10) return 0;
    double t=MIN(1.,(limit-angle)/(limit-8.));
    // The display-linked fade eases from zero into a visible first grid.
    // Increase contrast early while keeping a flat slope at full strength.
    return .12 + .88*t*(1.+t*(1.-t));
}

NSInteger SleepDisabled(void) {
    io_service_t root=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("IOPMrootDomain"));
    if(!root) return -1;
    NSNumber *state=CFBridgingRelease(IORegistryEntryCreateCFProperty(root,CFSTR("SleepDisabled"),0,0));
    IOObjectRelease(root);
    return state ? state.boolValue : -1;
}
NSString *ProtectionReason(void) {
    if(NSProcessInfo.processInfo.thermalState>=NSProcessInfoThermalStateSerious) return @"Mac is too warm";
    CFTypeRef snapshot=IOPSCopyPowerSourcesInfo();
    if(!snapshot) return nil;
    NSArray *sources=CFBridgingRelease(IOPSCopyPowerSourcesList(snapshot));
    BOOL low=NO;
    for(id source in sources) {
        NSDictionary *info=(__bridge NSDictionary *)IOPSGetPowerSourceDescription(snapshot,(__bridge CFTypeRef)source);
        if([info[@kIOPSTypeKey] isEqual:@kIOPSInternalBatteryType] &&
           [info[@kIOPSPowerSourceStateKey] isEqual:@kIOPSBatteryPowerValue]) {
            NSNumber *now=info[@kIOPSCurrentCapacityKey], *max=info[@kIOPSMaxCapacityKey];
            low=now && max.intValue>0 && now.doubleValue<=.15*max.doubleValue;
        }
    }
    CFRelease(snapshot);
    return low ? @"Battery is at or below 15%" : nil;
}
static NSString *const marker=@"OwlPendingRestore";

@implementation Power {
    IOPMAssertionID _system,_display;
    NSTask *_task;
    NSString *_lease;
    int _listener, _peer;
    dispatch_source_t _listenSource, _readSource;
    NSTimer *_timer;
    NSTimeInterval _start;
    NSString *_reason;
    BOOL _requested, _confirmed, _repairing, _leaving;
}
- (instancetype)init {
    if((self=[super init])) {
        _listener=_peer=-1;
        if([NSUserDefaults.standardUserDefaults boolForKey:marker] && SleepDisabled()!=0) _state=Recovery;
        else [NSUserDefaults.standardUserDefaults removeObjectForKey:marker];
    }
    return self;
}
- (BOOL)approved { return _peer>=0 && !_leaving; }
- (void)setMode:(PowerState)mode message:(NSString *)text {
    _state=mode; _message=text.copy;
    [_timer invalidate]; _timer=nil;
    _start=NSProcessInfo.processInfo.systemUptime;
    if(mode!=Off && mode!=Recovery) {
        double interval=(mode==Authorizing || mode==Restoring) ? .1 : 10;
        _timer=[NSTimer timerWithTimeInterval:interval target:self selector:@selector(checkTimer:) userInfo:nil repeats:YES];
        _timer.tolerance=interval*.1;
        [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    }
    if(_changed) _changed();
}
- (void)checkTimer:(NSTimer *)timer { [self check]; }
- (void)releaseAssertions {
    if(_system) IOPMAssertionRelease(_system);
    if(_display) IOPMAssertionRelease(_display);
    _system=_display=0;
}
- (BOOL)takeAssertions {
    if(IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep,kIOPMAssertionLevelOn,CFSTR("Owl • Keep Mac awake"),&_system)==kIOReturnSuccess &&
       IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep,kIOPMAssertionLevelOn,CFSTR("Owl • Keep display awake"),&_display)==kIOReturnSuccess) return YES;
    [self releaseAssertions]; return NO;
}
- (void)closeListener {
    if(_listenSource) { dispatch_source_cancel(_listenSource); _listenSource=nil; }
    _listener=-1;
    if(_lease) {
        unlink([_lease stringByAppendingPathComponent:@"control"].fileSystemRepresentation);
        rmdir(_lease.fileSystemRepresentation);
        _lease=nil;
    }
}
- (void)disconnect {
    [self closeListener];
    // Keep reading. The guard closes its end only after restoring sleep.
    if(self.approved) { _leaving=YES; shutdown(_peer,SHUT_WR); }
}
- (void)guardExited {
    if(_readSource) { dispatch_source_cancel(_readSource); _readSource=nil; }
    _peer=-1; _leaving=NO;
    [self finished];
}
- (void)approvalEnded:(NSTask *)task {
    if(task!=_task) return;
    BOOL started=!_repairing && task.terminationStatus==0 && _state==Authorizing;
    _task=nil;
    if(_peer>=0) return;
    // The guard runs in the background and may not have connected yet.
    if(started) _start=NSProcessInfo.processInfo.systemUptime;
    else [self finished];
}
- (void)finished {
    _task=nil;
    [self disconnect];
    if(!_requested && !_repairing && (_state==Off || _state==DisplayOnly)) {
        if(_changed) _changed();
        return;
    }
    BOOL verify=_requested || _repairing;
    _requested=_repairing=_confirmed=NO;
    [self releaseAssertions];
    if(verify && SleepDisabled()!=0) {
        [self setMode:Recovery message:@"Check system sleep settings"];
    } else {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:marker];
        NSString *msg=_reason ?: (_state==Authorizing ? @"Closed-lid access wasn’t enabled" : (_state==ClosedLid ? @"Closed-lid session ended" : nil));
        [self setMode:Off message:msg];
    }
}
- (void)sendCommand:(char)command {
    if(!self.approved || send(_peer,&command,1,0)!=1) [self disconnect];
}
- (void)requestAwake {
    _requested=YES; _confirmed=NO;
    _start=NSProcessInfo.processInfo.systemUptime;
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:marker];
    [self sendCommand:'+'];
}
- (void)receive {
    if(_peer<0) return;
    char response;
    ssize_t n=recv(_peer,&response,1,0);
    if(n<0 && (errno==EAGAIN || errno==EINTR)) return;
    if(n!=1) { [self guardExited]; return; }
    if((_state==Authorizing && response=='1') || (_state==Restoring && response=='0')) {
        _confirmed=YES;
        [self check];
    }
}
- (void)acceptGuard {
    if(_listener<0) return;
    int fd=accept(_listener,NULL,NULL);
    if(fd<0) return;
    uid_t uid; gid_t gid;
    int yes=1;
    if(_state!=Authorizing || getpeereid(fd,&uid,&gid)!=0 || uid!=0 ||
       setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&yes,sizeof yes)!=0 ||
       fcntl(fd,F_SETFL,O_NONBLOCK)<0 || fcntl(fd,F_SETFD,FD_CLOEXEC)<0) {
        close(fd); return;
    }
    [self closeListener];
    _peer=fd;
    _readSource=dispatch_source_create(DISPATCH_SOURCE_TYPE_READ,fd,0,dispatch_get_main_queue());
    __weak Power *owner=self;
    dispatch_source_set_event_handler(_readSource,^{ [owner receive]; });
    dispatch_source_set_cancel_handler(_readSource,^{ close(fd); });
    dispatch_resume(_readSource);
    [self requestAwake];
}
- (BOOL)listenForGuard {
    char path[]="/private/tmp/owl-XXXXXXXXXX";
    if(!mkdtemp(path)) return NO;
    _lease=[NSString stringWithUTF8String:path];
    struct sockaddr_un addr={.sun_family=AF_UNIX,.sun_len=sizeof addr};
    snprintf(addr.sun_path,sizeof addr.sun_path,"%s/control",path);
    int fd=socket(AF_UNIX,SOCK_STREAM,0);
    if(fd<0 || fcntl(fd,F_SETFL,O_NONBLOCK)<0 || fcntl(fd,F_SETFD,FD_CLOEXEC)<0 ||
       bind(fd,(struct sockaddr *)&addr,sizeof addr)!=0 || listen(fd,1)!=0) {
        if(fd>=0) close(fd);
        [self closeListener]; return NO;
    }
    _listener=fd;
    _listenSource=dispatch_source_create(DISPATCH_SOURCE_TYPE_READ,fd,0,dispatch_get_main_queue());
    __weak Power *owner=self;
    dispatch_source_set_event_handler(_listenSource,^{ [owner acceptGuard]; });
    dispatch_source_set_cancel_handler(_listenSource,^{ close(fd); });
    dispatch_resume(_listenSource);
    return YES;
}
- (void)authorize:(BOOL)repair {
    NSString *script=@"on run argv\n"
        "set cmd to item 1 of argv\n"
        "do shell script cmd with administrator privileges with prompt (item 2 of argv)\n"
        "end run";
    NSString *cmd=@"/usr/bin/pmset -a disablesleep 0";
    NSString *prompt=@"Owl needs approval to restore normal sleep.";
    _repairing=repair;
    if(!repair) {
        if(![self listenForGuard]) { [self setMode:Off message:@"Couldn’t start a session"]; return; }
        NSString *source=[[NSString stringWithUTF8String:guardSource] stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"];
        // Run in the background so osascript exits after approval. It polls
        // for a cancel event the whole time it waits on a command.
        cmd=[NSString stringWithFormat:@"/usr/bin/perl -T -e '%@' %d %@ >/dev/null 2>&1 &",source,getpid(),_lease];
        prompt=@"Allow Owl to toggle closed-lid sleep until you quit Owl. Turn it off before packing your Mac away.";
    }
    _task=[NSTask new];
    _task.executableURL=[NSURL fileURLWithPath:@"/usr/bin/osascript"];
    _task.arguments=@[@"-e",script,cmd,prompt];
    _task.standardOutput=NSFileHandle.fileHandleWithNullDevice;
    _task.standardError=NSFileHandle.fileHandleWithNullDevice;
    __weak Power *owner=self;
    _task.terminationHandler=^(NSTask *task){
        dispatch_async(dispatch_get_main_queue(),^{ [owner approvalEnded:task]; });
    };
    [self setMode:repair?Restoring:Authorizing message:nil];
    if(![_task launchAndReturnError:NULL]) [self finished];
}
- (void)recover {
    if(_state!=Recovery) return;
    _reason=nil;
    if(SleepDisabled()==0) [self finished];
    else [self authorize:YES];
}
- (void)start:(BOOL)closed {
    if(_state!=Off) return;
    _reason=nil;
    NSString *safety=ProtectionReason();
    if(safety) { [self setMode:Off message:safety]; return; }
    NSInteger disabled=closed ? SleepDisabled() : 0;
    if(closed && disabled<0) { [self setMode:Off message:@"Cannot verify system sleep"]; return; }
    if(closed && disabled==0) {
        if(self.approved) {
            [self setMode:Authorizing message:nil];
            [self requestAwake];
        } else if(!_task && _peer<0) [self authorize:NO];
        else [self setMode:Off message:@"Session ending. Try again shortly."];
        return;
    }
    if(![self takeAssertions]) { [self setMode:Off message:@"Couldn’t keep the display awake"]; return; }
    [self setMode:closed?ClosedLid:DisplayOnly message:closed?@"Sleep already disabled outside Owl":nil];
}
- (void)stop {
    if(_state==Restoring || _state==Recovery || _state==Off) return;
    [self releaseAssertions];
    if(_requested) {
        _confirmed=NO;
        [self setMode:Restoring message:_reason];
        [self sendCommand:'-'];
    } else if(_state==Authorizing) {
        [self disconnect];
        [self setMode:Restoring message:nil];
        if(!_task) [self finished];
        else if(_task.isRunning) [_task terminate];
    } else [self setMode:Off message:_reason];
}
- (void)endSession {
    [self stop];
    [self disconnect];
}
- (void)check {
    if(_state==Off || _state==Recovery || _repairing) return;
    NSTimeInterval elapsed=NSProcessInfo.processInfo.systemUptime-_start;
    if(_state==Restoring) {
        if(_confirmed && SleepDisabled()==0) {
            _requested=_confirmed=NO;
            [NSUserDefaults.standardUserDefaults removeObjectForKey:marker];
            [self setMode:Off message:_reason];
        } else if(elapsed>5) [self disconnect];
        return;
    }
    if(_state==Authorizing && (!_confirmed || SleepDisabled()!=1)) {
        if(elapsed>(_requested || !_task ? 8 : 120)) { _reason=@"Approval timed out"; [self stop]; }
        return;
    }
    NSString *safety=ProtectionReason();
    if(safety) { _reason=safety; [self stop]; return; }
    if(_state==Authorizing) {
        if(![self takeAssertions]) { _reason=@"Display request failed"; [self stop]; return; }
        [self setMode:ClosedLid message:nil];
    } else if(_state==ClosedLid) {
        if(SleepDisabled()!=1) { _reason=@"Closed-lid session interrupted"; [self stop]; }
        else if(_requested) [self sendCommand:'.'];
    }
}
@end
