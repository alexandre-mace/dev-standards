# macOS menu bar apps

> Written on 31 December 2026 from eight apps (7,500 lines of Swift, tests aside) and Apple's documentation, on macOS 27.3 with Swift 6.4.

Small personal tools that live in the menu bar, each in its own repository, with a host app
that can group them under a single icon. No Xcode project, no App Store, no external
dependency: Apple's frameworks only.

## Starting an app

`template/` is a complete app that builds: copy it, then replace `Sample`, `sample` and the
`star` symbol everywhere, folder names included.

```bash
cp -R ~/dev/dev-standards/macos-menu-bar/template my-tool
```

## Structure

- **`Sources/<Tool>Kit/`**, a library that holds the whole tool, and **`Sources/<Tool>/main.swift`**,
  a thin app that only displays it. The host app imports the first and ignores the second.
- **macOS 14.4 as the floor**, the version that brings `NSMenuItem.subtitle`. It is written twice,
  in `Package.swift` and in `Info.plist` (`LSMinimumSystemVersion`).
- **`swift-tools-version: 5.10`** keeps the Swift 5 language mode, so the strict concurrency checks of
  Swift 6 stay off.
- **AppKit for the menu**, SwiftUI only inside a window that needs it.

## The contract of a tool

A `public final class <Tool>Tool: NSObject`, without a menu bar item (`template/Sources/SampleKit/`):

| Member | Role |
|---|---|
| `start()` | Starts timers and listeners. Nothing runs from `init` |
| `onChange` | Called when the state changes, so that the host redraws its icon |
| `menuItems()` | The menu of the standalone app |
| `settingsItems()` | The settings alone, when there are any, for the submenu of the tool's row in the host |
| `enabled` or `active`, `subtitle`, `toggle()` | What the host needs for its own row and switch |
| `stop()` | Only when quitting has to restore something on the Mac |

The contract is a convention, not a Swift protocol: a shared protocol would need a repository
that every tool imports. Two tools never import each other, the host links them through closures,
set before `start()`.

The host's `Package.swift` takes the sibling folder when it exists, GitHub otherwise. A change in a
tool reaches the host when the host is rebuilt.

```swift
func tool(_ name: String) -> Package.Dependency {
    let sibling = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent(name).path
    if FileManager.default.fileExists(atPath: sibling + "/Package.swift") { return .package(path: sibling) }
    return .package(url: "https://github.com/<owner>/\(name).git", branch: "main")
}
```

## The base every app shares

`template/Sources/Sample/main.swift` holds the menu bar item, the menu rebuilt each time it opens,
the opening at login through `SMAppService.mainApp`, and Quit. It is copied, not shared as a library: the
eight apps have 35 lines in common, under 4 % of their code, too little to justify one more repository to resolve and publish.

- **The icon is a template image** (`isTemplate = true`, black and transparent only), which macOS tints
  with the menu bar. Several states side by side are drawn into one template image, at a fixed
  width when the content changes, or the neighbouring items move.
- **An inactive tool** sets `appearsDisabled` on the button rather than a second icon.
- **No Dock icon**: `LSUIElement` in `Info.plist` and `setActivationPolicy(.accessory)`.

## Settings

`UserDefaults(suiteName: "local.<tool>") ?? .standard`, the standalone app's own domain, so that the
host reads the same settings. The fallback is what makes it work: inside the standalone app, that name is its
own identifier, and the initializer returns `nil`. Both apps would act twice on the same
Mac, so only one of the two runs at a time.

## Building, signing, permissions

`./build-app.sh` builds into `build/`, `--install` also replaces the app in `/Applications` and
relaunches it. The script is the same file in every app, copied from `template/`: a call to
`dev-standards` would leave a public clone unable to build. What differs between apps is in `Info.plist`,
`Tools/make-icon` and the modules' resources. It is changed here first, then copied; it warns when an app's
copy differs from the one here.

macOS attaches a permission (camera, keyboard, accessibility) to the app's designated
requirement ([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)).

- **What keeps it**: a certificate created once per Mac by `make-certificate.sh`. The script finds
  it and sets the requirement to the identifier plus that certificate.
- **What loses it**: an ad hoc signature, whose requirement changes with every build, a
  certificate created again, or another identifier.
- **Never a requirement on the identifier alone**: it survives rebuilds without a certificate, but any
  program that takes the same identifier inherits the permission.
- **When `codesign` asks for the key**, answer « Autoriser », not « Toujours autoriser », which would let another
  program sign with it. `SIGNING_CERTIFICATE=-` signs ad hoc, for a build that must not wait for that answer.
- **The permission belongs to the app that hosts the tool**: the host declares every usage description
  (`NSCameraUsageDescription`…) of its tools in its own `Info.plist`.

## Checking

- **`swift test`** covers at least the tool's rules, extracted into functions that take values and
  touch neither the hardware nor the installed app's settings: a threshold, a parser, a state.
- **On screen**, every time: the icon on a light and a dark menu bar, the menu open, the
  switch both ways, quitting and relaunching. Implementing `applicationShouldHandleReopen` to
  open the menu lets `open -a <App>` show it for a capture.
- **A window** is drawn to a PNG by a test, in light and dark, with invented data
  (`cacheDisplay(in:to:)`), skipped unless an environment variable gives the folder.
- **A behaviour that depends on macOS** is logged with `Logger(subsystem: "local.<tool>")` and read
  with `/usr/bin/log show --predicate 'subsystem == "local.<tool>"'` (zsh has its own `log`).

## Traps already paid for

- A tooltip on the menu bar item can stay stuck on screen: none on an item that opens a menu.
- `performClick` does not open the menu of an app in the background: activate it, then `popUp` on the next turn of the main queue.
- A window opened from a menu action waits for the menu to close: `DispatchQueue.main.async`.
- A menu line without an action is greyed out: text meant to be read goes in a custom view.
- A custom view meant to be clicked still needs an action on its `NSMenuItem`, and `acceptsFirstResponder`: without them the arrow keys skip it and Space does nothing.
- `Bundle.module` looks at the root of the app, where the signature allows nothing: read `Contents/Resources` first.
- A missing `NSMotionUsageDescription` does not refuse the access, macOS kills the app.
- `kill` skips `applicationWillTerminate`: what the tool changed on the Mac is also restored at the next launch.
- The state of the Mac is read from the Mac (`pmset -g`), never from a variable that another program can make wrong.
- A permission is granted in Settings while the app runs: check again every two seconds until it arrives.
- macOS turns off a keyboard listener it finds too slow: turn it back on at `tapDisabledByTimeout`.
- Carbon hot keys need no permission, but registering one already taken by another app reports no error.
- A running `AVAudioEngine` keeps the Mac awake: stop it after a few seconds of silence.
- An iPhone shows up as a camera: `isContinuityCamera` tells it apart, never pick it by default.
- An external display disappears for a moment on wake: act after three stable seconds.
