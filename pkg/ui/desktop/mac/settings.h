#pragma once
#import <AppKit/AppKit.h>

// A native settings window retains its contents while visible. Subclass it to
// supply the form and save policy. The system field editor owns Edit actions.
@interface BloodSettingsWindow : NSWindow <NSWindowDelegate>
+ (instancetype)currentSettings;
- (instancetype)initWithSettingsSize:(NSSize)size title:(NSString *)title;
- (void)showSettings;
- (BOOL)canSaveSettings;
- (void)saveSettings:(id)sender;
- (void)resetSettings;
@end

// Wake the Blood menu descriptor without sending form contents through it.
int32_t blood_ui_desktop_menu_wake(void);
