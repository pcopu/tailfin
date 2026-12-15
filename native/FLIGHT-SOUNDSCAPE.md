# Procedural flight layers

On macOS, opt in with `--flight-audio enabled`, then press **U** to start. **U** again pauses effects and mutes the radio, including station changes made while muted. **B** steps through stations. The default is local playback only. No audio is embedded in the showcase movie.

### Live stations (off by default)

With `--flight-audio enabled`, set `--internet-radio enabled` only where listening is permitted. Until the user selects one of the five live stations with **B** or `--radio`, no stream starts. The opted-in live presets use the original catalog’s HTTPS URLs (Swiss Jazz, Swiss Classic and three Radio Paradise channels) instead of local files. Stations and their delivery providers see normal streaming traffic, including your IP address. There is no sign-in, recording or automatic network fallback. Muting silences the station but keeps it connected; switch to Off to disconnect. A continuous 14-second wait reports an error; select again to retry. The four studio presets remain local, even with this switch.

The offline `audio-controls.mjs` replay compares the catalog, disabled defaults, playback gain, rebuffering, timeouts and late events to the original controller without requesting any audio. Availability, redirects and AVPlayer output have not been tested.

### Offline studio programs

To prepare First Light, Salt Air, Nocturne and Driftwood from your authorized local source checkout (Swift 5.9+, Node 24), run the following at the repo root. Use an **existing directory outside the checkout**. The four stereo loops total about 121 MiB, and the tool will not overwrite an existing file.

```sh
swift build -c release --package-path native --product TailfinStudio
node native/scripts/prepare-studio.mjs --check
node native/scripts/prepare-studio.mjs /path/to/my-audio
swift run --package-path native TailfinMetal --flight-audio enabled --audio-directory /path/to/my-audio --radio driftwood
```

The prep script verifies the pinned local arrangement sources, sends 96 bars of note events per station to Swift, and checks the resulting stereo WAV format, frame length, level and channel difference. `--check` performs the render in memory and also compares the physical string model to the original. No requests, recordings, saved arrangements or generated music are needed in the native source tree. The app first tries an explicit `<station-id>.mp3`; absent that, a studio station can play its `<station-id>.studio.wav`. The app does not run JavaScript to play audio. Keep prepared material private unless you have permission to share it.

These are finite loops, not an indefinitely evolving Web Audio scheduler. Swift uses the original no-sample electric-keys fallback for piano, detuned ensemble, bass pulse, filtered brushes and the nylon string model. Articulation, hall, noise and compression are approximations. The loop wraps releases and primes the hall before its first frame. Listen for seam, mix and switching behavior on Apple hardware before claiming parity.

### Engine and weather layers

Each fan follows its own pan, gain, pitch, tone, two-sided pitch modulation (0.235 and 0.305 Hz) and four noise-band envelopes. A separate 48 kHz stereo source applies slipstream gust and RPM-dependent chop **per sample**, not at the flight frame rate. It uses the two original offsets into seamless brown noise. If a flight update is in progress, the audio block can reuse its previous control snapshot instead of waiting. `audio-controls.mjs` checks the resulting stream through both noise wraps against the original control calls and an independent filter calculation. This is not a recording from a browser.

The cockpit/wing isolation filter and 108 Hz cabin resonance operate on exterior sounds, not glazing droplets, rain, avionics, stall warning, interior recordings, or thunder. The 4.5 Hz warning follows simulation time, including intervening frames between 45 ms graph updates; an airframe switch bypasses that wait. The piston layer uses a seamless 125-turn shaft loop with 3× firing, 2.008× firing harmonic, prop pulse and soft clipping. Altitude affects turbo, weather affects wind/cloud/rain, and the stereo noise layers use distinct playback offsets.

On the Dot computer, build `swift build --package-path native --product TailfinReplay`, then run `node native/scripts/flight-soundscape.mjs` from the repository root. It compares the original TypeScript listener and engine controls with Swift over 532 frames including both aircraft, detached listeners, seven views, pauses and storm transitions. It compares seeded stereo pink/brown/white PCM to the original and verifies the six principal oscillator frequencies. The separate `audio-controls.mjs`, `thunder-audio.mjs` and `flight-effects-mix.mjs` cover airframe/recording, discharge and effects logic.

This is control-law and PCM evidence, not a listening result or browser-identical sound. The native adapter steps exponential controls at graph cadence, converts Q to octave bandwidth, uses calibrated headroom instead of the original compressor chain and approximates wave shaping/band limiting. Actual device playback, buffer deadlines, live streams, the four studio programs and the combined mix still need comparison. On a Mac check the transition from light chase into the cockpit, heavy wing/exterior switching, IMC and stall onset/release, radio mute/resume and no discontinuities at loop boundaries.
