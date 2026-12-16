# Original Tailfin bloom

The pinned original enables constrained glow in linear HDR after cloud composition and before its ACES display curve. Native's previous original-color comparison had the transfer and exposure but omitted this glow. Below-threshold sky and terrain do not emit bloom; bright signals such as the solar disc and hot highlights can influence neighboring pixels. That describes the code, not a measured difference between the original browser and a native screenshot.

The new backend option is separate and off by default: `CloudScenePipeline(..., outputTransform: .originalBrowser, sourceBloom: true)`. It keeps the prior original-color and native-linear baselines unchanged. The checked sequence is:

1. Read the completed linear HDR composite (including enabled optical overlays). Downsample to the floor of half the full drawable width and height, gate Rec.709 luminance at 1.55 with a 0.01 shoulder, and store in RGBA16Float.
2. Progressively blur five levels with horizontal and vertical half-float passes. Use Three.js r187's Gaussian sizes 6/10/14/18/22, sigma = size / 3, and paired bilinear offsets.
3. Combine the five levels at radius 0.4 and strength 0.14 into the first horizontal target, now unused. At presentation, sample this glow and add it to linear scene RGB **before** ACES, exposure and sRGB transfer.

The cap admits five nonempty levels (drawables at least 32 × 32, within 8,294,400 pixels). A 2000 × 1300 capture uses 1000 × 650, 500 × 325, 250 × 162, 125 × 81 and 62 × 40 with roughly 18.17 MiB of additional storage. No bloom targets or pipeline are allocated in disabled mode. Record the actual `Work.bloomMipSizes` only after the complete GPU command succeeds and the same drawable is captured. Require full-size scene and original output mode for a matched comparison. The final drawable still needs native-display and ground timing checks.

Run `node native/scripts/check-source-bloom.mjs` from the repo root with Node 24, Swift, and a C++17 compiler with Float16 support. The probe reads the pinned original app options; exercises Swift size, tap and stage planning; and compares the production kernel body under a software texture shim to an independent evaluation of the [Three.js r187 BloomNode](https://github.com/mrdoob/three.js/blob/r187/examples/jsm/tsl/display/BloomNode.js). Fixtures include an odd-size image with warm/white highlights at center and edge, an entirely sub-threshold image, and the soft threshold shoulder at the minimum supported width. This is not an Apple shader compilation, device render, or a fabricated original-browser image.

For visual acceptance, capture ACES-only and ACES+bloom using otherwise identical inputs. Bind the five admitted target sizes in the receipt and compare the real original-browser frame, not an offline reconstruction. Exposure, terrain, ocean, sky/cloud phase, bloom and the original's aircraft-only FXAA are separate factors.

In the frozen CLI, select `--source-bloom original-browser` only with
`--capture-drawable 2000x1300 --output-transform original-browser` and
the original Flyby cloud phase. The encoder refuses to upsample a
smaller scene into this comparison. The capture copies the five actual
allocated mip sizes into `bloomMipSizes` only with the successful HDR
drawable; the independent verifier rejects any different or unrequested
pyramid. The otherwise identical ACES-only capture remains the control.
