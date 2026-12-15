# Flight, Atlas, Flyby and Hangar interaction audit

Scope: Swift UI and controller behavior against the pinned Tailfin source,
not a claim of native render or screenshot parity.

| Area | Corrected behavior | Still needs a native run |
| --- | --- | --- |
| Flight | Apply menu edits before opening another action; discard on Cancel. Brackets cycle available tabs. The menu shows telemetry, terrain-floor warnings and a photo shortcut. | Change a setting, open another action, return and check it. Press K from the menu: the native panel closes and queues the next frame, rather than capturing behind an open overlay. |
| Atlas | Search from an empty collection, select by stable ID, and reselect the last admitted destination after a flight. A failed or superseded load cannot move that selection. | Try duplicate names, Saved, Recent, cancel a load and retry. Switch aircraft while loading; check the pending badge disappears. |
| Flyby | Import at launch, from the in-flight Atlas or from Share when the catalog is loaded. Review the destination coordinates, not the offset flight start. Invalid input returns to editing; Back and Cancel do not launch. | Check Paste, Back, Escape and aircraft mismatch. A valid code is not proof that local terrain or a matching aircraft is available. |
| Hangar | Disable planes with no local choices, distinguish the current aircraft, keep a paint selection per aircraft while browsing and identify paints by ID. | Switch planes and back; check draft choices, Save, Cancel and camera reset in flight. |

## Keyboard and accessibility

Esc, C and the native Y shortcut all open Flight Menu. Its Flight tab has
a **Keyboard** guide instead of a permanent wall of text over the scene.
Toolbar buttons have labels even in icon-only mode. Toggle state reflects
the live HUD and shutter, rather than the last button press. Menu labels
distinguish returning to an already paused session from resuming a running
one. Standard Edit commands target the focused text field. Check this on
Mac by pasting into Atlas and Flyby, pressing Escape to cancel, and clicking
the scene before checking the flight controls again.

Run `SWIFT_JOBS=1 bash native/scripts/accept-flight-ui.sh` from the repo
root with the original source revision present. It builds TailfinCore,
exercises portable source comparisons including all 322 catalog links, and
parses the macOS app syntax. The Atlas review probe separately checks 506
precision pairs, an arbitrary coordinate, a framed A350 share, and stale
navigation completions. The stage-key probe compares six physical key
bindings under sixteen repeat/modifier combinations with the original
handler, plus the guide across four audio/album profiles. These probes
never open a network link or read the clipboard.

These are *not* AppKit clicks, an Apple-SDK typecheck, or a Metal flight.
The native controls use panels and pop-ups instead of the browser overlays
and gallery. Search and importing use local data, not a live geocoder. The
Hangar needs prepared aircraft and paint choices. Local diagnostic messages
are not all translated. Browser-style 3D preview, live camera response,
layout at small sizes and localized keyboard handling need separate review.

## Storage and navigation

With local state configured, **Flight Menu → Local storage** shows the
configured categories only: the cache actor's tile usage, album originals
and thumbnails, recent places, and settings (including saved landmarks and
finishes). Source terrain, supplied models and photo JSON are not counted.
A failed measurement is marked unavailable rather than silently counted as
zero. The recent ID payload and the other Atlas bytes share a single file;
the total counts that file only once.

The Album action goes directly to photo management. Clearing either the tile
cache or recent places requires a separate confirmation. Clearing recent
places rereads the record, refuses a changed visit list, and preserves
bookmarks saved since the panel opened. The fixture journey verifies both
image sizes against the original storage cursor and checks that old
confirmations, malformed files and symlinks do not authorize a clear.
No actual flight data is used by the probe. A native run still needs to
check nested dialog focus, cancellation, and return to the selected tab.
