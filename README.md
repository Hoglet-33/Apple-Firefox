# Apple Firefox

A Safari-style theme for Firefox on Windows, built with `userChrome.css`.
Safari's separate tab row, traffic-light window controls, a centered address
bar that left-aligns while you type, macOS-style surfaces and menus, and a
frosted New Tab page — without changing any Firefox behaviour.

![Apple Firefox, light theme](screenshots/light.png)

![Apple Firefox, dark theme](screenshots/dark.png)

## Features

- **Safari's layout.** Tabs get their own row under the toolbar, the address
  field is centered (and jumps to the left while editing), back/forward sit in
  one pill, and tab close buttons move to the leading edge and appear on hover.
- **Real traffic lights.** Close / minimize / zoom are drawn as macOS-style
  buttons in the title bar, but they still run Firefox's own commands. Red
  closes, yellow minimizes, green maximizes and restores.
- **macOS surfaces.** Neutral light and dark palettes, half-pixel rims, subtle
  shadows, and matching styles for menus, panels, the sidebar, Settings,
  Add-ons, Downloads, Find, tab groups and the URL-bar results list.
- **Frosted New Tab.** The search field and shortcut tiles use a glass material
  over whatever wallpaper you already have. Firefox's own New Tab content,
  shortcuts, weather and customization stay intact.
- **No JavaScript.** The theme is CSS and SVG only. It makes no network
  requests, collects nothing, and leaves ordinary websites completely untouched.
- **Accessibility kept.** Reduced transparency, forced colors and reduced
  motion are handled; keyboard focus, screen-reader semantics, commands and
  tab lifecycle behave exactly like stock Firefox.

## What this is not

This is a Firefox theme, not Safari and not macOS. It cannot use WebKit,
iCloud, Safari's tab-group switching, macOS Spaces or Apple's compositor, and
it does not bundle Apple fonts (SF Pro is used only if you already have it).
The traffic lights are Windows-only. The green button maximizes; it does not
enter a macOS Space or show macOS tiling controls.

Not affiliated with or endorsed by Apple Inc. *Safari* and *macOS* are
trademarks of Apple Inc.

## Requirements

- Windows 10 or 11 (macOS and Linux work partially — see below)
- Firefox 158 or newer, desktop. Built against Firefox 158/159 and
  re-tested on 162.
- `browser.tabs.inTitlebar` left at its default (`1`) so Firefox draws the
  title bar and the traffic lights can be placed.

## Install

Pick one option.

### Option A — Windows, one click (recommended)

1. Download the latest `apple-firefox-*.zip` from
   [Releases](../../releases).
2. Extract it anywhere.
3. Double-click **`Install.cmd`**.
4. Fully quit Firefox and open it again.

The installer finds your Firefox profile (if you have several, it lists them
and asks which one), backs up the existing `chrome` folder to
`chrome.backup.<timestamp>`, copies the theme in, enables
`toolkit.legacyUserProfileCustomizations.stylesheets` in a clearly marked
block in `user.js` (only if it is not enabled already), and writes an
uninstall manifest.

Using more than one profile? Run `install.ps1 -AllProfiles` from PowerShell.

### Option B — PowerShell from source

```powershell
git clone https://github.com/Hoglet-33/Apple-Firefox.git
cd Apple-Firefox
.\install.ps1                 # pick your profile
.\install.ps1 -AllProfiles    # every profile in profiles.ini
.\install.ps1 -DryRun         # show what would happen
```

Then fully quit and reopen Firefox.

### Option C — Manual (any platform)

1. In Firefox open `about:support` and click **Open Profile Folder**.
2. Fully quit Firefox.
3. In the profile folder, create a folder named `chrome` if it does not exist.
4. Copy the **contents** of this repository's `chrome` folder into it, so you
   end up with `chrome/userChrome.css`, `chrome/themes/...` and
   `chrome/icons/...`.
5. Start Firefox, open `about:config`, accept the warning, and set
   `toolkit.legacyUserProfileCustomizations.stylesheets` to `true`.
6. Restart Firefox.

> **macOS / Linux:** `install.sh` does the same thing in a terminal
> (`./install.sh`, `./install.sh --all-profiles`, `./install.sh --uninstall`).
> The Safari layout, address bar and surfaces work, but the Windows-only
> traffic lights will not appear and macOS keeps its own native window buttons.

## Uninstall

Run **`Uninstall.cmd`**, or `.\install.ps1 -Uninstall`. It deletes only the
files it installed, restores any files it replaced from the backup, and
removes the marked `user.js` block. It keeps the `chrome.backup.*` folder so
you can inspect it; delete it yourself when you are happy.

