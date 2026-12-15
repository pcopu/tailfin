# Flight, Atlas, Flyby and Hangar interaction audit

Scope: Swift UI and controller behavior against the pinned Tailfin source,
not a claim of native render or screenshot parity.

| Area | Corrected behavior | Still needs a native run |
| --- | --- | --- |
| Flight | Apply menu edits before opening another action; discard on Cancel. Brackets cycle available tabs. The menu shows telemetry, terrain-floor warnings and a photo shortcut. | Change a setting, open another action, return and check it. Press K from the menu: the native panel closes and queues the next frame, rather than capturing behind an open overlay. |
| Atlas | Search from an empty collection, select by stable ID, and reselect the last admitted destination after a flight. A failed or superseded load cannot move that selection. | Try duplicate names, Saved, Recent, cancel a load and retry. Switch aircraft while loading; check the pending badge disappears. |
| Flyby | Import at launch, from the in-flight Atlas or from Share when the catalog is loaded. Review the destination coordinates, not the offset flight start. Invalid input returns to editing; Back and Cancel do not launch. | Check Paste, Back, Escape and aircraft mismatch. A valid code is not proof that local terrain or a matching aircraft is available. |
| Hangar | Disable planes with no local choices, distinguish the current aircraft, keep a paint selection per aircraft while browsing and identify paints by ID. | Switch planes and back; check draft choices, Save, Cancel and camera reset in flight. |

Run `SWIFT_JOBS=1 bash native/scripts/accept-flight-ui.sh` from the repo
root with the original source revision present. It builds TailfinCore,
exercises portable source comparisons including all 322 catalog links, and
parses the macOS app syntax. The Atlas review probe separately checks 506
precision pairs, an arbitrary coordinate, a framed A350 share, and stale
navigation completions. It never opens a network link or reads the clipboard.

These are *not* AppKit clicks, an Apple-SDK typecheck, or a Metal flight.
The native controls use panels and pop-ups instead of the browser overlays
and gallery. Search and importing use local data, not a live geocoder. The
Hangar needs prepared aircraft and paint choices. Local diagnostic messages
are not all translated. Browser-style 3D preview, live camera response,
layout at small sizes and localized keyboard handling need separate review.
