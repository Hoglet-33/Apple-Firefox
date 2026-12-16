# Design notes

These notes describe how the theme is built, so changes can be made without
guessing. All measurements are in CSS pixels at 100% zoom.

## Layout model

Firefox's browser chrome is a single flex column (`#navigator-toolbox`). The
theme reorders its children:

| Order | Element           | Height   | Notes                                   |
|-------|-------------------|----------|-----------------------------------------|
| 0     | `#toolbar-menubar`| auto     | only when the menu bar is visible       |
| 1     | `#nav-bar`        | 48 px    | traffic lights, navigation, address     |
| 2     | `#TabsToolbar`    | 36 px    | separate tab row with shared trough     |
| 3     | `#PersonalToolbar`| 26 px    | bookmarks bar                           |

Within `#nav-bar`, children are ordered with flex `order`: traffic-light box
(`-100`), sidebar (`-30`), back (`-20`), forward (`-19`), address container
(`0`), reload (`1`), everything else (`20`).

Above 1100 px the address container is fixed at `min(40.5vw, 600px)` and offset
so its centre matches the window centre within one pixel. Below that it
becomes a flexible centered element, which is closer to what Safari does on
small windows.

### Traffic lights

Firefox exposes the real window controls in
`#nav-bar > .titlebar-buttonbox-container` when the custom title bar is active
(`:root[customtitlebar]`). The theme hides the native icons, draws 12 px
circles with `::before` and paints the hover glyph with a `::after` mask, so
no fake buttons or new commands are introduced:

- `.titlebar-close` → close window
- `.titlebar-min` → minimize
- `.titlebar-max` / `.titlebar-restore` → maximize / restore

The restore button is shown only when the window is not maximized and vice
versa, using the `sizemode` attribute.

### Tabs

Tabs keep Firefox's own close button, moved to the leading edge with
`order: -1`. It is hidden until the tab is selected, hovered or focused, with
the same width reserved so the title never jumps. Pinned tabs keep their native
affordances. The tab strip background is the shared "trough" Safari uses, and
inactive tabs are transparent with a 1 px separator.

### Address bar

`--urlbar-height: 32px` with a 16 px radius. The input is centered until the
field is focused, opened or editing (`#urlbar[focused]`), then left-aligned.
The reload / stop button occupies a reserved 32 px slot inside the field and
fades out while the field is in use, which is why the field keeps
`padding-inline-end: 40px` in the resting state.

## Material

`apple-material.css` holds the Glisse-derived material layer:

- surfaces: `rgb(255 255 255 / .6)` over `--apple-toolbar`, with a
  half-pixel inset rim and a small shadow;
- the frosted New Tab search and tiles use `backdrop-filter: blur(...)` with
  `saturate(1.5)`;
- popup surfaces are nearly opaque so menus stay readable over any webpage.

Only Firefox chrome documents and the New Tab page are targeted. Ordinary
websites are never matched: every rule is inside an `@-moz-document` allowlist
of `chrome://browser/...` pages, `about:newtab` and `about:home`.

## Accessibility

- `prefers-reduced-transparency: reduce` swaps glass for opaque surfaces and
  removes `backdrop-filter`.
- `forced-colors: active` maps the palette to `Canvas`, `CanvasText`,
  `ButtonFace`, `ButtonText` and `Highlight`, and keeps control outlines.
- `prefers-reduced-motion` is respected by the transitions in
  `apple-surfaces.css`.
- Styling is visual only: focus rings, keyboard shortcuts, ARIA semantics,
  context menus and commands are Firefox's own.

## File map

| File                          | Purpose                                        |
|-------------------------------|------------------------------------------------|
| `userChrome.css`              | entry point, imports the toolbar theme         |
| `userContent.css`             | entry point, imports the New Tab theme         |
| `themes/apple-safari.css`     | layout, toolbar, tabs, address bar, title bar  |
| `themes/apple-safari-content.css` | New Tab page and glass controls            |
| `themes/apple-surfaces.css`   | menus, panels, sidebar, Settings and dialogs   |
| `themes/apple-material.css`   | Glisse-derived material layer                  |
| `icons/*.svg`                 | original 16–32 px glyphs                       |

## Known gaps

- Windows-only for the traffic lights. macOS keeps its own window buttons,
  and Linux window-control markup differs.
- The green button maximizes; it cannot tile into a macOS Space.
- Firefox chrome uses the platform's font stack; SF Pro is used only if it is
  installed.
- Hardware `backdrop-filter` output varies by GPU and by the reduced
  transparency setting, so the New Tab glass is not pixel-identical between
  machines.
- Firefox occasionally renames internal chrome elements between releases. The
  selectors are intentionally narrow and may need updates after major UI
  changes.

## Checking a change

```bash
python tools/check-package.py
```

It verifies that every `@import` and local `url()` resolves, that no absolute
paths leaked into the payload, and prints per-file SHA-256 checksums. Release
zips are produced by `.github/workflows/release.yml` on tag pushes.
