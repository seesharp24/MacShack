#ifndef SHACK_MENU_TEST
#import "ShackAppKit.h"
#endif
#import <objc/runtime.h>
// ponytail: menus are invisible on iOS; they only hold state so UE4's menu-building code round-trips.
@class NSMenu;
@interface NSMenuItem : NSObject
+ (NSMenuItem *)separatorItem;
- (instancetype)initWithTitle:(NSString *)title action:(SEL)action keyEquivalent:(NSString *)key;
@property (nonatomic, copy) NSString *title, *keyEquivalent; @property (nonatomic) SEL action; @property (nonatomic, weak) id target;
@property (nonatomic, strong) NSMenu *submenu; @property (nonatomic, weak) NSMenu *menu; @property (nonatomic, readonly) BOOL hasSubmenu;
@property (nonatomic, getter=isEnabled) BOOL enabled; @property (nonatomic) NSInteger state, tag; @property (nonatomic, strong) id representedObject;
@property (nonatomic) NSEventModifierFlags keyEquivalentModifierMask; @property (nonatomic, readonly, getter=isSeparatorItem) BOOL separatorItem;
@end
@interface NSMenu : NSObject
+ (void)setMenuBarVisible:(BOOL)visible;
+ (BOOL)menuBarVisible;
- (instancetype)initWithTitle:(NSString *)title;
@property (nonatomic, copy) NSString *title; @property (nonatomic, weak) id delegate; @property (nonatomic) BOOL autoenablesItems;
@property (nonatomic, weak) NSMenu *supermenu; @property (nonatomic, readonly) NSArray<NSMenuItem *> *itemArray; @property (nonatomic, readonly) NSInteger numberOfItems;
- (void)addItem:(NSMenuItem *)i; - (NSMenuItem *)addItemWithTitle:(NSString *)t action:(SEL)a keyEquivalent:(NSString *)k;
- (void)insertItem:(NSMenuItem *)i atIndex:(NSInteger)idx; - (void)removeItem:(NSMenuItem *)i; - (void)removeItemAtIndex:(NSInteger)idx; - (void)removeAllItems;
- (NSMenuItem *)itemAtIndex:(NSInteger)idx; - (NSMenuItem *)itemWithTitle:(NSString *)t; - (NSMenuItem *)itemWithTag:(NSInteger)tag;
- (NSInteger)indexOfItem:(NSMenuItem *)i; - (NSInteger)indexOfItemWithTitle:(NSString *)t; - (NSInteger)indexOfItemWithTag:(NSInteger)tag; - (NSInteger)indexOfItemWithSubmenu:(NSMenu *)m;
- (NSMenuItem *)insertItemWithTitle:(NSString *)t action:(SEL)a keyEquivalent:(NSString *)k atIndex:(NSInteger)idx;
- (void)setSubmenu:(NSMenu *)m forItem:(NSMenuItem *)i; - (void)update;
@end

@implementation NSMenuItem { BOOL _sep; }
SHACK_SAFETY_NET
+ (NSMenuItem *)separatorItem { NSMenuItem *i = [[self alloc] initWithTitle:@"" action:NULL keyEquivalent:@""]; i->_sep = YES; i.enabled = NO; return i; }
- (instancetype)init { return [self initWithTitle:@"" action:NULL keyEquivalent:@""]; }
- (instancetype)initWithTitle:(NSString *)title action:(SEL)action keyEquivalent:(NSString *)key {
    if ((self = [super init])) { _title = [title copy]; _action = action; _keyEquivalent = [key copy]; _enabled = YES; _keyEquivalentModifierMask = NSEventModifierFlagCommand; }
    return self;
}
- (void)setSubmenu:(NSMenu *)m { _submenu = m; m.supermenu = _menu; }
- (BOOL)hasSubmenu { return _submenu != nil; }
- (BOOL)isSeparatorItem { return _sep; }
@end