Manual uninstall: delete the files listed in
`chrome/.apple-firefox/manifest.tsv`, delete that folder, and set
`toolkit.legacyUserProfileCustomizations.stylesheets` back to `false`.

## Troubleshooting

**Nothing changed.** The stylesheet pref is off, or Firefox was not fully
exited. Check `toolkit.legacyUserProfileCustomizations.stylesheets` in
`about:config`, quit Firefox completely (check the taskbar / Task Manager for
leftover `firefox.exe`), then reopen it. On Windows, closing the window may
still leave Firefox running in the background if that setting is enabled.

**"Firefox is running" error.** Quit it fully, or pass `-Force` /
`--force` if you know it is safe.

**The installer picked the wrong profile.** Use
`.\install.ps1 -ProfilePath "C:\path\to\profile"` (the folder that contains
`prefs.js`), or `-AllProfiles`.

**Traffic lights are missing.** They need Firefox's custom title bar. Set
`browser.tabs.inTitlebar` to `1` in `about:config` and restart. On macOS and
Linux the system's own window controls are used instead.

**I had another theme before.** It was copied to `chrome.backup.<timestamp>`
and is restored by the uninstaller. Old `userChrome.css` content is never
silently discarded.

**Something looks off after a Firefox update.** Firefox occasionally renames
chrome elements. Please open an issue with your Firefox version and a
screenshot.

## Your data stays yours

The theme is a set of CSS files and SVG icons. There is no JavaScript, no
background page, no network request and no telemetry. The installers only
write inside the chosen Firefox profile folder:

- the theme files under `chrome/`,
- a marked block in `user.js` **only if** the stylesheet pref is not already
  enabled,
- an uninstall manifest in `chrome/.apple-firefox/`,
- a backup copy of the previous `chrome` folder.

Nothing else is touched: no bookmarks, history, cookies, passwords, sessions,
extensions, Firefox installation files, policies, or other preferences. The
installers refuse to run while Firefox is open and print every profile they
modify.

## Customize

Everything lives in `chrome/themes/apple-safari.css` (toolbar, tabs, address
bar, title bar) and `chrome/themes/apple-safari-content.css` (New Tab page).
Most colours are `--apple-*` custom properties at the top of the window rule;
edit them and restart Firefox.

Optional extras, all disabled by default:

- **SF Pro** — if the font is installed it is used automatically; otherwise
  Segoe UI is used. No Apple fonts are included or downloaded.
- **Copy URL in URL bar** — if you already use that add-on, the theme restyles
  its page-action icon to match Safari's link button. Nothing is installed or
  enabled by the theme itself.
- **New Tab wallpapers** — Firefox's built-in wallpaper picker can be enabled
  in `about:config`, then reload the New Tab page:

  ```
  browser.newtabpage.disableNewTabAsAddon = true
  browser.newtabpage.activity-stream.newtabWallpapers.enabled = true
  browser.newtabpage.activity-stream.newtabWallpapers.user.enabled = true
  browser.newtabpage.activity-stream.newtabWallpapers.customWallpaper.enabled = true
  browser.newtabpage.activity-stream.newtabWallpapers.customWallpaper.library.enabled = true
  ```

  The theme's glass material sits on top of whichever wallpaper you pick.

## Project layout

```
chrome/            the payload copied into a Firefox profile
  userChrome.css   entry point (imports themes/apple-safari.css)
  userContent.css  New Tab entry point
  themes/          Apple/Safari CSS and the Glisse material layer
  icons/           original SVG glyphs
install.ps1        Windows installer / uninstaller
install.sh         macOS + Linux installer / uninstaller
Install.cmd        double-click wrapper for install.ps1
Uninstall.cmd      double-click wrapper for install.ps1 -Uninstall
tools/check-package.py   validates the payload (imports, refs, no local paths)
docs/DESIGN.md     design notes, measurements and sources
CREDITS.md         upstream licences and references
```

`python tools/check-package.py` validates every `@import` and local `url()`,
rejects absolute paths, and prints the payload checksums. It runs in CI.

## More views

![Sidebar](screenshots/sidebar.png)

## Credits

The glass palette and surface recipe are adapted from
[Glisse](https://github.com/0kzh/glisse) (MIT). Safari measurements were taken
from Apple's public product imagery. See [CREDITS.md](CREDITS.md) and
[chrome/GLISSE-LICENSE.txt](chrome/GLISSE-LICENSE.txt).

## License

Apache License 2.0 — see [LICENSE](LICENSE). The Glisse-derived material in
`chrome/themes/apple-material.css` and the New Tab glass controls remains
MIT-licensed; its notice is kept in
[chrome/GLISSE-LICENSE.txt](chrome/GLISSE-LICENSE.txt).
