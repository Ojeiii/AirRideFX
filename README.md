# AirRideFX 0.4.3 for VI-Stance Apex

[Download AirRideFX-v0.4.3.zip](https://github.com/Ojeiii/AirRideFX/releases/download/v0.4.3/AirRideFX-v0.4.3.zip)

**Keyboard navigation** If the F6 pointer stays still, open F6 and tap Up twice to select the tabs. Use Left and Right to switch tabs. From Stance, tap Right twice for Suspension, then Down three times and Enter for AirRideFX. A stationary cursor has been reported on a native setup. The cause is unconfirmed.

## Install or upgrade

1. Start with a working [VI-Stance v0.8.9-alpha.1](https://github.com/embrayage/VI-Stance/releases/tag/v0.8.9-alpha.1) installation with VISE and Luau. Check that F6 opens the Apex panel. This add-on needs the matching HUD and font files.
2. Close the game. Back up `plugins/vi-stance/ui/vi_stance.luau` and your VI-Stance `profiles` and `airlift` folders outside the game directory.
3. Find your active runner directory. It contains the working `plugins/vi-stance.asi` and the `scripts` folder. If you run native mode from a separate `native` folder, use that installation.
4. Merge **plugins** and **scripts** from this ZIP into that directory. Allow matching files to be replaced. Keep your existing folders and all other files. Leave the optional folder out. No previous AirRideFX version is required.
5. Check **F6 → Suspension → AirRideFX** for **0.4.3**. Choose **Normal** and click **Step up** and **Step down**. Use **< Back** to return to suspension controls.

The add-on supplies a modified Apex template, `scripts/lib/airridefx.luau`, a preferences helper and 221 WAV files. It includes no ASI, profiles, preset data or keybinding files. VI-Stance regenerates `scripts/vi_stance.luau` on startup. Always install the template under plugins.

## Height adjustment sounds

In a car with Airfit enabled, use **F6 → Stance** to pick either axle. Tap + or − on Ride height or drag its slider. A softer intake plays when raising and a brighter exhaust plays when lowering. Resetting a height also plays the corresponding sound if the value changes. The optional phone app can use the same height commands.

VI-Stance reports 5 mm height steps and has no pressure reading. Each confirmed adjustment triggers a short valve pulse. Fast slider updates combine at a maximum of one pulse every 75 ms. Three variants per direction reduce repetition. Manual pulses do not request a refill. The long preset sounds and pump timing are separate. Spatial playback allows a short pulse over a running compressor. On older single-channel audio, a running clip takes priority.

**Height adjustment sounds** in AirRideFX switches manual sounds on or off independently. The two preview buttons remain available with the switch off. Sound level **Off** mutes all effects. A menu interrupts short pulses without replaying old adjustments. If the audio module is missing, the rest of Apex remains usable. Check that scripts/lib/airridefx.luau was copied and restart.

## Menu audio and Save Guard

Open the map or hold the weapon wheel during a refill. Close both menus to hear the rest. Only the audio pauses. The suspension can keep moving. The compressor resumes at the nearest 0.2-second offset and the valve uses the nearest remaining clip length. Changing cars cancels the interrupted sound.

The wheel check uses the game action, Tab or controller LB held for 120 ms. Other uses of the same buttons can also pause playback. The map check uses the pause flag, overlay and game timer. If the runner suspends both game ticks and HUD callbacks, the script cannot silence the active WAV. Check **F6 → Suspension → AirRideFX** for the last detected pause. Legacy playback and previews use a silent WAV that may interrupt other audio on the shared Windows sound channel.

**Save Guard** is enabled in F6. Wait for the suspension and pending edits to finish. Empty slots save immediately. For an occupied slot, check the displayed heights and press **Confirm** on the same slot after half a second and within five seconds. Changing the car or stance cancels the prompt. To restore single-click saves, copy `Optional Single Click/vi_stance.luau` over `plugins/vi-stance/ui/vi_stance.luau`. Both variants support menu audio. Backups are separate.

## Set up a car

Set your driving height and click **Presets → Save** in slot 2. Lower both axles to the parked position and click **Save** in slot 1. Optionally save a third height in **Preset 3**. Save each slot explicitly. To change height alone, keep camber and track the same between slots.

For automatic operation select **Moving 2**, **Stopped 2**, **Parked 1** and check **Automatic presets** under **Suspension**. This keeps the car raised at red lights and lowers it when the engine shuts off. Try **All four** with a three-second duration. Configure each car separately.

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
- If the preview works but the suspension is silent, try **Apply** on slots 1 and 2 with distinct heights. Unrelated wheel edits, bikes and Static mode do not trigger automatic audio.
- Sound preferences use a separate helper script. If controls freeze after a 0.3.0 upgrade, exit the game and move only `bin/scripts/.data/vi_stance.json` to a backup location. Preserve the profiles and airlift folders.
- To uninstall, exit the game, restore your original VI-Stance UI template and TrueKeys backup, and remove only `scripts/airridefx_prefs.luau`, `scripts/lib/airridefx.luau` and `scripts/airridefx/`. Check UI compatibility before updating VI-Stance.

## Compatibility

Tested with simulated Apex inputs, camera motion, menu pauses and saved preferences. Live in-game audio, timing and performance remain unverified. All sounds are synthesized. The modified Apex template is based on VI-Stance by embrayage and contributors. See LICENSE-VI-Stance.txt.