@implementation NSMenu { NSMutableArray<NSMenuItem *> *_items; }
SHACK_SAFETY_NET
static _Atomic BOOL gMenuBarVisible = YES;
+ (void)setMenuBarVisible:(BOOL)visible { gMenuBarVisible = visible; }
+ (BOOL)menuBarVisible { return gMenuBarVisible; }
- (instancetype)init { return [self initWithTitle:@""]; }
- (instancetype)initWithTitle:(NSString *)title { if ((self = [super init])) { _title = [title copy]; _items = [NSMutableArray array]; _autoenablesItems = YES; } return self; }
- (NSArray<NSMenuItem *> *)itemArray { return [_items copy]; }
- (NSInteger)numberOfItems { return (NSInteger)_items.count; }
- (void)addItem:(NSMenuItem *)i { [self insertItem:i atIndex:self.numberOfItems]; }
- (NSMenuItem *)addItemWithTitle:(NSString *)t action:(SEL)a keyEquivalent:(NSString *)k { NSMenuItem *i = [[NSMenuItem alloc] initWithTitle:t action:a keyEquivalent:k]; [self addItem:i]; return i; }
- (void)insertItem:(NSMenuItem *)i atIndex:(NSInteger)idx { [_items insertObject:i atIndex:(NSUInteger)idx]; i.menu = self; i.submenu.supermenu = self; }
- (void)removeItem:(NSMenuItem *)i { [_items removeObjectIdenticalTo:i]; i.menu = nil; }
- (void)removeItemAtIndex:(NSInteger)idx { [self removeItem:_items[(NSUInteger)idx]]; }
- (void)removeAllItems { for (NSMenuItem *i in _items) i.menu = nil; [_items removeAllObjects]; }
- (NSMenuItem *)itemAtIndex:(NSInteger)idx { return idx >= 0 && idx < self.numberOfItems ? _items[(NSUInteger)idx] : nil; }
- (NSMenuItem *)itemWithTitle:(NSString *)t { for (NSMenuItem *i in _items) if ([i.title isEqualToString:t]) return i; return nil; }
- (NSMenuItem *)itemWithTag:(NSInteger)tag { for (NSMenuItem *i in _items) if (i.tag == tag) return i; return nil; }
- (NSInteger)indexOfItem:(NSMenuItem *)i { NSUInteger x = [_items indexOfObjectIdenticalTo:i]; return x == NSNotFound ? -1 : (NSInteger)x; }
- (NSInteger)indexOfItemWithTitle:(NSString *)t { NSMenuItem *i = [self itemWithTitle:t]; return i ? [self indexOfItem:i] : -1; }
- (NSInteger)indexOfItemWithTag:(NSInteger)tag { NSMenuItem *i = [self itemWithTag:tag]; return i ? [self indexOfItem:i] : -1; }
- (NSInteger)indexOfItemWithSubmenu:(NSMenu *)m { for (NSMenuItem *i in _items) if (i.submenu == m) return [self indexOfItem:i]; return -1; }
- (NSMenuItem *)insertItemWithTitle:(NSString *)t action:(SEL)a keyEquivalent:(NSString *)k atIndex:(NSInteger)idx {
    NSMenuItem *i = [[NSMenuItem alloc] initWithTitle:t action:a keyEquivalent:k]; [self insertItem:i atIndex:idx]; return i;
}
- (void)setSubmenu:(NSMenu *)m forItem:(NSMenuItem *)i { i.submenu = m; }
- (void)update {}
@end

// A keyed main-menu archive. Read only the objects needed for menus and their connections.
// NSClassSwapper records a guest subclass and the AppKit class whose fields were archived.
extern CFTypeID _CFKeyedArchiverUIDGetTypeID(void);
extern uint32_t _CFKeyedArchiverUIDGetValue(CFTypeRef uid);
static id NibRef(NSArray *objs, id uid) {
    if (!uid || CFGetTypeID((__bridge CFTypeRef)uid) != _CFKeyedArchiverUIDGetTypeID()) return nil;
    uint32_t i = _CFKeyedArchiverUIDGetValue((__bridge CFTypeRef)uid);
    return i && i < objs.count ? objs[i] : nil;
}
static NSDictionary *NibObject(NSArray *objs, id uid) {
    id obj = NibRef(objs, uid);
    return [obj isKindOfClass:NSDictionary.class] ? obj : nil;
}
static NSString *NibString(NSArray *objs, id uid) {
    id s = NibRef(objs, uid);
    if ([s isKindOfClass:NSDictionary.class]) s = s[@"NS.string"];   // archived NSMutableString
    return [s isKindOfClass:NSString.class] ? s : nil;
}
static NSArray *NibMembers(NSArray *objs, id uid) {
    id refs = NibObject(objs, uid)[@"NS.objects"];
    return [refs isKindOfClass:NSArray.class] ? refs : nil;
}
static NSString *NibClass(NSArray *objs, NSDictionary *obj) {
    return NibObject(objs, obj[@"$class"])[@"$classname"];
}
static Class MenuClass(NSArray *objs, NSDictionary *obj, Class base) {
    NSString *name = NibClass(objs, obj);
    if ([name isEqual:NSStringFromClass(base)]) return base;
    if (![name isEqual:@"NSClassSwapper"] ||
        ![NibString(objs, obj[@"NSOriginalClassName"]) isEqual:NSStringFromClass(base)]) return Nil;
    NSString *custom = NibString(objs, obj[@"NSClassName"]);
    Class c = custom.length ? NSClassFromString(custom) : Nil;
    return [c isSubclassOfClass:base] ? c : base;
}

