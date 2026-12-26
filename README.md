# Glowing MaxDps

Give **[MaxDps Rotation Helper](https://www.curseforge.com/wow/addons/maxdps-rotation-helper)** crisp, modern **Glowing Bars**-style action bar animations, smart color coding, out-of-range warnings, and missing buff reminders — built specifically for **World of Warcraft: Forever (`16001`)**.

Just install it alongside MaxDps and play. It works right out of the box with zero extra libraries and never modifies MaxDps's own files.

**[Download on CurseForge](https://www.curseforge.com/wow/addons/glowing-maxdps)** • **[Join our Discord](https://discord.gg/VtCWJR33hV)**

---

## Features

- **10 Customizable Glow Styles** — Choose between **Circling** *(default)*, **Clean**, **Breathing**, **Classic**, **Brackets**, **Pixel**, **Ring**, **Solid**, **Starburst**, and **Shimmer**, plus adjust the glow size to fit your UI.
- **Mixable Shimmer Overlay** — Add a sleek diagonal light sweep on top of any glow style for extra visibility.
- **Smart Color Coding** *(fully customizable, or keep MaxDps's own colors)* — Instantly tell why an ability is highlighted, and click any of the **7 color swatches** (`Rotation`, `Proc`, `Cooldown`, `Debuff / DoT`, `Buff`, `Weapon`, `Out of Range`) in Options to customize it with the native color picker, live preview, and a **Reset Colors** button:
  - **Gold** — Regular rotation ability
  - **Red** — Active proc
  - **White** — Major cooldown
  - **Purple** — DoT or debuff
  - **Blue** — Buff / missing self-buff
  - **Orange** — Missing weapon buff
- **Instant Openers Out of Combat** — Automatically enables MaxDps out of combat so you immediately see your opener when targeting an enemy, while keeping your bars clutter-free when you don't have a hostile target.
- **Out-of-Range Indicator** — Freezes the animation and pulses crimson red whenever your target is too far away.
- **Missing Self-Buff Reminders** — Blue highlights on your action bars when an important class buff drops (supports all 9 classes, Blizzard bars, Bartender4, Dominos, ElvUI, and macros).
- **Missing Weapon Buff Reminders** — Orange highlights for Warlock **Spellstone / Firestone**, Shaman **weapon imbues**, and Rogue **poisons**, including a 30-second refresh warning before they expire.
- **Built-in Options & Live Preview** — Open **ESC → Options → AddOns → Glowing MaxDps** (or type `/gmd options`) to tweak every setting with a clickable live preview and a 5-second **Preview on Bars** button.

---

## Requirements

- **[MaxDps Rotation Helper](https://www.curseforge.com/wow/addons/maxdps-rotation-helper)** (plus your class module)
- **World of Warcraft: Forever**

---

## Quick Slash Commands

| Command | Description |
| --- | --- |
| `/gmd` | Print current status and all available toggles |
| `/gmd options` | Open the settings panel |
| `/gmd preview` | Preview your active glow style on your action bars for 5 seconds |
| `/gmd style <name>` | Switch style (`circling`, `clean`, `breathing`, `classic`, `brackets`, `pixel`, `ring`, `solid`, `starburst`, `shimmer`) |
| `/gmd color smart\|maxdps` | Switch between Smart colors and MaxDps colors |
| `/gmd on` \| `off` | Toggle Glowing MaxDps on or off |
| `/gmd opener on\|off` | Toggle Auto-Enable MaxDps Out of Combat (aliases: `autostart`, `ooc`) |
| `/gmd flash on\|off` | Toggle start flash for `circling` |
| `/gmd shimmer on\|off` | Toggle mixable Shimmer Sweep Overlay |
| `/gmd buffs on\|off` | Toggle Missing Self-Buff Reminders |
| `/gmd weapon on\|off` | Toggle Missing Weapon Buff Reminders |
| `/gmd range on\|off` | Toggle Out-of-Range Indicator |
| `/gmd target on\|off` | Toggle Only Show With Enemy Target |
| `/gmd scale <0.8-2.0>` | Adjust glow scale (default `1.45`) |
| `/gmd buffsdebug` | Print buff, aura, cache, and weapon imbue diagnostics |

---

## Community & Support

Have a bug report, feature idea, or question? Join the Discord community:
**[Join our Discord](https://discord.gg/VtCWJR33hV)**

---

<details>
<summary>Developer API (<code>_G.GlowingMaxDpsAPI</code>)</summary>

Other rotation helpers, addons, or WeakAuras can reuse all 10 glow styles, the Shimmer Sweep Overlay, Smart color palette, and Out-of-Range indicator directly — even if **MaxDps** is not installed.

```lua
local api = _G.GlowingMaxDpsAPI
if api then
    -- Inherits the user's active style, scale, shimmer mix, and OOR settings
    api:ShowGlow(ActionButton1, "MyAddon", { spellId = 686 })

    -- Or override individual options
    api:ShowGlow(ActionButton2, "MyAddon", {
        style = "pixel",
        color = { 0.2, 0.9, 0.5, 0.95 },
        shimmer = true,
        rangeCheck = false,
    })

    -- Hide one button or clear all glows owned by your key
    api:HideGlow(ActionButton1, "MyAddon")
    api:HideAll("MyAddon")
end
```

| Method | Description |
| --- | --- |
| `api:ShowGlow(button, key, opts)` | Show a namespaced glow (`opts`: `{ style, color, spellId, overlayType, scale, shimmer, startFlash, rangeCheck }`) |
| `api:HideGlow(button, key)` | Hide a specific glow owned by `key` |
| `api:HideAll(key)` | Clear all glows owned by `key` (or all external glows when `key == nil`) |
| `api:IsGlowing(button, key)` | Return whether the namespaced glow is currently shown |
| `api:GetVersion()` | Return `apiVersion, addonVersion` (e.g. `1, "1.0.0"`) |
| `api:GetStyles()` | Return a fresh list of all 10 style names |
| `api:GetSettings()` | Return a read-only copy of the user's current settings |
| `api:ResolveSmartColor(spellId, overlayType)` | Return Smart palette `r, g, b, a` for a spell |
| `api:OpenOptions()` | Open the Blizzard Options panel |

</details>

## License

GNU General Public License v3.0 — see [LICENSE](LICENSE).
