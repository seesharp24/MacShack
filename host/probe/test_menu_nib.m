// clang -fobjc-arc -framework Foundation host/probe/test_menu_nib.m -o /tmp/nib-menu && /tmp/nib-menu
// Optional arguments are paths to Adobe AIR's localized MainMenu.nib/keyedobjects.nib files.
// Use the real menu shim and only stand in for the application and the framework's own classes.
#import <Foundation/Foundation.h>
#import <assert.h>
#define SHACK_MENU_TEST 1
#define SHACK_SAFETY_NET
typedef NSUInteger NSEventModifierFlags;
enum { NSEventModifierFlagCommand = 1 << 20 };
@interface NSObject (NibLoading)
- (void)awakeFromNib;
@end
@interface NSApplication : NSObject
@property (weak) id delegate;
@property (strong) id mainMenu, windowsMenu;
+ (instancetype)sharedApplication;
@end
@implementation NSApplication
+ (instancetype)sharedApplication { static NSApplication *app; if (!app) app = [self new]; return app; }
@end
#import "../../shims/AppKit/NSMenu.m"

@interface ProbeMenu : NSMenu @end
@implementation ProbeMenu @end
@interface ProbeItem : NSMenuItem @end
@implementation ProbeItem @end
@interface ProbeController : NSObject {
    NSMenuItem *aboutMenuItem, *hideMenuItem, *quitMenuItem;
}
@property (nonatomic) BOOL awake;
@end
@implementation ProbeController
- (void)awakeFromNib { self.awake = quitMenuItem != nil && NSApplication.sharedApplication.delegate == self; }
@end
extern CFTypeRef _CFKeyedArchiverUIDCreate(CFAllocatorRef allocator, uint32_t value);
static id U(uint32_t i) { return (__bridge_transfer id)_CFKeyedArchiverUIDCreate(kCFAllocatorDefault, i); }
static NSData *Fixture(BOOL cycle, BOOL plain) {
    NSMutableArray *objs = [@[
        @"$null",
        @{@"$class":U(2), @"NSRoot":U(3), @"NSConnections":U(7)},
        @{@"$classname":@"NSIBObjectData"},
        @{@"$class":U(4), @"NSClassName":U(5)},
        @{@"$classname":@"NSCustomObject"},
        @{@"NS.string":@"NSApplication"},
        @{@"$class":U(4), @"NSClassName":U(8)},
        @{@"NS.objects":@[U(9), U(12), U(14)]},
        @"ProbeController",
        @{@"$class":U(10), @"NSLabel":U(11), @"NSSource":U(3), @"NSDestination":U(6)},
        @{@"$classname":@"NSNibOutletConnector"},
        @"delegate",
        @{@"$class":U(10), @"NSLabel":U(13), @"NSSource":U(6), @"NSDestination":U(23)},
        @"quitMenuItem",
        @{@"$class":U(15), @"NSLabel":U(16), @"NSSource":U(23), @"NSDestination":U(3)},
        @{@"$classname":@"NSNibControlConnector"},
        @"terminate:",
        @{@"$class":U(18), @"NSClassName":U(19), @"NSOriginalClassName":U(20), @"NSName":U(21), @"NSMenuItems":U(22)},
        @{@"$classname":@"NSClassSwapper"},
        @"ProbeMenu", @"NSMenu", @"_NSMainMenu",
        @{@"NS.objects":@[U(23)]},
        @{@"$class":U(18), @"NSClassName":U(24), @"NSOriginalClassName":U(25), @"NSTitle":U(26), @"NSSubmenu":U(cycle ? 17 : 0)},
        @"ProbeItem", @"NSMenuItem", @"Quit"
    ] mutableCopy];
    if (plain) {
        objs[18] = @{@"$classname":@"NSMenu"};
        [objs addObject:@{@"$classname":@"NSMenuItem"}];
        objs[23] = @{@"$class":U(27), @"NSTitle":U(26), @"NSAction":U(16)};
    }
    NSDictionary *root = @{@"$objects":objs, @"$top":@{@"IB.objectdata":U(1)}};
    return [NSPropertyListSerialization dataWithPropertyList:root format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
}

static void Check(NSData *data, BOOL air) {
    NSApplication *app = NSApplication.sharedApplication;
    @autoreleasepool {
        NSNib *nib = [[NSNib alloc] initWithNibData:data bundle:nil];
        NSArray *top = nil;
        assert([nib instantiateWithOwner:app topLevelObjects:&top]);
        assert([top containsObject:app.mainMenu] && [top containsObject:app.delegate]);
    }
    ProbeController *controller = app.delegate;
    assert(controller && controller.awake);
    NSMenu *main = app.mainMenu;
    assert([main isKindOfClass:ProbeMenu.class]);
    NSMenuItem *quit = [controller valueForKey:@"quitMenuItem"];
    assert([quit isKindOfClass:ProbeItem.class] && quit.target == app && quit.action == NSSelectorFromString(@"terminate:"));
    if (air) {
        NSMenu *apple = [main itemAtIndex:0].submenu;
        assert(main.numberOfItems == 4 && main.delegate == app && apple.delegate == app);
        assert([apple itemAtIndex:0] == [controller valueForKey:@"aboutMenuItem"]);
        assert([apple itemAtIndex:2] == [controller valueForKey:@"hideMenuItem"]);
        assert([apple itemAtIndex:6] == quit && [apple itemAtIndex:1].isSeparatorItem);
        assert([main itemAtIndex:3].submenu == app.windowsMenu);
        assert([main itemAtIndex:1].submenu.title.length > 0);
    } else assert([main itemAtIndex:0] == quit && [quit.title isEqual:@"Quit"]);
}

int main(int argc, char **argv) { @autoreleasepool {
    assert(NSMenu.menuBarVisible);
    [NSMenu setMenuBarVisible:NO];
    assert(!NSMenu.menuBarVisible);
    [NSMenu setMenuBarVisible:YES];
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    assert([Fixture(NO, YES) writeToFile:path atomically:YES]);
    ShackNibInstallMainMenu(path);
    assert([NSFileManager.defaultManager removeItemAtPath:path error:NULL]);
    NSMenu *plain = NSApplication.sharedApplication.mainMenu;
    assert([plain isMemberOfClass:NSMenu.class] && plain.numberOfItems == 1);
    assert([[plain itemAtIndex:0].title isEqual:@"Quit"] && [plain itemAtIndex:0].action == NSSelectorFromString(@"terminate:"));
    Check(Fixture(NO, NO), NO);
    NSMenu *main = NSApplication.sharedApplication.mainMenu;
    assert(![[NSNib alloc] initWithNibData:[NSData data] bundle:nil]);
    NSNib *bad = [[NSNib alloc] initWithNibData:Fixture(YES, NO) bundle:nil];
    assert(![bad instantiateWithOwner:nil topLevelObjects:NULL]);
    assert(NSApplication.sharedApplication.mainMenu == main);
    if (argc > 1) {
        objc_registerClassPair(objc_allocateClassPair(ProbeController.class, "AIRAppController", 0));
        objc_registerClassPair(objc_allocateClassPair(ProbeMenu.class, "AIR_PlayerContentMenu", 0));
        objc_registerClassPair(objc_allocateClassPair(ProbeItem.class, "AIR_PlayerContentMenuItem", 0));
        for (int i = 1; i < argc; ++i) Check([NSData dataWithContentsOfFile:@(argv[i])], YES);
    }
    printf("Main menu, delegate, actions, lifetime and invalid data passed (%d local AIR menus)\n", argc - 1);
} }