// Archive identity matters. Outlets must point to the menu items already in the hierarchy.
static NSMenu *NibMenu(NSArray *objs, NSDictionary *m, NSMapTable *built, NSUInteger depth) {
    Class cls = MenuClass(objs, m, NSMenu.class);
    if (!cls || depth > 64 || [built objectForKey:m]) return nil;
    NSMenu *menu = [[cls alloc] initWithTitle:NibString(objs, m[@"NSTitle"]) ?: @""];
    if (!menu) return nil;
    [built setObject:menu forKey:m];
    for (id ref in NibMembers(objs, m[@"NSMenuItems"])) {
        NSDictionary *it = NibObject(objs, ref);
        Class itemClass = MenuClass(objs, it, NSMenuItem.class);
        if (!itemClass || [built objectForKey:it]) continue;
        NSString *action = NibString(objs, it[@"NSAction"]);
        NSMenuItem *item = [it[@"NSIsSeparator"] boolValue] ? [itemClass separatorItem] :
            [[itemClass alloc] initWithTitle:NibString(objs, it[@"NSTitle"]) ?: @""
                                     action:action.length ? NSSelectorFromString(action) : NULL
                              keyEquivalent:NibString(objs, it[@"NSKeyEquiv"]) ?: @""];
        if (!item) return nil;
        [built setObject:item forKey:it];
        if (it[@"NSKeyEquivModMask"]) item.keyEquivalentModifierMask = [it[@"NSKeyEquivModMask"] unsignedIntegerValue];
        item.tag = [it[@"NSTag"] integerValue];
        if (!item.isSeparatorItem) item.enabled = ![it[@"NSIsDisabled"] boolValue];
        NSDictionary *sub = NibObject(objs, it[@"NSSubmenu"]);
        if (sub) {
            NSMenu *child = NibMenu(objs, sub, built, depth + 1);
            if (!child) return nil;
            item.submenu = child;
        }
        [menu addItem:item];
    }
    return menu;
}
static NSMapTable *MenuObjects(void) {
    return [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality valueOptions:NSPointerFunctionsStrongMemory];
}
static NSDictionary *MainMenu(NSArray *objs) {
    for (NSDictionary *o in objs)
        if ([o isKindOfClass:NSDictionary.class] && [NibString(objs, o[@"NSName"]) isEqual:@"_NSMainMenu"] &&
            MenuClass(objs, o, NSMenu.class)) return o;
    return nil;
}

void ShackNibInstallMainMenu(NSString *nibPath) {
    BOOL dir = NO;
    if ([NSFileManager.defaultManager fileExistsAtPath:nibPath isDirectory:&dir] && dir) nibPath = [nibPath stringByAppendingPathComponent:@"keyedobjects.nib"];
    NSData *d = [NSData dataWithContentsOfFile:nibPath];
    NSDictionary *root = d ? [NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:NULL] : nil;
    NSArray *objs = [root isKindOfClass:NSDictionary.class] ? root[@"$objects"] : nil;
    if (![objs isKindOfClass:NSArray.class]) return;
    NSMenu *menu = NibMenu(objs, MainMenu(objs), MenuObjects(), 0);
    if (menu) NSApplication.sharedApplication.mainMenu = menu;
}

