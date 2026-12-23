# Glowing MaxDps

GPU-accelerated **Glowing Bars**-style action bar glow skin, smart color classification, out-of-range indicator, and missing self-buff reminders for **MaxDps** on **WoW: Forever (`16001`)**.

Pure Lua 5.1 — **zero external libraries**, non-invasive hooking (never modifies MaxDps files).

## Features

- **10 Glow Styles** (lazily created per style, mostly GPU `AnimationGroup`s):
  - `circling` *(default)* — exact Blizzard `ActionButtonSpellAlertTemplate` (`ProcStartAnim` → `UI-HUD-ActionBar-Proc-Loop-Flipbook`, optional start flash with anti-reflash protection on cast/ticks).
  - `clean` — `rotationhelper_ants_flipbook` (6×5, 30 frames).
  - `breathing` — soft `UI-TargetingFrame-Stealable` border pulsing `1.0 ↔ 0.45`.
  - `classic` — `IconAlert` soft square + `IconAlertAnts` 256×256 sheet march.
  - `brackets` — 4 minimal L-shaped corners with subtle GPU scale + alpha breathing.
  - `pixel` — crisp 1px base border + 8 orbiting bright dash segments.
  - `ring` — native round button border + halo for circular/ConsolePort bars.
  - `solid` — crisp 2px border with gentle alpha pulse.
  - `starburst` — dual counter-rotating `star4` halos.
  - `shimmer` — 1.5px border with diagonal light sheen sweeping across.
- **Mixable Shimmer Sweep Overlay** — layer the clipped diagonal shimmer sheen on top of any other glow style.
- **Color Modes:**
  - `smart` *(default)* — Glowing Bars palette:
    - **Red** — Proc (`IsSpellOverlayed`)
    - **White** — Cooldown (`>= 20s` base CD or MaxDps cooldown highlight)
    - **Purple** — Debuff / DoT (`MaxDps.DOTS` or harmful spell with `duration >= 6s`)
    - **Blue** — Buff / Helpful spell
    - **Orange** — Missing Weapon Buff
    - **Gold** — Default rotation ability
  - `maxdps` — uses MaxDps's own `highlightColor` / `cooldownColor`.
- **Out-of-Range Indicator** — secret-safe action/spell range check pauses the active glow animation, turns it crimson red, and pulses alpha (`0.90 ↔ 0.28`) until you move back into range.
- **Missing Self-Buff Reminders** — rank-agnostic, secret-value safe reminders across all 9 WoW: Forever classes (Warlock, Mage, Priest, Druid, Paladin, Shaman, Hunter, Warrior, Rogue) with out-of-combat `expirationTime` caching and `UNIT_SPELLCAST_SUCCEEDED` in-combat tracking. Supports Blizzard bars, Bartender4, Dominos, ElvUI, and macros.
- **Missing Weapon Buff Reminders** — orange reminders for Warlock (`Spellstone`, `Firestone`), Shaman imbues (`Flametongue`, `Rockbiter`, `Frostbrand`, `Windfury`), and Rogue MH/OH poisons via `C_Item.GetWeaponEnchantInfo` (`Imbue` type) with 30s expiry warning and spell/item/macro matching.
- **Enemy Target Filter** — hides rotation glows out of combat unless targeting a living attackable enemy (missing self-buff and weapon buff reminders stay visible).
- **Live Preview & 5s Bar Preview** — embedded clickable preview icon inside Options + `Preview on Bars (5s)` button to test styles on up to 5 action buttons.
- **Friendly Diagnostics** — loads via `OptionalDeps: MaxDps` and prints a clear chat warning if MaxDps is missing, disabled, or not loaded.

## Options & Slash Commands

Open via **ESC → Options → AddOns → Glowing MaxDps** or `/gmd options`.

| Command | Description |
| --- | --- |
| `/gmd` | Print current status and command list |
| `/gmd on` \| `off` | Enable/disable (falls back to default MaxDps glows when off) |
| `/gmd style <name>` | Switch style (`circling`, `clean`, `breathing`, `classic`, `brackets`, `pixel`, `ring`, `solid`, `starburst`, `shimmer`) |
| `/gmd color maxdps\|smart` | Switch color mode |
| `/gmd flash on\|off` | Toggle `ProcStartAnim` flash for `circling` |
| `/gmd shimmer on\|off` | Toggle mixable Shimmer Sweep Overlay |
| `/gmd buffs on\|off` | Toggle Missing Self-Buff Reminders |
| `/gmd weapon on\|off` | Toggle Missing Weapon Buff Reminders |
| `/gmd buffsdebug` | Print buff, aura, cache, and weapon imbue diagnostics |
| `/gmd range on\|off` | Toggle Out-of-Range Indicator |
| `/gmd target on\|off` | Toggle Only Show With Enemy Target |
| `/gmd scale <0.8-2.0>` | Adjust glow scale (default `1.45`) |
| `/gmd preview` | Preview current style on up to 5 visible bar buttons for 5s |
| `/gmd options` | Open Blizzard Options panel |

## License

GNU General Public License v3.0 — see [LICENSE](LICENSE).
