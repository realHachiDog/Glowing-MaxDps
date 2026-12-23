# Changelog

## v1.0.0

- Initial release for WoW: Forever (`16001`).
- Non-invasive `MaxDps` hooks (`Glow`, `HideGlow`, `GlowSpell`, `DestroyAllOverlays`) with `OptionalDeps: MaxDps` and chat diagnostics when MaxDps is missing or disabled.
- 10 lazily created glow styles: `circling`, `clean`, `breathing`, `classic`, `brackets`, `pixel`, `ring`, `solid`, `starburst`, and `shimmer`.
- Mixable button-clipped `Shimmer Sweep Overlay` that layers on top of any other glow style.
- `smart` (default, Glowing Bars palette) and `maxdps` color modes with DoT/direct-damage duration filtering.
- Toggleable `ProcStartAnim` start flash with anti-reflash protection on casts/ticks.
- Out-of-Range indicator that pauses motion and pulses crimson red across all styles.
- Secret-safe Missing Self-Buff Reminders across all 9 WoW: Forever classes (multi-bar + macro aware) with out-of-combat `expirationTime` caching and `UNIT_SPELLCAST_SUCCEEDED` in-combat tracking.
- Missing Weapon Buff Reminders (`Spellstone`, `Firestone`, Shaman imbues, Rogue MH/OH poisons) using `C_Item.GetWeaponEnchantInfo` (`Imbue` type), 30s expiry warning, orange palette, spell/item/macro matching, and `/gmd weapon on|off`.
- `Only Show With Enemy Target` filter out of combat.
- Native Blizzard Options panel with embedded clickable `Live Preview`, `Preview on Bars (5s)` button, `/gmd buffsdebug` diagnostics, and full `/gmd` slash commands.
- Fixed Lua 5.1 multi-return `UnitClass` bug (`GetPlayerClassFile()`), hardened `secret` aura scanning, and updated `16001` action slot detection order (`GetPagedID` → `CalculateAction` → `btn.action` → `GetAttribute`).
