#import "AppDelegate.h"
@import CYLDeallocBlockExecutor;

@implementation AppDelegate

- (UISceneConfiguration *)application:(UIApplication *)application
    configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *configuration = [UISceneConfiguration configurationWithName:nil sessionRole:session.role];
    configuration.delegateClass = [SceneDelegate class];
    return configuration;
}

@end

@implementation SceneDelegate

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    // The 1.3.0 Objective-C selector of the Swift Package, used from a real app project.
    __block BOOL ran = NO;
    @autoreleasepool {
        NSObject *object = [NSObject new];
        [object cyl_willDeallocWithSelfCallback:^(__unsafe_unretained id owner, NSUInteger identifier) {
            ran = identifier != 0;
        }];
    }
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    UIViewController *viewController = [UIViewController new];
    viewController.view.backgroundColor = ran ? UIColor.systemGreenColor : UIColor.systemRedColor;
    self.window.rootViewController = viewController;
    [self.window makeKeyAndVisible];
    NSLog(@"ObjCApp: dealloc block ran = %d", ran);
}

@end
