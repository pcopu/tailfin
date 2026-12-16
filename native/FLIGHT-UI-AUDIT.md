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
The native controls use panels instead of browser overlays. Search and importing use local data, not a live geocoder. The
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


## Photo album

On opening Album, the native window shows a scrollable contact sheet of
saved flight thumbnails, newest first. Selecting a photo opens a larger
preview with its time, coordinates when available, aircraft, weather and
dimensions. Previous/Next wrap. Return goes back to the gallery; a cancelled
save leaves the viewer open, and confirmed deletion of the selected photo
returns to the gallery only after the local file operation succeeds.
The separate collage composer requires four photos; the newest four are
arranged oldest-first, and 8K is offered only when all four originals meet
3840 × 2160. Save and share keep the prior local exporters and source data;
the album and composer do not add media or network providers.

Run the same portable suite above. The album probe checks 418 detail steps,
gallery reachability at zero to six saved photos, 16 resolution combinations,
and a real selected-photo delete against disposable originals. The 13
language packs include the original album and composer labels.

Still check native scroll, full-tile click, keyboard selection, save/cancel
and VoiceOver on Mac. The browser's tiled collage choice/swap layout is
still adapted to native slot popups. This gallery uses saved coordinates,
not a browser place-name label. Taking a photo from the native gallery
closes the panel to queue a live frame; open it again to see the result.
The separate Hangar interactive 3D model preview and online geocoder remain
outstanding.


## Hangar 3D inspection seam

`HangarInspection` now carries the actual geometry framing contract instead
of inventing a preview: Overview, Profile, Above, Tail, free drag, plus and
minus, Home, wheel modifiers/limits, editable session zoom and responsive
drawing size. Drag deselects the preset button without changing its target
(e.g. orbiting still centers the tail). It supplies the original 22° camera,
Metal clip rows, and the original gradient, lights and shadow settings to a
future independent preview viewport. Nothing in this state alters the
flight camera or paint. The geometry slice admits only a complete actual
local airframe: Cirrus hides its prop blur and flags its solid blades, and
A350 uses the exterior tree rather than the FlightDeck. There is no silhouette
substitute. Admission leaves geometry, texture IDs and paint untouched.

`node native/scripts/hangar-inspection.mjs` compares the authored Swift
state to the pinned browser camera and UI handlers. Optionally pass the
two existing local decoded GLBs (Cirrus then Airbus) to compare indexed
triangles, original source-tree bounds, hidden prop and airframe membership.
No asset is bundled or exported.

This is not yet a visible 3D preview. The open GPU step is an independent
AppKit/Metal view using the validated local Hangar model, `sourceToStudio`,
and `Camera.clipRows`. Give it a separate on-demand draw target, depth and
light-stage shadow pass, and temporary paint bindings for the chosen finish;
retain the active flight buffers and saved paint on cancel. Explicitly verify
original prop/deck visibility and a stock and changed finish from each
preset on Apple hardware. Geometry framing and controls alone do not prove
equivalent paint, cover/cockpit photographs, or a matching 3D image.
