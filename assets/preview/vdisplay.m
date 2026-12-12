// Adds a HiDPI virtual display for as long as it runs, then prints
// "ID X Y WIDTH HEIGHT" once it sits off the main display's bottom-right
// corner, where only that one corner touches and the pointer seldom strays.
// Usage: vdisplay [WIDTH HEIGHT] (points; defaults 1600 1000)
// CGVirtualDisplay is private CoreGraphics API, declared here as it ships.

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <signal.h>

@interface CGVirtualDisplayDescriptor : NSObject
@property(retain, nonatomic) dispatch_queue_t queue;
@property(retain, nonatomic) NSString *name;
@property(nonatomic) unsigned int maxPixelsHigh;
@property(nonatomic) unsigned int maxPixelsWide;
@property(nonatomic) CGSize sizeInMillimeters;
@property(nonatomic) unsigned int productID;
@property(nonatomic) unsigned int vendorID;
@property(nonatomic) unsigned int serialNum;
@end

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)width
                       height:(unsigned int)height
                  refreshRate:(double)refreshRate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property(retain, nonatomic) NSArray *modes;
@property(nonatomic) unsigned int hiDPI;
@end

@interface CGVirtualDisplay : NSObject
@property(readonly, nonatomic) unsigned int displayID;
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

static void quit(int sig) {
  (void)sig;
  exit(0);
}

int main(int argc, char **argv) {
  @autoreleasepool {
    unsigned int width = argc > 2 ? atoi(argv[1]) : 1600;
    unsigned int height = argc > 2 ? atoi(argv[2]) : 1000;

    CGVirtualDisplayDescriptor *descriptor = [CGVirtualDisplayDescriptor new];
    descriptor.queue = dispatch_get_main_queue();
    descriptor.name = @"Preview";
    descriptor.maxPixelsWide = width * 2;
    descriptor.maxPixelsHigh = height * 2;
    descriptor.sizeInMillimeters = CGSizeMake(width * 0.2, height * 0.2);
    descriptor.vendorID = 0xEEEE;
    descriptor.productID = 0x1234;
    descriptor.serialNum = 1;

    CGVirtualDisplay *display = [[CGVirtualDisplay alloc] initWithDescriptor:descriptor];
    CGVirtualDisplaySettings *settings = [CGVirtualDisplaySettings new];
    settings.hiDPI = 1;
    settings.modes = @[ [[CGVirtualDisplayMode alloc] initWithWidth:width height:height refreshRate:60] ];
    if (![display applySettings:settings]) {
      fprintf(stderr, "vdisplay: the display refused its mode\n");
      return 1;
    }

    // The display needs a moment to join the arrangement before it can move.
    CGDirectDisplayID id = display.displayID;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
      CGRect main = CGDisplayBounds(CGMainDisplayID());
      CGDisplayConfigRef config;
      CGBeginDisplayConfiguration(&config);
      CGConfigureDisplayOrigin(config, id, (int32_t)main.size.width, (int32_t)main.size.height);
      CGCompleteDisplayConfiguration(config, kCGConfigureForAppOnly);

      CGRect bounds = CGDisplayBounds(id);
      printf("%u %d %d %d %d\n", id, (int)bounds.origin.x, (int)bounds.origin.y,
             (int)bounds.size.width, (int)bounds.size.height);
      fflush(stdout);
    });

    signal(SIGTERM, quit);
    signal(SIGINT, quit);
    dispatch_main();
  }
}
