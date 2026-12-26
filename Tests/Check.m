#import "Power.h"
#import "Art.h"
#include <assert.h>
#undef assert
#define assert(condition) do { if (!(condition)) { NSLog(@"Failed check at line %d: %s",__LINE__,#condition); abort(); } } while (0)
int main(void) {
    @autoreleasepool {
        Hinge *hinge=[Hinge new];
        NSLog(@"Hinge %ld° • SleepDisabled %ld • Protection %@",hinge.angle,SleepDisabled(),ProtectionReason() ?: @"none");
        [hinge close];
        assert(Intensity(66,65)==0 && Intensity(-1,65)==0);
        assert(fabs(Intensity(65,65)-.12)<.001);
        assert(Intensity(60,65)>.20 && Intensity(60,65)<.21);
        for (NSInteger limit=20;limit<=90;limit+=5) {
            assert(Intensity(limit+1,limit)==0 && Intensity(limit,limit)>0);
            assert(Intensity(8,limit)==1);
            for(int i=0;i<100;i++) assert(Intensity(i,limit)>=Intensity(i+1,limit));
        }
        Power *power=[Power new];
        assert(power.state==Off);
        if (!ProtectionReason()){
            [power start:NO]; assert(power.state==DisplayOnly);
            [power check]; assert(power.state==DisplayOnly);
            [power stop]; assert(power.state==Off);
        }
        NSLog(@"Power and glow checks passed");
    }
}
