# ui.desktop

Optional desktop integration sibling package (`namespace ui.desktop`; `caps: []`) providing native file dialogs, dock badge updates, scheme-validated external URL opening, file-manager reveal, bundle-guarded user notifications (with dismissal), clipboard file-URL/PNG access, and the pure-Blood `CredentialHost` credential-storage service. Kept separate from `pkg/ui` so web, mobile, headless, and overlay callers do not pull in desktop frameworks.

## Key files

- `package.blood` — package manifest and per-OS FFI link rules
- `desktop.blood` — public desktop integration API
- `system.blood` — native `Host.Live` layer over `desktop_abi.h` (short-circuits to `Unsupported` on WebAssembly)
- `menu.blood`, `menu_tests.blood` — menu groups, command state and event decoding
- `menu_appkit.blood`, `menu_settings.blood` — AppKit command targets and the Settings window host
- `menu_runtime.blood` — runtime selectors and native method signatures
- `memory.blood` — deterministic in-memory `Host.Memory` test double and `MemoryDesktopCtrl`
- `cred.blood` — pure-Blood `CredentialHost` service and deterministic in-memory `CredentialHost.Memory` / `MemoryCredentialCtrl` test double
- `cred_darwin.blood` — native Darwin Keychain `CredentialHost.Live` layer over `KeychainSys` (fails `CredentialError.Unsupported` on non-Darwin targets)
- `darwin/` — Darwin Keychain shim (`keychain_darwin.h`, `keychain_darwin.m`; linked on macOS with `Foundation` and `Security`)
- `desktop_abi.h`, `desktop_stub.c` — C ABI header and `Unsupported` stub linked on Linux
- `mac/` — macOS implementation (`desktop_mac.m`) and native test files (`desktop_mac_test_hooks.h`, `desktop_mac_tests.m`)
- `win/` — Windows C23 Win32/COM implementation (`desktop_win.c`; dock badges and notifications return `Unsupported`)
- `desktop_tests.blood`, `cred_tests.blood`, `cred_darwin_tests.blood` — unit tests

## Native menus and Settings

Provide `ui.desktop.MenuBar` inside `provide { std.Unsafe }` on the UI thread. After opening the first shell
window, call `MenuBar.open()`. A negative descriptor means no menu is available.
Otherwise register the borrowed descriptor with the event loop. Insert each
command once with a stable ID and publish its current state.

```blood
ui.desktop.menu_insert(10, .Application, "Example", "Settings…", ",", false)
ui.desktop.menu_insert(11, .File, "File", "Save", "s", false)
let settings = ui.desktop.MenuState { role: .Settings }
let save = ui.desktop.MenuState { role: .Save, enabled: dirty }
settings.publish(10)
save.publish(11)
```

Drain `ui.desktop.menu_event()` until `.None` and check the chosen command
against the active document before applying it. `.Wake` signals a separate
native request sent with `MenuBar.wake()`. Refresh command state after a change. Existing Edit actions
stay on the responder chain, including in secure text fields.

On macOS, call `MenuBar.open()` before registering a subclass of `BloodSettingsWindow` to supply the form, `canSaveSettings`,
`saveSettings:` and `resetSettings`. Reuse `currentSettings` while it is open.
Call `showSettings` to bring the window forward. Closing ends editing, calls
`resetSettings`, releases the active form and returns focus to its opener.
The host checks Save against the key window without inspecting translated labels.

## Check & test

```sh
blood check pkg/ui/desktop/
blood test pkg/ui/desktop/
```
