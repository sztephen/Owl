#import <QuartzCore/QuartzCore.h>
#import "Art.h"

static NSColor *Ink(unsigned rgb, double a) {
    return [NSColor colorWithSRGBRed:(rgb>>16)/255.0 green:((rgb>>8)&255)/255.0 blue:(rgb&255)/255.0 alpha:a];
}
#define P(x,y) NSMakePoint(x,y)
#define MOVE(x,y) [path moveToPoint:P(x,y)]
#define LINE(x,y) [path lineToPoint:P(x,y)]
#define CURVE(a,b,c,d,x,y) [path curveToPoint:P(x,y) controlPoint1:P(a,b) controlPoint2:P(c,d)]

// One compound mark with open counters, so the menu bar shows through.
static void Mark(NSColor *ink) {
    NSBezierPath *path=[NSBezierPath bezierPath];
    path.windingRule=NSWindingRuleEvenOdd;
    MOVE(1.35,21.6);
    CURVE(1.18,22.28,1.65,22.57,2.25,22.26);
    LINE(7.15,19.6);
    CURVE(10.15,20.7,13.85,20.7,16.85,19.6);
    LINE(21.75,22.26);
    CURVE(22.35,22.57,22.82,22.28,22.65,21.6);
    LINE(21.74,17.16);
    CURVE(24.86,10.28,20.18,4.08,12.55,1.84);
    CURVE(12.12,1.72,11.88,1.72,11.45,1.84);
    CURVE(3.82,4.08,-.86,10.28,2.26,17.16);
    [path closePath];
    for (int i=-1;i<=1;i+=2) {
        CGFloat x=12+4.64*i;
        [path appendBezierPathWithOvalInRect:NSMakeRect(x-3.91,12.85-3.91,7.82,7.82)];
        [path appendBezierPathWithOvalInRect:NSMakeRect(x-1.8,12.85-1.8,3.6,3.6)];
    }
    MOVE(10.15,8.5); LINE(12,9.8); LINE(13.85,8.5); LINE(12,5.7); [path closePath];
    [ink setFill]; [path fill];
}
NSImage *MenuOwl(OwlColor mode) {
    NSImage *img=[NSImage imageWithSize:NSMakeSize(20,20) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        CGContextScaleCTM(NSGraphicsContext.currentContext.CGContext,rect.size.width/24,rect.size.height/24);
        NSColor *ink=NSColor.blackColor;
        if(mode!=Snoozing) {
            unsigned tint=mode==Awake ? 0x339aff : mode==OpenOnly ? 0xac79ff : 0xffa126;
            ink=Ink(tint,1);
        }
        Mark(ink); return YES;
    }];
    img.template=mode==Snoozing;
    return img;
}
static void DrawIcon(void) {
    NSBezierPath *tile=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(50,52,412,412) xRadius:96 yRadius:96];
    NSShadow *shadow=[NSShadow new]; shadow.shadowBlurRadius=12; shadow.shadowOffset=NSMakeSize(0,-6);
    shadow.shadowColor=Ink(0x00062e,.34); [NSGraphicsContext saveGraphicsState]; [shadow set];
    [Ink(0x192133,1) setFill]; [tile fill]; [NSGraphicsContext restoreGraphicsState];
    [[[NSGradient alloc] initWithStartingColor:Ink(0x10141f,1) endingColor:Ink(0x30394b,1)] drawInBezierPath:tile angle:90];
    [Ink(0xe0eaff,.24) setStroke]; tile.lineWidth=1.75; [tile stroke];
    [NSGraphicsContext saveGraphicsState];
    CGContextRef ctx=NSGraphicsContext.currentContext.CGContext;
    CGContextTranslateCTM(ctx,106,102); CGContextScaleCTM(ctx,12.5,12.5);
    Mark(Ink(0xf5f9ff,1));
    [NSGraphicsContext restoreGraphicsState];
}
void WriteIconSet(NSString *folder) {
    for(NSNumber *n in @[@16,@32,@128,@256,@512]) for(int s=1;s<=2;s++){
        NSInteger px=n.integerValue*s;
        NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:px pixelsHigh:px bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        [NSGraphicsContext saveGraphicsState];
        NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
        CGContextScaleCTM(NSGraphicsContext.currentContext.CGContext,px/512.,px/512.);
        DrawIcon();
        [NSGraphicsContext restoreGraphicsState];
        NSString *name=[NSString stringWithFormat:@"icon_%@x%@%@.png",n,n,s==1?@"":@"@2x"];
        [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[folder stringByAppendingPathComponent:name] atomically:YES];
    }
}

