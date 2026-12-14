# Tailfin Native

An in-progress Swift/Metal port of Felix Yang's Tailfin, pinned to upstream
`522c6550e0181cd64bef41434d4a724f6037a105`. Keep the repository's MIT notice
with the translated code. This native package bundles no third-party scenery,
aircraft, imagery, fonts, or audio.

## Development flight

On macOS with Xcode and a Metal device, run from the repository root:

```sh
swift run --package-path native TailfinMetal
```

A/D bank, W/S throttle, Q/E rudder, L level, G flaps, P autopilot, M weather.
The developing Metal view uses an original procedural landscape and adjustable
haze, not Tailfin's streamed Earth or volumetric clouds. It flies the upstream light-cruise tuning. Both upstream
fixed-wing profiles are available in Swift; there is no aircraft picker yet. The app has not yet
been compiled against the Apple SDK or exercised on an Apple GPU.

## Verified in the cloud

`swift run --package-path native TailfinReplay` prints the deterministic
atmosphere replay; add `-- --lateral` for the lateral replay. The Swift package
builds on the cloud host, and the macOS source parses for arm64. Native AppKit
type checking, MSL compilation, and rendering remain separate checks.

- 67 time-step, weather, turbulence and throttle-offset values compared with
  the pinned TypeScript source.
- 3,360 lateral readings matched exactly across 480 sequential steps.
- 3,600 propulsion readings matched exactly across 720 sequential steps.
- 532 altitude/atmosphere values and 378 altitude modes matched exactly.
- The integrated Swift flight advanced 1,200 steps with manual override,
  autopilot reengagement, terrain clearance and flap deployment. This is not
  full upstream trajectory parity.

Earth providers and attribution, aircraft models and selection, route navigation,
seven camera modes, full weather rendering, and live native validation remain
pending. Provider terms must be reviewed separately; see the upstream
[third-party ledger](../docs/third-party.md).
