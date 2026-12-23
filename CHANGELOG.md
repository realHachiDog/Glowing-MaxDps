# Changelog

## v1.0.0

- Initial release for WoW: Forever (`16001`).
- Non-invasive `MaxDps` hooks (`Glow`, `HideGlow`, `GlowSpell`, `DestroyAllOverlays`) with `OptionalDeps: MaxDps` and chat diagnostics when MaxDps is missing or disabled.
- 10 lazily created glow styles: `circling`, `clean`, `breathing`, `classic`, `brackets`, `pixel`, `ring`, `solid`, `starburst`, and `shimmer`.
- Mixable button-clipped `Shimmer Sweep Overlay` that layers on top of any other glow style.
- `smart` (default, Glowing Bars palette) and `maxdps` color modes with DoT/direct-damage duration filtering.
- Toggleable `ProcStartAnim` start flash with anti-reflash protection on casts/ticks.
- Out-of-Range indicator that pauses motion and pulses crimson red across all styles.
- Secret-safe Missing Self-Buff Reminders across all 9 WoW: Forever classes (multi-bar + macro aware).
- `Only Show With Enemy Target` filter out of combat.
- Native Blizzard Options panel with embedded clickable `Live Preview`, `Preview on Bars (5s)` button, and full `/gmd` slash commands.
