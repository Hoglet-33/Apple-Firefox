# Glisse adaptation

Source: https://github.com/0kzh/glisse

Inspected source tree: `46be5ba07b60eb507e887ff338ded7840576a79f`,
November 1, 2026. The project page displayed version 0.5.0.

`themes/apple-material.css` and the final New Tab section of
`themes/apple-safari-content.css` adapt Glisse's light/dark neutral glass
palette, half-pixel inset rim, small drop shadow, saturation, and blur recipe
to Firefox's existing controls. Values were adjusted for text contrast and
native popup fallback. This is a CSS adaptation, not installation of the
Glisse React runtime.

The source's `src/internal/refraction.ts` explicitly limits its live-backdrop
SVG filter path to Chromium. Its other refraction path needs specially marked
content and a JavaScript lens renderer. Neither is introduced into the browser
chrome or arbitrary webpages. No simulated screenshot of private webpage or
desktop content is captured for this theme.

Reference downloads are retained under `previews/glisse-reference`. The
Glisse MIT license is included in `GLISSE-LICENSE.txt` and the theme package.
