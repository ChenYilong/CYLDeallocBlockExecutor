#import "AppDelegate.h"
@import CYLDeallocBlockExecutor;

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    // The 1.3.0 Objective-C selector of the Swift Package, used from a real app project.
    __block BOOL ran = NO;
    @autoreleasepool {
        NSObject *object = [NSObject new];
        [object cyl_willDeallocWithSelfCallback:^(__unsafe_unretained id owner, NSUInteger identifier) {
            ran = identifier != 0;
        }];
    }
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *viewController = [UIViewController new];
    viewController.view.backgroundColor = ran ? UIColor.systemGreenColor : UIColor.systemRedColor;
    self.window.rootViewController = viewController;
    [self.window makeKeyAndVisible];
    return YES;
}

@end
