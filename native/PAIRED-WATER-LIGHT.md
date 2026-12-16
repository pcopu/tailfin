# Finite paired water illumination diagnostic

This is one optional optical control for the exact finite original Lofoten
overlay, not stock 64 km mid-atlas behavior. It does not supply missing
terrain, infer a coastline, or change land, view geometry, or cloud
reflection. Keep it off for a visual baseline and for ordinary flights.
Use `--wet-terrain-sun original-browser` only on the frozen still entry
with `--capture-drawable 2000x1300 --ocean-surface experimental`.
It requires the exact existing masked 257² Lofoten elevation and RGB/alpha
sample hashes at zoom 11; no substituted chart, coarse grid, procedural
horizon or timed motion. No auxiliary reflection pass is selected. Change
only this flag for an A/B. The dry report identifies the admitted option but
cannot prove the shader; the PNG receipt records the same completed HDR
draw, its bound grid and the selected wet-only branch, not per-pixel shadow.

The original overlay’s terrain-sun sampler projects eight taps from
125 to 6,400 metres along the current sun. It reads the same a-to-d
triangulated raw heights as the visible surface, ignores out-of-pair taps,
and scales occlusion by 0.8. The default native local-ocean path instead
passes full sunlight to the water optics. The opt-in uses the frame's
already admitted elevation buffer and applies the factor only to
positively classified wet portions of the HDR terrain, before aerial
perspective and display. It does not enable the auxiliary reflection
terrain shader or any other water feature.

The original-browser arithmetic can be replayed locally without
rendering or disclosing scene assets:

```sh
node native/scripts/check-paired-water-sun.mjs "$EXACT_PRIVATE_OVERLAY_TERRAIN_TS" "$ADMITTED_PAIR"
```

An optional third input is a JSON array of real sampled wet positions with
a `position` field. Golden Cumulus uses the locked 14°/238° sun; the clear
lighting control uses 24°/254° on the same receivers. For the private
local-grid fixture, 46 of 474 sampled wet centres across the still and
motion anchors receive less than half the direct Golden sunlight; the
clear control leaves all those same samples unattenuated. This is a CPU
sample count, not a visible-pixel count or GPU result. Clear and Golden
Apple hardware captures with the same admitted source remain the gate.
