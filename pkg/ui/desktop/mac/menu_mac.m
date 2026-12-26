#import "settings.h"
#include "../desktop_abi.h"
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <unistd.h>

#if !__has_feature(objc_arc)
#error "pkg/ui/desktop/mac/menu_mac.m must be compiled with -fobjc-arc"
#endif

// AppKit owns the field editor. Only intercept window-level Save and Close.
static BloodSettingsWindow *active;

@implementation BloodSettingsWindow {
    __weak NSWindow *_opener;
}

+ (instancetype)currentSettings {
    return [active isKindOfClass:self] ? active : nil;
}

- (instancetype)initWithSettingsSize:(NSSize)size title:(NSString *)title {
    self = [super initWithContentRect:(NSRect){NSZeroPoint, size}
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    if (self) {
        self.title = title;
        self.releasedWhenClosed = NO;
        self.delegate = self;
#ifdef __APPLE__
        self.restorable = NO;
#endif
    }
    return self;
}

- (void)showSettings {
    if (active && active != self) { [active makeKeyAndOrderFront:nil]; return; }
    active = self;
    if (NSApp.keyWindow != self && NSApp.keyWindow) _opener = NSApp.keyWindow;
    if (!self.isVisible) [self center];
    [self makeKeyAndOrderFront:nil];
}

- (void)windowWillClose:(NSNotification *)notification {
    [self makeFirstResponder:nil];
    [self resetSettings];
    NSWindow *opener = _opener;
    _opener = nil;
    if (opener.isVisible && (!NSApp.keyWindow || NSApp.keyWindow == self)) [opener makeKeyWindow];
    if (active == self) active = nil;
}

- (BOOL)canSaveSettings { return NO; }
- (void)saveSettings:(id)sender {}
- (void)resetSettings {}
- (void)cancelOperation:(id)sender { [self performClose:sender]; }

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    NSUInteger mods = NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagShift | NSEventModifierFlagOption;
    if ((event.modifierFlags & mods) == NSEventModifierFlagCommand) {
        NSString *key = event.charactersIgnoringModifiers.lowercaseString;
        if ([key isEqualToString:@"w"]) { [self performClose:nil]; return YES; }
        if ([key isEqualToString:@"s"]) {
            if ([self canSaveSettings]) [self saveSettings:nil];
            return YES;
        }
    }
    return [super performKeyEquivalent:event];
}
@end

// The UI thread queues a single atomic record per command. Wakes have no payload.
static int channel[2] = { -1, -1 };

static BOOL enqueue(int64_t event) {
    ssize_t written;
    do { written = write(channel[1], &event, sizeof event); } while (written < 0 && errno == EINTR);
    return written == sizeof event;
}

int32_t blood_ui_desktop_menu_wake(void) {
    return [NSThread isMainThread] && channel[1] >= 0 && enqueue(-2);
}

int64_t blood_ui_desktop_menu_read(void) {
    if (![NSThread isMainThread] || channel[0] < 0) return -1;
    int64_t event;
    ssize_t count;
    do { count = read(channel[0], &event, sizeof event); } while (count < 0 && errno == EINTR);
    return count == sizeof event ? event : -1;
}

@interface BloodMenuCommand : NSObject
@property (nonatomic, strong) NSMenuItem *item;
@property (nonatomic) uint32_t number, document, settings;
@end

@implementation BloodMenuCommand
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item != _item || NSApp.modalWindow) return NO;
    if (!NSApp.keyWindow) {
        // A detached window can close before its replacement becomes key.
        if (_settings == BLOOD_MENU_DISPATCH) return YES;
        if (active.isVisible || _document != BLOOD_MENU_DISPATCH) return NO;
        for (NSWindow *window in NSApp.windows) if (window.isVisible && window.canBecomeMainWindow) return YES;
        return NO;
    }
    if (![NSApp.keyWindow isKindOfClass:BloodSettingsWindow.class]) return _document == BLOOD_MENU_DISPATCH;
    if (_settings == BLOOD_MENU_SAVE_SETTINGS) return [(BloodSettingsWindow *)NSApp.keyWindow canSaveSettings];
    return _settings == BLOOD_MENU_DISPATCH;
}