// A soft wash, then grid lines, then stronger registration marks at intersections.
// Each layer fades inward on all four sides. The center stays transparent.
static void Edges(NSRect r, double reach, unsigned color, double opacity) {
    NSGradient *g=[[NSGradient alloc] initWithColorsAndLocations:
        Ink(color,opacity),0., Ink(color,opacity*.49),.26,
        Ink(color,opacity*.13),.66, Ink(color,0),1., nil];
    double w=r.size.width,h=r.size.height;
    [g drawFromPoint:P(0,0) toPoint:P(0,reach) options:0];
    [g drawFromPoint:P(0,h) toPoint:P(0,h-reach) options:0];
    [g drawFromPoint:P(0,0) toPoint:P(reach,0) options:0];
    [g drawFromPoint:P(w,0) toPoint:P(w-reach,0) options:0];
}
void DrawGlow(NSRect r) {
    CGFloat w=NSWidth(r),h=NSHeight(r), reach=MIN(200,h*.21);
    Edges(r,reach,0x063bf7,.66);
    Edges(r,reach*.36,0x008dff,.52);
    for(int detail=0;detail<2;++detail){
        [NSGraphicsContext saveGraphicsState];
        NSBezierPath *path=[NSBezierPath bezierPath];
        for(double x=floor(w/2)-(int)(w/48)*24;x<w;x+=24){
            if(!detail) [path appendBezierPathWithRect:NSMakeRect(x,0,1,h)];
            else for(double y=floor(h/2)-(int)(h/48)*24;y<h;y+=24) {
                if(MIN(MIN(x,w-x),MIN(y,h-y))>reach) continue;
                [path appendBezierPathWithRect:NSMakeRect(x-2,y,5,1)];
                [path appendBezierPathWithRect:NSMakeRect(x,y-2,1,5)];
            }
        }
        if(!detail) for(double y=floor(h/2)-(int)(h/48)*24;y<h;y+=24)
            [path appendBezierPathWithRect:NSMakeRect(0,y,w,1)];
        [path addClip]; Edges(r,reach,detail?0xa6faff:0x61deff,detail?.92:.65);
        [NSGraphicsContext restoreGraphicsState];
    }
    Edges(r,14,0x5deaff,.78);
}
@interface Mesh : NSView @end
@implementation Mesh
- (void)drawRect:(NSRect)rect { DrawGlow(self.bounds); }
@end
@implementation Glow {
    NSWindow *_window;
    Mesh *_mesh;
    CADisplayLink *_link API_AVAILABLE(macos(14.0));
    NSTimer *_fallback;
    double _target, _intensity, _velocity, _rate, _last;
    BOOL _animating;
}
- (void)stopFrames {
    if(@available(macOS 14.0,*)) { [_link invalidate]; _link=nil; }
    [_fallback invalidate]; _fallback=nil;
    _animating=NO;
}
- (void)reset {
    [self stopFrames];
    [_window orderOut:nil]; _window=nil; _mesh=nil;
    _target=_intensity=_velocity=0;
}
- (void)prepare {
    if(_window) return;
    for(NSScreen *s in NSScreen.screens) {
        if(!CGDisplayIsBuiltin([s.deviceDescription[@"NSScreenNumber"] unsignedIntValue])) continue;
        _window=[[NSWindow alloc] initWithContentRect:s.frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        _window.releasedWhenClosed=NO;
        _window.opaque=NO;
        _window.backgroundColor=NSColor.clearColor;
        _window.ignoresMouseEvents=YES;
        _window.hasShadow=NO;
        _window.level=NSStatusWindowLevel;
        _window.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorStationary|NSWindowCollectionBehaviorFullScreenAuxiliary|NSWindowCollectionBehaviorIgnoresCycle;
        // Rasterize the stationary grid once. Only its composited opacity changes.
        _window.contentView.wantsLayer=YES;
        _mesh=[[Mesh alloc] initWithFrame:_window.contentView.bounds];
        _mesh.wantsLayer=YES;
        [_window.contentView addSubview:_mesh];
        _mesh.alphaValue=0;
        [_mesh displayIfNeeded];
        [self releaseWhenIdle];
        break;
    }
}
- (void)releaseWhenIdle {
    __weak Glow *owner=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        Glow *g=owner;
        if(g && !g->_animating && g->_target==0) [g reset];
    });
}
- (void)frame:(id)sender {
    double now=CACurrentMediaTime();
    double dt=MIN(.05,MAX(0.,now-_last));
    _last=now;
    // Analytic critically damped spring. Retargeting preserves current velocity,
    // even when several display frames fall between two integer hinge readings.
    double error=_intensity-_target;
    double v=_velocity+_rate*error;
    double decay=exp(-_rate*dt);
    _intensity=_target+(error+v*dt)*decay;
    _velocity=(_velocity-_rate*v*dt)*decay;
    BOOL settled=fabs(_intensity-_target)<.0004 && fabs(_velocity)<.008;
    if(settled) { _intensity=_target; _velocity=0; }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _mesh.alphaValue=fmin(1,fmax(0,_intensity));
    [CATransaction commit];
    if(settled) {
        [self stopFrames];
        if(_target==0) {
            [_window orderOut:nil];
            // Keep the backing for quick reversals near the threshold.
            [self releaseWhenIdle];
        }
    }
}
- (void)animateTo:(double)value rate:(double)rate {
    if(value==_target) return;
    if(value>0) [self prepare];
    if(!_window) return;
    _target=value; _rate=rate;
    if(_animating) return;
    if(!_window.visible) [_window orderFrontRegardless];
    _last=CACurrentMediaTime();
    _animating=YES;
    if(@available(macOS 14.0,*)) {
        NSScreen *screen=_window.screen;
        _link=[screen displayLinkWithTarget:self selector:@selector(frame:)];
        if(_link) {
            float maxFPS=MAX(30,screen.maximumFramesPerSecond);
            _link.preferredFrameRateRange=CAFrameRateRangeMake(MIN(60,maxFPS),maxFPS,maxFPS);
            [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
            return;
        }
    }
    _fallback=[NSTimer timerWithTimeInterval:1./60 target:self selector:@selector(frame:) userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:_fallback forMode:NSRunLoopCommonModes];
}
- (void)setIntensity:(double)value { [self animateTo:value rate:(value<=.15 ? 16 : 24)]; }
- (void)previewIntensity:(double)value { [self animateTo:value rate:10]; }
@end
