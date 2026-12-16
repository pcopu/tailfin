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
are not all translated. The local 3D inspector uses a separate native view. Live camera response,
layout at small sizes and localized keyboard handling need separate review.

## Typed Atlas places

Type a WGS-84 coordinate in Atlas, then **Bookmark** it or choose an
approach. With `--atlas-state FILE`, typed places reopen from Saved and
Recent alongside catalog landmarks. Each uses the original browser's
four-decimal identity, but stores the original admitted numeric fix and
polar-clamp status independently for each collection. Visiting a slightly
different point with the same rounded identity updates Recent without
moving the existing bookmark. Reopening the place reconstructs the original
local approach, terrain preflight, and share code; none of these actions
calls a geocoder or transmits the coordinates.

Visit behavior remains unchanged for named places: in-flight selection is
remembered when submitted, before terrain staging; first launch records only
a successfully prepared location. Opening the picker alone, copying or
cancelling does not add an entry. Clearing Recent removes those coordinate
payloads, not Saved, and refuses a stale confirmation even if the newly
visited point shares its previous rounded identity. Existing catalog-only
preferences read and write the original shape.

After a Swift build, `node native/scripts/atlas-coordinate-bookmarks.mjs`
replays the original browser preferences alongside the native local
bookmarks. Check actual editing, sharing, saved/recent selection, and
local-flight handoff on an authorized Mac separately.

## Storage and navigation

With local state configured, **Flight Menu → Local storage** shows the
configured categories only: the cache actor's tile usage, album originals
and thumbnails, recent places, and settings (including saved landmarks and
finishes). Source terrain, supplied models and photo JSON are not counted.
A failed measurement is marked unavailable rather than silently counted as
zero. Recent IDs, their optional coordinate payloads and other Atlas bytes share a file;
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
Online geocoding and browser-style share/paint previews remain outstanding.


## Hangar 3D inspection

Choose a prepared aircraft and paint, then **Inspect in 3D**. The view loads
the exact selection through existing local switch admission, validates the
original source exterior and reuses the embedded texture and selected
native A350 finish uploads. It never substitutes the development model or
changes flight, preference or stored paint on open or close. A missing
geometry, texture or Metal initialization failure is reported inside the
picker, and boarding remains a separate action. No provider or asset
download is involved.

The independent Metal view draws the admitted triangles with depth,
embedded or local base paint, cutoff, and a sorted glass/decal pass. It
uses the original 22° framing, transforms and local studio light directions,
with simplified shading and a plain backdrop. It is not the original
studio shadow-map/BRDF or a cockpit gallery. Overview, Profile, Above,
Tail, drag, wheel, zoom keys and Home are
local to that view. The Cirrus preview hides prop blur and keeps solid
blades; the A350 shows its exterior group and excludes FlightDeck.

In **Edit Paint** on the A350, **Preview Draft in 3D** applies a snapshot
of a valid unsaved draft to the admitted local stock geometry. The native
Skin, Wing and Fin recipes and Nacelle/Gold color factors are generated
for that private inspector only. Visible sponsor marks require matching
local outlines. Cancel closes the inspector to the unchanged draft; it
does not select or board that draft, create an output file, or alter the
saved paint. Another click previews further edits.

The SR22T draft uses the same action with an admitted local stock model
and the exact original `fuselage_color.webp` in the `sr22t/` directory.
It binds all seven original fuselage/control-surface regions, adjusts the
wheel-spat UVs only on the original hull, and projects two transparent
wing sheets using the original six-plane projector. These vertices and
temporary textures exist only in the inspector; stock and prepared flight
airframes are unchanged. No opaque, flat or synthetic wing sticker is
substituted. The original texture is hash-pinned and required even for a
draft with hidden marks. The existing local PNG-only 2D paint input does
not satisfy the 3D asset check.

`node native/scripts/hangar-inspection.mjs [CIRRUS_GLB A350_GLB]` checks
pinned camera actions, depth projection and the vertex layout. With the
two supplied original local models it independently compares bounds,
exterior/cockpit membership, embedded base textures, alpha modes,
far-to-near draw order across the four presets, and all twelve A350
native paint slots. No Mac or Apple Shader Compiler is used by this probe.

On an authorized Mac, open both stock aircraft and one separately admitted
paint in each preset; verify actual silhouettes, selected finish, depth,
glass and decals. Teardown should restore the nested picker focus and
leave the active flight, current camera, selection and preferences unchanged.
Check hardware drag/scroll/keyboard and the error message on unavailable
materials. The native view and MSL compile/render are not verified by a
portable build or Swift's Apple syntax parser.


### Album revisit admission

The pinned Album waits for `restoreFrame` before closing; a superseded aircraft selection does not close it. Native album details keep their selected photo on cancel or refusal. Admission reloads the bounded UUID record before staging and again before publication; a changed, removed, symlinked or out-of-range record cannot redirect the live session. The existing Flyby Hangar admission is shared. Current-window revisits can retain covered terrain even when aircraft changes. Ordinary paired regional moves use a private surface actor and require both launch and framing coverage. Both GPU allocations and all identity checks happen before applying aircraft/terrain/pose. Old v1 records keep using the selected appropriate Hangar finish; new appearance fields are local content digests, optional for unsupported draws, and never supply paths or lookup outside the user's local Hangar. Revisit does not write a saved finish, the gallery, or history. A same-session draft remains usable only while it is still being shown. The `live-hangar-switch.mjs` fixture compares the original exact pose/control calls and exercises stale, missing, modified and mismatching records and finishes through the native CLI. AppKit sheets, Metal publication and timing still need real Apple verification.
