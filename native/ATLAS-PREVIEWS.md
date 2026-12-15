# Offline Atlas imagery previews

Set `TAILFIN_ATLAS_PREVIEW_DIRECTORY` to an absolute local folder before
launching the native Atlas. Populate it only with imagery you have permission
to use. The viewer looks for 256 × 256 Web Mercator PNG tiles at
`<directory>/<zoom>/<column>/<row>.png`; it neither downloads nor bundles tiles.

The preview uses the original Tailfin four-tile placement, including wrapped
columns, clamped rows and the Antarctic zoom cap. It only shows imagery when
all four tiles are present and valid; it never shows part of the previous
selection in place of a missing tile. This is a preview, not terrain coverage.
The separate terrain admission check still determines whether you can fly
there. Without the environment variable, the existing Atlas remains unchanged.

`node native/scripts/atlas-preview.mjs` compares the portable tile planner with
the pinned browser source. AppKit display and local PNG import still need native
execution verification.