- (void)choose:(NSMenuItem *)item {
    if (![self validateMenuItem:item]) return;
    if ([NSApp.keyWindow isKindOfClass:BloodSettingsWindow.class] && _settings == BLOOD_MENU_SAVE_SETTINGS) {
        [(BloodSettingsWindow *)NSApp.keyWindow saveSettings:item];
    } else if (!enqueue(_number)) {
        NSBeep();
    }
}
@end

static NSMutableDictionary<NSNumber *, BloodMenuCommand *> *commands;
static NSInteger appIndex;

int32_t blood_ui_desktop_menu_open(void) {
    if (![NSThread isMainThread]) return -1;
    if (channel[0] >= 0) return channel[0];
    if (NSApp.mainMenu.numberOfItems < 2) return -1;
    NSMenu *app = [NSApp.mainMenu itemAtIndex:0].submenu;
    if (!app || pipe(channel) != 0) return -1;
    for (int i = 0; i < 2; i++) {
        if (fcntl(channel[i], F_SETFL, O_NONBLOCK) < 0 || fcntl(channel[i], F_SETFD, FD_CLOEXEC) < 0) {
            close(channel[0]); close(channel[1]);
            channel[0] = channel[1] = -1;
            return -1;
        }
    }
    commands = [NSMutableDictionary dictionary];
    [app insertItemWithTitle:[@"About " stringByAppendingString:app.title] action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@"" atIndex:0];
    [app insertItem:[NSMenuItem separatorItem] atIndex:1];
    appIndex = 2;
#ifdef __APPLE__
    NSMenu *services = [[NSMenu alloc] initWithTitle:@"Services"];
    [app insertItemWithTitle:@"Services" action:NULL keyEquivalent:@"" atIndex:2].submenu = services;
    NSApp.servicesMenu = services;
    [app insertItem:[NSMenuItem separatorItem] atIndex:3];
#endif
    return channel[0];
}

static NSMenu *find_menu(uint32_t group, NSString *name) {
    NSMenu *bar = NSApp.mainMenu;
    if (group == BLOOD_MENU_APPLICATION) return [bar itemAtIndex:0].submenu;
    for (NSMenuItem *item in bar.itemArray) if ([item.submenu.title isEqualToString:name]) return item.submenu;
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:name action:NULL keyEquivalent:@""];
    item.submenu = [[NSMenu alloc] initWithTitle:name];
    [bar insertItem:item atIndex:group == BLOOD_MENU_FILE ? 1 : bar.numberOfItems - 1];
    return item.submenu;
}

static NSString *text(const uint8_t *bytes, uint64_t length) {
    if (!length) return @"";
    if (!bytes || length > BLOOD_DESKTOP_MAX_INPUT_BYTES || memchr(bytes, 0, length)) return nil;
    return [[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding];
}

void blood_ui_desktop_menu_insert(
    uint32_t group, const uint8_t *name, uint64_t name_len, const uint8_t *title, uint64_t title_len,
    const uint8_t *key, uint64_t key_len, uint32_t shift, uint32_t number
) {
    if (![NSThread isMainThread] || !commands || group > BLOOD_MENU_FILE || commands[@(number)]) return;
    @autoreleasepool {
        NSString *menu = text(name, name_len), *label = text(title, title_len), *shortcut = text(key, key_len);
        if (!menu.length || !label || !shortcut) return;
        NSMenu *into = find_menu(group, menu);
        NSInteger at = into.numberOfItems;
        if (group == BLOOD_MENU_APPLICATION) {
            if (appIndex == 2) [into insertItem:[NSMenuItem separatorItem] atIndex:appIndex];
            at = appIndex++;
        }
        if (!label.length) { [into insertItem:[NSMenuItem separatorItem] atIndex:at]; return; }
        BloodMenuCommand *command = [[BloodMenuCommand alloc] init];
        command.item = (NSMenuItem *)[into insertItemWithTitle:label action:@selector(choose:) keyEquivalent:shortcut atIndex:at];
        if (shift) command.item.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
        command.item.target = command;
        command.number = number;
        commands[@(number)] = command;
    }
}

void blood_ui_desktop_menu_update(uint32_t number, uint32_t document, uint32_t settings, uint32_t checked) {
    if (![NSThread isMainThread]) return;
    BloodMenuCommand *command = commands[@(number)];
    command.document = document;
    command.settings = settings;
    NSInteger state = checked ? NSControlStateValueOn : NSControlStateValueOff;
    if (command.item.state != state) command.item.state = state;
}
