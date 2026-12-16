# Matched finite land lighting diagnostic

The older frozen native frames use a single neutral slope multiplier
over the local photo. The original paired material computes an authored
decomposition: directional colored sun and ridge shadow, weather-colored
hemisphere/ground bounce, a wet/snow-specific specular response, and
source-noise micro relief. This difference exists **inside** real scenery
coverage. It does not account for the hard boundary of the 22 km finite grid.

This renderer-only, off-default diagnostic reuses the translated
`biomeLand` material over only unambiguous elevated land on the exact
locked 257² paired input. It excludes all points below 38 m and all
positive-water samples; lack of positive SCL water alone is not evidence
of dry land. The original simplified coastline optics is unchanged. It uses the original five image taps and local
16–48 km detail taper, same finite raw-height macro normals and eight
in-bounds terrain sun samples, and the active scene palette. The existing
coastal optics and classification paths still consume the original
photo, and the final land/water mix, aerial perspective and display
order do not change. This does not upload texture data, add terrain,
or enable the optional stock atlas material or its reflectance inputs.

```sh
node native/scripts/check-paired-land-light.mjs
# Actual paired diagnostic only after preflight and an authorized Mac slot:
"$APP" --check-scenery-once "$PLAN" ridge-light "$WORLD" "$NEW_RESULT" \
    --terrain-land-light original-browser
```

The differential runs actual pinned source and compiled shader
arithmetic with controlled intermediate values. It does not prove
Apple GPU derivative/sample behavior or the visual appearance of a
WebGPU frame. For a proper A/B, keep exact camera, source bytes and
all other switches, then compare unmodified GPU outputs on classified
dry support. Do not score the uncovered wedge. Do not combine this
exact **paired-low** material check with a new higher-resolution raster
unless the same five taps and gradients come from the same admitted
detail input in both renderers. This CLI refuses that combination (and
separate diffuse-normal or outer-ring switches) outright. The standalone
factor records a same-drawable receipt only after the bound raw-height
pass actually runs, without silently enabling the separate wet-sun factor.