// Frameworks such as Adobe AIR load their own main menu from NSData before calling -run.
// Other nibs (dialogs, panels) still report that they cannot be instantiated.
@interface NSNib : NSObject @end
@implementation NSNib {
    NSArray *_objects;
    NSDictionary *_info, *_menu;
}
SHACK_SAFETY_NET
- (instancetype)initWithNibNamed:(NSString *)name bundle:(NSBundle *)bundle { return [super init]; }
- (instancetype)initWithNibData:(NSData *)data bundle:(NSBundle *)bundle {
    if (!(self = [super init]) || !data.length) return nil;
    NSDictionary *root = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
    if (![root isKindOfClass:NSDictionary.class] || ![root[@"$objects"] isKindOfClass:NSArray.class] ||
        ![root[@"$top"] isKindOfClass:NSDictionary.class]) return nil;
    _objects = root[@"$objects"];
    _info = NibObject(_objects, root[@"$top"][@"IB.objectdata"]);
    if (![NibClass(_objects, _info) isEqual:@"NSIBObjectData"]) return nil;
    _menu = MainMenu(_objects);
    return self;
}
- (BOOL)instantiateWithOwner:(id)owner topLevelObjects:(NSArray **)objects {
    if (objects) *objects = nil;
    if (!_menu) return NO;
    NSDictionary *root = NibObject(_objects, _info[@"NSRoot"]);
    if (![NibString(_objects, root[@"NSClassName"]) isEqual:@"NSApplication"]) return NO;
    NSApplication *app = [owner isKindOfClass:NSApplication.class] ? owner : NSApplication.sharedApplication;
    NSArray *connections = NibMembers(_objects, _info[@"NSConnections"]);
    NSMapTable *built = MenuObjects();
    [built setObject:app forKey:root];
    id delegate = nil;
    for (id ref in connections) {
        NSDictionary *c = NibObject(_objects, ref);
        if (![NibClass(_objects, c) isEqual:@"NSNibOutletConnector"] || NibObject(_objects, c[@"NSSource"]) != root ||
            ![NibString(_objects, c[@"NSLabel"]) isEqual:@"delegate"]) continue;
        NSDictionary *dst = NibObject(_objects, c[@"NSDestination"]);
        NSString *name = NibString(_objects, dst[@"NSClassName"]);
        Class cls = name.length ? NSClassFromString(name) : Nil;
        if (![NibClass(_objects, dst) isEqual:@"NSCustomObject"] || ![cls isSubclassOfClass:NSObject.class]) return NO;
        delegate = [cls new];
        if (!delegate) return NO;
        [built setObject:delegate forKey:dst];
        break;
    }
    NSMenu *main = NibMenu(_objects, _menu, built, 0);
    if (!main) return NO;
    for (id ref in connections) {
        NSDictionary *c = NibObject(_objects, ref);
        NSString *label = NibString(_objects, c[@"NSLabel"]);
        NSDictionary *src = NibObject(_objects, c[@"NSSource"]), *dst = NibObject(_objects, c[@"NSDestination"]);
        id from = src ? [built objectForKey:src] : nil, to = dst ? [built objectForKey:dst] : nil;
        if (!from || !label.length || from == app) continue;
        if ([NibClass(_objects, c) isEqual:@"NSNibControlConnector"] && [from isKindOfClass:NSMenuItem.class]) {
            [(NSMenuItem *)from setTarget:to];
            [(NSMenuItem *)from setAction:NSSelectorFromString(label)];
        } else if ([NibClass(_objects, c) isEqual:@"NSNibOutletConnector"]) {
            if ([from isKindOfClass:NSMenu.class] && [label isEqual:@"delegate"]) [(NSMenu *)from setDelegate:to];
            else if (from == delegate && [to isKindOfClass:NSMenuItem.class]) {
                @try { [delegate setValue:to forKey:label]; }
                @catch (NSException *e) { NSLog(@"[ShackAppKit] menu outlet %@ failed: %@", label, e.reason); return NO; }
            }
        }
    }
    app.mainMenu = main;
    for (NSDictionary *o in built)
        if ([NibString(_objects, o[@"NSName"]) isEqual:@"_NSWindowsMenu"]) app.windowsMenu = [built objectForKey:o];
    if (delegate) {
        // The application delegate is weak and the caller may discard the top-level array.
        static char menuDelegate;
        objc_setAssociatedObject(app, &menuDelegate, delegate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        app.delegate = delegate;
        if ([delegate respondsToSelector:@selector(awakeFromNib)]) [delegate awakeFromNib];
    }
    if (objects) *objects = delegate ? @[main, delegate] : @[main];
    NSLog(@"[ShackAppKit] loaded main menu with %ld items, delegate %@", (long)main.numberOfItems, NSStringFromClass([delegate class]));
    return YES;
}
- (BOOL)instantiateNibWithOwner:(id)owner topLevelObjects:(NSArray **)objects {
    return [self instantiateWithOwner:owner topLevelObjects:objects];
}
@end
