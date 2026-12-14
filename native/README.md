# Tailfin Native

Native Swift/Metal port in progress, based on Felix Yang's Tailfin at
`522c6550e0181cd64bef41434d4a724f6037a105`. The upstream MIT notice covers
the ported project code; see the repository LICENSE. The native package
does not bundle third-party scenery, imagery, aircraft assets, audio, or fonts.

The first checkpoint ports time-step bounds, weather turbulence, and climb
throttle offset. `swift run --package-path native TailfinReplay` emits
deterministic inputs for cross-language comparison. This is simulation-core
work, not a playable native build. Aircraft dynamics, scenery, Metal rendering,
controls, avionics, and native flight validation are still pending.

Native data providers must be integrated individually, retain visible
attribution and usage limits, and not treat the upstream asset ledger as
a redistribution license. See [upstream data and service credits](../docs/third-party.md).

The lateral controller now covers bank capture and leveling, opposite-roll
recovery, pedals, gusts, and autopilot bank commands. The same replay command
with `-- --lateral` records 480 consecutive states. All 3,360 reported values
matched the upstream TypeScript controller on the cloud host in this run.
