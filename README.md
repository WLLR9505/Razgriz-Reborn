# Razgriz Reborn

**Experimental 014 · 1.0.4-r.c** · AC5 Recomp V3.2 · Windows x64
Created by **WLLR9505 a.k.a. Blaze_ZER09**

Razgriz Reborn is a Lua mod for *Ace Combat 5: The Unsung War*. Choose two special weapons for Blaze, find aircraft that carry both, and switch weapons in flight. Boresight helps you pick a target near the center of the screen, and a target health bar shows how much damage it has taken.

## Experimental wingmen

This playtest build includes the complete 1.0.4 loadout and targeting features plus more aggressive wingmen and a squad information panel. Back up your saves before testing.

- All three wingmen start at skill 100. They can use special weapons autonomously and fire standard missiles in pairs when conditions allow.
- In a mission with wingmen, hold **D-pad Down** for about half a second at 60 Hz, then release. Tap Down again to close the panel. With the panel closed, a short tap still issues **Cover**.
- Each row shows a callsign, special weapon, remaining special ammunition, squad order and kill count. Two dashes mean ammunition data is unavailable.
- The panel is read-only. Orders apply to the squad and the right stick remains available for the camera.

The title screen shows the base version. Check `last-play.log` for `[RR-WING] ready` to verify the experimental modules loaded. To return to the stable version, close the game and replace the entire mod folder with the one from [release/github](https://github.com/WLLR9505/Razgriz-Reborn/tree/release/github).

## Installation

You need AC5 Recomp V3.2 with the ABI 3 mod loader and your own US game disc image (SLUS-20851). This repository contains only the mod. The game, runtime and disc assets are not included.

1. Close the game and back up your saves. If upgrading, also back up any changes to `config/weapons.lua`.
2. Move any previous copy of Razgriz Reborn outside the game's `mods` folder.
3. Copy `mods/razgriz_reborn` from this repository into the game's `mods` folder. Check that `mods/razgriz_reborn/mod.toml` sits alongside `script.lua`.
4. Start the game as usual. Look for **RAZGRIZ REBORN v1.0.4-r.c** at the bottom right of the title screen. You can also check `last-play.log` for `[Razgriz Reborn] Experimental 014`.

To disable the mod, close the game, set `enabled = false` in `mod.toml` and restart. To uninstall, remove only the `mods/razgriz_reborn` folder.

## Controls

The labels below use the game's logical controls. The **Modern** layout swaps the shoulder buttons and triggers. Custom mappings follow your AC5 Recomp settings.

| Screen | Action | Classic | Modern |
| --- | --- | --- | --- |
| Aircraft selection | Original Quick Select | L1 | Left trigger |
| Aircraft selection | Weapon Filter | R1 | Right trigger |
| Hangar | Edit SP1 | L2 | Left bumper |
| Hangar | Edit SP2 | R2 | Right bumper |
| Flight | Toggle Boresight | L3 | L3 |

With the default keyboard bindings, **1** and **3** open the two weapon slots and **Right Shift** cycles weapons in flight.

## Choose a loadout

Each of the 53 aircraft has four special weapon choices. Blaze starts with the first weapon in SP1 and an empty SP2. Selections are remembered per aircraft for the current session.

### Find an aircraft by weapon

Open **Weapon Filter** during aircraft selection. The left column selects SP1 and the right column selects SP2. The center grid lists available aircraft that match both filters. The row below shows the highlighted aircraft and its weapons.

| Control | Action |
| --- | --- |
| Left stick up / down | Change SP1 |
| Right stick up / down | Change SP2. Choose **NONE** to use only SP1 |
| D-pad | Move through matching aircraft |
| Cross | Confirm the aircraft and equip the filtered weapons for Blaze |
| R1 again | Return to the highlighted aircraft without confirming or changing its weapons |
| Triangle | Cancel |

For example, select **XLAA** on the left and **FAEB** on the right. If available, choose the **Su-37** and press Cross. Selecting **NONE** for SP2 clears the second slot on confirmation. Other pilots use their original weapon.

### Edit one slot

Open **SP1** or **SP2** in the hangar. Use the D-pad or left stick to move left and right. Press **Cross** to equip, **Square** to clear the slot, or **Triangle** to cancel. The same weapon cannot occupy both slots.

A single weapon gets its full configured ammunition. With two weapons, each gets half its configured amount, rounded up. For example, the Su-37 carries 14 XLAA alone or 7 XLAA and 7 FAEB together.

### Read the weapon preview

The silhouettes below the preview match the weapon icons on the flight HUD. They show neither remaining ammunition nor the number of shots guaranteed by one trigger press.

| Statistic | Meaning |
| --- | --- |
| DAMAGE | Raw damage per application before target defenses. A burst, cluster or sustained beam can hit more than once. |
| RANGE | Nominal lock distance in meters or feet, following the game's unit setting. Zero means no automatic lock. |
| TURN RATE | Nominal steering limit in degrees per second on the primary correction axis. |
| TRACKING | Angular tracking limit in degrees. Guidance requirements such as SAAM illumination still apply. |
| RELOAD | Base reload time in seconds. Launcher availability and firing sequences can affect the next shot. |

Values come from the original US game data. External balance changes are not reflected. ECMP displays dashes because it is defensive equipment.

## In flight

Tap **Select** to cycle through standard missiles, SP1 and SP2. The extended HUD shows the equipped specials and their ammunition. Each slot keeps its own ammo and reload state.

In either slot, the selected weapon determines how many stations can be ready. The mod skips extra launch points and reuses available positions when the aircraft has too few. For example, the Su-47 has one BDSP ready at a time, while the Tornado GR.1 can have two LASMs ready. For a four-missile salvo, wait for four distinct locks, enough ammunition and a full reload. The mod also loads missing projectile models for both slots from your local disc image.

Click **L3** to toggle **Boresight**. Aim the circle at the target you want to select. The **health bar** follows the selected target. When a damage estimate is available, a red marker indicates the predicted health remaining after a hit.

## Preferences

Pause the game, open **IN-GAME OPTIONS** and move down past **HUD**. Use Left or Right to change a setting, or Cross to advance. Preferences persist between sessions.

| Setting | Choices |
| --- | --- |
| BORESIGHT MODE | **STANDARD** closes the circle after a confirmed selection. **PERSISTENT** keeps it active. |
| HEALTH BAR | **ON GREEN** (default), **ON BLUE** or **OFF** |

## Customize the mod

Close the game before editing files inside `mods/razgriz_reborn`. Restart to apply changes.

- In `config/weapons.lua`, keep four distinct weapon codes per aircraft, each followed by an ammo count from 1 to 99. The first entry sets the default SP1 weapon.
- In the `[config]` section of `mod.toml`, set `weapon_filter = "0"` to restore Quick Select on both buttons.
- The title screen reads `title_version` from the same section. Set it to an empty string to hide the label.
