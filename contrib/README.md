# VI-Stance contribution for AirRideFX 0.4.0

This archived upstream patch targets 0.4.0. Use the main installation folders for 0.4.3 with the Apex menu, height adjustment sounds and Save Guard.

The [patch](VI-Stance.patch) applies to [embrayage/VI-Stance at 50b951e](https://github.com/embrayage/VI-Stance/commit/50b951ea5c541d6d13ee7601ac35303c2abdd11f). It adds a companion module to the existing F6 template. The optional pack generates its own sounds so the upstream repository does not need a large binary diff. The standalone installation remains available in the parent directory of this repository.

## Apply to a fresh fork checkout

Keep the AirRideFX and VI-Stance checkouts side by side. Run these commands from the root of your VI-Stance checkout with a clean working tree.

```sh
git switch -c feature/airridefx
git apply --check ../AirRideFX/contrib/VI-Stance.patch
git apply --index ../AirRideFX/contrib/VI-Stance.patch
git diff --cached --stat
lua airridefx/test.lua
python airridefx/build.py
```

The test uses Lua 5.3 or newer. The builder uses Python with NumPy and SciPy. A successful build produces `dist/AirRideFX-0.4.0.zip`. Install the branch's base UI before testing the optional pack. Inspect the staged files before committing. Pushing this branch to a public fork will publish the changes.

## Suggested title

Add optional Airfit suspension sounds and preset shortcuts

## Suggested pull request description

This change lets players add spatial valve and compressor sounds to Airfit transitions. A separate Luau module handles playback and Alt shortcuts. Without that module, the standard UI stays silent and keeps its current shortcuts.

- Left Alt toggles saved slots 1 and 2. Right Alt taps apply slot 3. Both shortcuts wait for the F6 panel to close.
- The module requests existing Airfit actions through the UI queue. Preferences live in a separate script store.
- On VISE Luau 0.5.0+, sound follows the tracked car and the rendered camera. Older builds use distance at the start of each clip.
- An optional builder synthesizes all WAVs locally. The base release, vehicle profiles and C++ backend are unchanged.

### Verification

- Simulated preset changes, held keys, missing slots, blocked inputs and paired compressor playback.
- Tested the UI with the module loaded, absent and failing in a Lua compatibility harness.
- Generated the add-on ZIP, validated all 146 audio files and compared them with the standalone 0.3.3 sound set.

Live Windows testing remains open, especially for frame generation, TrueKeys roof controls and interrupted transitions.
