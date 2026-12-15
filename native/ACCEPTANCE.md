# Acceptance remaining for the native Tailfin port

Use the original pinned browser code for expected behavior. A portable planner
Run `bash native/scripts/accept-flight-ui.sh` from a checkout with the pinned upstream Git objects to reproduce the portable flight UI checks.
or a Swift syntax parse does **not** certify the corresponding AppKit, Metal,
audio, or video path. Leave experimental renderer defaults unchanged until
their native passes are checked.

| Area | Verified off Apple hardware | Still to accept |
| --- | --- | --- |
| Flight inputs and Hub | Original key latching and pause/blur clearing, page order and local capability fallbacks | Real keyboard focus across app/window switches, hardware gestures and wheel direction, actual modal tab focus and return to the prior pause state |
| Atlas, Flyby, album, Hangar | Original query and framing cases, local preview tile plan, paired-terrain gating and compatible model/album revisit staging | Original Lofoten camera shot and full sequence with real admitted imagery/elevation and correct local A350; negative tests also on Apple for wrong model, stale transfer and missing detail |
| Flight renderer | Pinned portable math and local texture/geometry admission for experimental terrain, weather and cockpit branches | Compile and run real Metal pipelines; compare depth/history resets, resize, origin shifts, native defaults, genuine cockpit and optical fixtures against original |
| Capture and audio | Offline showcase schedule/epoch and album metadata, audio/control policy, native source wiring | Inspect actual native output including no hidden fallback, dropped frames, broken timestamps or missing movies; listen to authorized audio and test OS share/capture permissions |

See [scenery sources](SCENERY-SOURCES.md) for what upstream uses and which
native options are admitted. Real coverage only passes when the actual chosen
provider and applicable terms permit that use. Never use synthetic imagery or
public elevation alone as proof of paired terrain, borrow upstream keys, or
bundle local aircraft, scenery, or audio without redistributable rights.

Keep native captures per renderer, device, input-set hash and Git commit.
Separate observed GPU pixels, display cadence, and provider coverage from
portable results. Retain the previous valid scene on refusal; confirm the app
reports unavailable data instead of replacing it with a plausible stand-in.
