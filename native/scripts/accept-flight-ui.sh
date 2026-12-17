#!/usr/bin/env bash
# Portable flight UI/source oracle only. Not a substitute for native acceptance.
set -euo pipefail
cd "$(dirname "$0")/../.."
swift build --package-path native --target TailfinCore -j "${SWIFT_JOBS:-2}"
for probe in flight-key-latch flight-stage-keys flight-library flight-hub-pages flight-quick-controls flight-conditions flight-flashes-live flight-live-layers flight-live-quality flight-live-controls local-scenery-credits flight-radio-menu flight-hud camera-cuts camera-gestures atlas-preview atlas-copy-link atlas-review album-detail album-share flight-navigation-status atlas-weather hangar-inspection; do
    node "native/scripts/$probe.mjs"
done
swiftc -frontend -parse -target arm64-apple-macosx13.0 native/Sources/TailfinMetal/*.swift
printf '%s\n' 'Portable flight UI acceptance passed. AppKit and Metal were not executed.'
