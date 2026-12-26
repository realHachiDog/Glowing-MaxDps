# Changelog

## v1.1.1

- **Starburst Animation Fix:** Split `BuildStarburstLayer` into 3 independent `AnimationGroup`s (`6s` rotation, `9s` counter-rotation, `2s` alpha pulse) so animations loop smoothly without stalling on shared `Order` boundaries.
- **Out-of-Range Stability & Zero-Alloc Guard:** Prevented 1-frame flicker and redundant `C_Timer.After(0)` closure allocations when MaxDps refreshes glows on an already-paused Out-of-Range button.
- **In-Combat Weapon Buff Tracking:** Separated Rogue Main-Hand / Off-Hand expiry timers, added per-imbue duration metadata (`dur`), and replaced English-only `"^create "` filtering with a locale-independent `WEAPON_CREATE_SPELL_IDS` exclusion table.
- **Missing Buff Overlap & Instant Transition:** `ButtonHasActiveMaxDpsGlow` now checks all active MaxDps overlay IDs (not just `"next"`), and `md.Glow` immediately hides missing-buff / weapon-buff reminders on the same button.
- **Raid Performance (`UNIT_AURA`):** Added `0.15s` debounce to `UNIT_AURA` aura scans and reused wiped scratch tables in `ScanPlayerAurasSafe()`.
- **Live Preview, Public API & Cleanups:** Options Live Preview now plays the actual paused + pulsing Out-of-Range effect on the `oor` cycle; external `ext:` PublicAPI glows keep working (including OOR range tracking) even when `/gmd off` disables MaxDps skinning; reset `_gmdPaused` flag on style switches; cleaned up dead code/temp tables and cleared all Ketho WoW API / LuaLS warnings (`0 errors / 0 warnings`).

## v1.1.0

- **Customizable Smart & Out-of-Range Colors:**
  - Added 7 clickable color swatch buttons in Options (`Rotation`, `Proc`, `Cooldown`, `Debuff / DoT`, `Buff`, `Weapon`, `Out of Range`) opening the native WoW `ColorPickerFrame` (`SetupColorPickerAndShow` + legacy fallback).
  - Live-updates both the embedded Options preview and active bar glows while picking, restores the previous color on Cancel, and includes a `Reset Colors` button (also reset by `Reset to Defaults`).
  - Exposed `smartColors` in `_G.GlowingMaxDpsAPI:GetSettings()`, and `ResolveSmartColor()` / `Preview on Bars (5s)` automatically use customized colors.
- **Performance & Anti-Hitching Optimization (~0.06% CPU):**
  - Switched `UNIT_AURA`, `UNIT_SPELLCAST_SUCCEEDED`, `UNIT_PET`, and `UNIT_INVENTORY_CHANGED` to `RegisterUnitEvent(..., "player")` so other units never trigger unnecessary updates.
  - Cached discovered action buttons (`knownActionButtons`) and buff/weapon button maps with `0.15s` debounced invalidation on bar/spell changes, plus a `+2.0s` post-login refresh for late-loading bar addons.
  - Added early-exit in `UpdateMissingBuffGlows` when no buffs are missing, eliminating unconditional ~540-global action button scans every second.
  - Skipped redundant `ShowOverlay()` calls for unchanged buff/weapon overlays, reused `activeMap[overlay]` tables in-place to cut GC pressure, cached global API lookups and memoized spell names, and tuned the fallback buff expiry ticker to `2.0s`.

## v1.0.1

- Fixed **Shimmer Sweep Overlay** (and the `shimmer` style) disappearing while Out of Range — the crimson-red shimmer now continues sweeping smoothly alongside the Out-of-Range pulse instead of freezing off-screen at `alpha = 0`.
- Fixed a `FlipBook` sprite-sheet glitch where the first Out-of-Range target after `/reload` showed an uncropped grid of small red circles on `circling` (`ActionButtonSpellAlertTemplate`) and `clean` (`rotationhelper_ants_flipbook`): guarded `SetAtlas(LOOP_ATLAS)` to run once, suppressed `ProcStartAnim` when already Out of Range, and deferred `FlipBook` pause by 1 frame (`C_Timer.After(0)`) with a race-safe token so frame 1 is always cropped before pausing.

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
- Added `Auto-Enable MaxDps Out of Combat` (`forceOutOfCombat`, default `true`), automatically setting MaxDps `onCombatEnter = false` and starting rotation tracking on login so openers appear out of combat without manual `/maxdps` configuration or `/reload`, with an Options panel checkbox and `/gmd opener on|off` (aliases: `autostart`, `ooc`).
- Added public `_G.GlowingMaxDpsAPI` (`ShowGlow`, `HideGlow`, `HideAll`, `IsGlowing`, `GetVersion`, `GetStyles`, `GetSettings`, `ResolveSmartColor`, `OpenOptions`) so other rotation helpers, addons, and WeakAuras can reuse all glow styles, shimmer mix, smart colors, and out-of-range detection without requiring MaxDps.
