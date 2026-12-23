# AirRideFX 0.4.2

AirRideFX adds valve sounds, compressor refill audio and keyboard shortcuts to [VI-Stance](https://github.com/embrayage/VI-Stance) Airfit presets. It follows the suspension movement of the car selected by VI-Stance. Sounds are synthesized. No game files, save data or personal keybinding profiles are included. I wanted this to reflect the aftermarket car scene and adding some immersion to modified cars on air suspension. The VI-Stance mod can adjust any car's ride height so this mod will work accordingly.

## Install on Windows

[Download the full AirRideFX v0.4.2 ZIP](https://github.com/Ojeiii/AirRideFX/releases/download/v0.4.2/AirRideFX-v0.4.2.zip). Upgrading from an older version requires both folders below. Keep a separate backup of your VI-Stance `profiles` and `airlift` folders.

1. Install [VI-Stance v0.8.7-alpha.1](https://github.com/embrayage/VI-Stance/releases/tag/v0.8.7-alpha.1) with VISE and the Luau plugin. Check that F6 works while seated in a car.
2. Exit the game. Back up `bin/plugins/vi-stance/ui/vi_stance.luau` outside the game directory.
3. Extract the AirRideFX ZIP. Merge just the **plugins** and **scripts** folders into the same runner directory as VI-Stance, usually `bin`. Replace the UI template. Keep the existing VI-Stance plugin and HUD files.
4. Launch the game. In **F6 → Airfit**, scroll below **Duration +** and look for **AIRRIDEFX 0.4.2**. Select **Normal**, **After rise** and **Rise + pump** to preview the audio.

## Menu audio and Save Guard

Open the map or hold the weapon wheel during a refill. Close both menus to hear the rest. Only the audio pauses. The suspension can keep moving. The compressor resumes at the nearest 0.2-second offset and the valve uses the nearest remaining clip length. Changing cars cancels the interrupted sound.

The wheel check uses the game action, Tab or controller LB held for 120 ms. Other uses of the same buttons can also pause playback. The map check uses the pause flag, overlay and game timer. If the runner suspends both game ticks and HUD callbacks, the script cannot silence the active WAV. Check **F6 → Airfit** for the last detected pause. Legacy playback and previews use a silent WAV that may interrupt other audio on the shared Windows sound channel.

**Save Guard** is enabled in F6. Wait for the suspension and pending edits to finish. Empty slots save immediately. For an occupied slot, check the displayed heights and press **Confirm** on the same slot after half a second and within five seconds. Changing the car or stance cancels the prompt. To restore single-click saves, copy `Optional Single Click/vi_stance.luau` over `bin/plugins/vi-stance/ui/vi_stance.luau`. Both variants support menu audio. Backups are separate.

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

## 3D audio

On Windows with [VISE Luau 0.5.0 or newer](https://github.com/letilav0/VISE/releases), AirRideFX automatically uses the final rendered camera as the listener. The valve and compressor follow the selected car through a turn, a camera cut or a short walk away after parking. A nearby car can still be heard off screen. The sound pans with the camera and softens behind you. Distance attenuation starts at 4 m and reaches silence at 32 m. Walls and closed windows have no separate occlusion effect.

- **Check it** by applying Preset 1, then Preset 2 with **After rise** selected. Orbit the camera or walk away during the refill. The F6 test buttons intentionally play centered samples to check your sound files. Use an actual preset for the 3D test.
- **3D: camera listener** means spatial playback is available. **3D: following vehicle** appears while a clip is active. The effect follows only the vehicle tracked by VI-Stance. If the car disappears, the selection changes or camera data is lost, playback stops. A failed 3D start never switches to full-volume global audio.
- **Distance only** means the spatial API is unavailable. On older VISE builds, each clip starts at your selected level up to 8 m, uses the quiet recording beyond 8 m and is skipped at 20 m or farther. The volume and direction cannot change mid-clip in this mode.

## Sound and troubleshooting

- **After rise** plays the rise and pump in a single WAV with a 0.45-second gap. Timing follows the closest clip length. The pump can play early if the transition stalls. Another sound can interrupt the clip.
- **After drop** starts a separate pump effect after a completed drop of at least 8 mm, with a 10-second cooldown. **Quiet** reduces volume by 6 dB.
- If the preview works but the suspension is silent, try **Apply 1** and **Apply 2** with distinct heights. Manual slider edits, native vehicle menu actions, bikes and Static mode do not trigger automatic audio.
- Sound preferences use a separate helper script. If controls freeze after a 0.3.0 upgrade, exit the game and move only `bin/scripts/.data/vi_stance.json` to a backup location. Preserve the profiles and airlift folders.
- To uninstall, exit the game, restore your original VI-Stance UI template and TrueKeys backup, and remove only `scripts/airridefx_prefs.luau` and `scripts/airridefx/`. Check UI compatibility before updating VI-Stance.

## Development

The repository includes all 209 ready-to-play WAVs. Run `python tools/check.py` with Python 3.10+ to validate the installation files. Run `lua tools/test_spatial.lua` with Lua 5.3+ to simulate vehicle and camera motion, interruptions and compatibility playback. Run `lua tools/test_menu_pause.lua` for the menu and resume tests. To regenerate the audio in a separate directory, install NumPy and SciPy and run `python tools/generate_sounds.py generated`. The reference build used NumPy 2.3.5 and SciPy 1.17.0.

The key handling, spatial tracking and transition logic have been tested with simulated inputs. Live testing in LMB is still needed, particularly for the roof shortcut and audio timing. This project is an independent add-on. The modified UI is based on VI-Stance by embrayage and contributors. See the [upstream MIT license](LICENSE-VI-Stance.txt).
