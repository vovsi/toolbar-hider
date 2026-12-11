# Toolbar Hider

A tiny macOS menu bar app that hides other menu bar icons.

- **⌘-drag** any menu bar icon to the left of the `│` divider — it gets hidden.
- **Click** the Toolbar Hider icon — hidden icons appear.
- **Move the cursor away** from the menu bar — they hide again (delay is configurable).
- **Right-click** the icon — menu with Settings, updates and Quit.

Settings: language (English / Русский), launch at login, auto-hide delay, automatic update checks.

### Accessibility permission (recommended)

On macOS 27 hidden icons go into the system menu bar overflow (the `«` button macOS shows by itself).
With the Accessibility permission, clicking Toolbar Hider also opens that overflow, so hidden icons that
don't fit next to the notch are shown in place of the app menus. Clicking `«` yourself works too.
Without the permission, hidden icons reappear only if the menu bar has free space.

## Install

Requires macOS 13+ and Xcode Command Line Tools (`xcode-select --install`).

```bash
./install.sh
```

Builds the app and installs it to `/Applications` (or `~/Applications`).

macOS ties the Accessibility permission to the app's signature. An ad-hoc signed app loses it after every
rebuild, so sign with a stable identity if you have one; the updater reuses it:

```bash
TH_SIGN_IDENTITY="My Signing Identity" ./install.sh
```

## Updates

The app embeds the commit it was built from. It compares it with `main` on `origin`
(on launch, every 6 hours, or via "Check for Updates…"). When `main` has moved, it clones the
repo into `~/Library/Application Support/ToolbarHider/source`, runs `build.sh`, replaces the
installed bundle and restarts.

## Development

```bash
./build.sh                 # -> build/Toolbar Hider.app
./scripts/make_icon.sh     # regenerate Resources/AppIcon.icns
```

Set `TH_DEBUG_LOG=/path/to/file` to log separator layout decisions.

### How hiding works

Two status items: the toggle and a separator to its left. When collapsed, the separator is
stretched to the largest width that still fits into the free menu bar space, so every item to
its left overflows and macOS hides it. The free space depends on the frontmost app's menus,
so the width is searched per app and cached. On notched MacBooks a crowded menu bar may still
not have room to show every hidden icon next to it; with the Accessibility permission the app opens
macOS's `«` overflow so the rest are shown in place of the app menus.
