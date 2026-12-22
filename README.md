# AirRideFX 0.3.3

AirRideFX adds valve sounds, compressor refill audio and keyboard shortcuts to [VI-Stance](https://github.com/embrayage/VI-Stance) Airfit presets. It follows the suspension movement of the car selected by VI-Stance. Sounds are synthesized. No game files, save data or personal keybinding profiles are included. I wanted this to reflect the aftermarket car scene and adding some immersion to modified cars on air suspension. The VI-Stance mod can adjust any car's ride height so this mod will work accordingly.

## Install on Windows

1. Install [VI-Stance v0.8.7-alpha.1](https://github.com/embrayage/VI-Stance/releases/tag/v0.8.7-alpha.1) with VISE and the Luau plugin. Check that F6 works while seated in a car.
2. Exit the game. Back up `bin/plugins/vi-stance/ui/vi_stance.luau` outside the game directory.
3. Download this repository with **Code → Download ZIP** and extract it. Merge just the **plugins** and **scripts** folders into the same runner directory as VI-Stance, usually `bin`. Replace the UI template. Keep the existing VI-Stance plugin and HUD files.
4. Launch the game. In **F6 → Airfit**, scroll below **Duration +** and look for **AIRRIDEFX 0.3.3**. Select **Normal**, **After rise** and **Rise + pump** to preview the audio.

## Set up a car

Set your driving height and click **Save Preset 2**. Lower both axles to the parked position and click **Save Preset 1**. Optionally save a third height in **Preset 3**. Save each slot explicitly. To change height alone, keep camber and track the same between slots.

For automatic operation select **Moving 2**, **Stopped 2**, **Parked 1** and check **Automatic stop / moving / parked**. This keeps the car raised at red lights and lowers it when the engine shuts off. Try **All four** with a three-second duration. Configure each car separately.

| With F6 closed | Effect |
| --- | --- |
| Tap Left Alt | Toggle between parked and driving heights |
| Tap Right Alt under 180 ms | Apply Preset 3 |
| Tap Left Alt after Preset 3 | Return to driving height if different |
| Hold Right Alt | Operate a compatible convertible roof with the TrueKeys setup below |

Wait for the transition to finish before tapping again. The shortcuts check for a vehicle, saved slots and Airfit mode. They work even when F6 lists the slots as unbound. AltGr layouts that send Ctrl+Alt may suppress the shortcut.

## TrueKeys compatibility

Back up your active `truekeys.ini`. If Right Alt controls the roof, comment out `RAlt = VEH_ROOF` under `[native]` and add `RAlt = hold:VEH_ROOF` under the existing `[car : vehicle]` section. This assumes `hold_ms = 220`. Disable any old Left Alt macro that opens the vehicle menu. Leave unrelated controls intact.

## Sound and troubleshooting

- **After rise** plays the rise and pump in a single WAV with a 0.45-second gap. Timing follows the closest clip length. The pump can play early if the transition stalls. Another sound can interrupt the clip.
- **After drop** starts a separate pump effect after a completed drop of at least 8 mm, with a 10-second cooldown. **Quiet** reduces volume by 6 dB.
- If the preview works but the suspension is silent, try **Apply 1** and **Apply 2** with distinct heights. Manual slider edits, native vehicle menu actions, bikes and Static mode do not trigger automatic audio.
- Sound preferences use a separate helper script. If controls freeze after a 0.3.0 upgrade, exit the game and move only `bin/scripts/.data/vi_stance.json` to a backup location. Preserve the profiles and airlift folders.
- To uninstall, exit the game, restore your original VI-Stance UI template and TrueKeys backup, and remove only `scripts/airridefx_prefs.luau` and `scripts/airridefx/`. Check UI compatibility before updating VI-Stance.

## Development

The repository includes all 146 ready-to-play WAVs. Run `python tools/check.py` with Python 3.10+ to validate the installation files. To regenerate the audio in a separate directory, install NumPy and SciPy and run `python tools/generate_sounds.py generated`. The reference build used NumPy 2.3.5 and SciPy 1.17.0.

The key handling and transition logic have been tested with simulated inputs. Live testing in LMB is still needed, particularly for the roof shortcut and audio timing. This project is an independent add-on. The modified UI is based on VI-Stance by embrayage and contributors. See the [upstream MIT license](LICENSE-VI-Stance.txt).
