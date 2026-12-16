# Credits

## Glisse

The light/dark neutral glass palette, half-pixel inset rim, small drop shadow,
saturation and blur recipe in `chrome/themes/apple-material.css` and the
frosted New Tab controls in `chrome/themes/apple-safari-content.css` are
adapted from **Glisse**:

- Source: <https://github.com/0kzh/glisse>
- Revision inspected: `46be5ba07b60eb507e887ff338ded7840576a79f`
- Licence: MIT, Copyright (c) 2026 Kelvin Zhang
- Full licence text: [`chrome/GLISSE-LICENSE.txt`](../chrome/GLISSE-LICENSE.txt)

Glisse is a React component library, not a Firefox theme. Only its visual
recipe was adapted; no Glisse runtime, JavaScript or build output is bundled.
Glisse's Chromium-only SVG backdrop refraction path is not reproduced here —
Firefox chrome cannot use it.

## Apple references

Safari's toolbar proportions were measured from Apple's public product imagery
and documented behaviour:

- <https://www.apple.com/safari/>
- <https://support.apple.com/guide/safari/>
- <https://support.apple.com/guide/mac-help/>

No Apple fonts, icons, wallpapers or other Apple assets are included in this
repository. The theme draws its own SVG glyphs and uses Firefox's own window
controls. The reference images used during development are not redistributed.

## Firefox

- Firefox UI source: <https://searchfox.org/mozilla-central/source/browser>
- `userChrome.css` documentation:
  <https://www.userchrome.org/how-create-userchrome-css.html>
- `toolkit.legacyUserProfileCustomizations.stylesheets`:
  <https://support.mozilla.org/kb/configure-firefox-with-userchrome-css>

## Screenshots

The PNGs in `screenshots/` are Firefox chrome renders from disposable,
automated test profiles. They contain Firefox's sample New Tab content and
placeholder bookmarks, not personal browsing data.
