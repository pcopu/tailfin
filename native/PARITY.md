# Native port parity

| Workflow | Verified on the Dot | Not yet equivalent / remaining gate |
| --- | --- | --- |
| Flight, altitude, Swiss tour and input | Both aircraft replays; 32,768 key combinations; eight-waypoint tour; terrain-aware departure | Apple input, flight window, game controller |
| Fixed and rolling elevation | Three named destinations in both modes, local WGS84 starts, date-line tile planning, missing data rejection | Worldwide provider/cache policy, authorized terrain and aerial imagery, world visual parity |
| Framed Flyby and photos | Pinned Lofoten import, pose and code re-export; atomic photo/thumbnail metadata fixture, camera and scene revisit | Three-second Apple Flyby acceptance, actual Metal capture/PNG output, original Atlas/Flight Hub, video, social sharing |
| Clouds and atmosphere | CPU/reference controls, cache and HDR stage inputs, guarded Retina sizing | Opt-in live HDR wiring, ordered/failure-gated frame plan; legacy default unchanged. Metal shader, image and performance verification on Apple GPU |
| Aircraft | Two flight/control profiles; embedded GLB mesh, affine transforms, baked vertex-color liveries and embedded base-color material plans and opt-in skinless glTF clips and both upstream control-driven rig laws; development geometry | Verified real model/textures/liveries, animated submesh/material parity |
| Sound and radio | 252 upstream cases / 8,316 numeric controls, 131,406 looped words, 117,920 seeded glazing PCM samples, 10 stations / 11 radio states, 11 flap motor transitions | Apple AV output, full Web Audio mix, original studio programs, Internet station streaming, thunder; no redistributed recordings |

The Dot cannot run Apple's Metal/AppKit/AVFoundation paths. All local tile and audio imports require user-supplied inputs. No provider assets, private credentials or network-backed audio are part of the native package.

The searchable offline Atlas supports the full 322-destination pinned catalog from a locally exported language pack, with 13 locales and an exact portable search/filter oracle. Terrain remains local and independently validated; this doesn't provide worldwide coverage, geocoding, photos or the full Flight Hub.
