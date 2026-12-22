"""Validate the AirRideFX 0.4.0 install tree with the Python standard library."""
from pathlib import Path
import re
import wave

root = Path(__file__).resolve().parents[1]
audio = root / "scripts/airridefx"
ui = (root / "plugins/vi-stance/ui/vi_stance.luau").read_bytes()
assert len(ui) <= 65536
for tag in (b"@STANCE_SESSION@", b"@STANCE_ADDRESS@"):
    assert ui.count(tag) == 1, tag
assert (root / "scripts/airridefx_prefs.luau").is_file()
lengths = [int(x) for x in re.findall(rb"\d+", ui.split(b"lengths = {")[1].split(b"}")[0])]
assert len(set(lengths)) == len(lengths) == 24


def pcm(name, ms):
    with wave.open(str(audio / (name + ".wav")), "rb") as w:
        assert w.getparams()[:4] == (1, 2, 32000, ms * 32), name
        samples = w.readframes(w.getnframes())
        assert len(samples) == ms * 64 and any(samples), name
        return samples


for prefix in ("", "soft_"):
    pump = pcm(prefix + "compressor", 6400)
    for ms in lengths:
        pcm(f"{prefix}down_{ms}", ms)
        rise = pcm(f"{prefix}up_{ms}", ms)
        refill = pcm(f"{prefix}fill_{ms}", ms + 6850)
        assert refill == rise + bytes(450 * 64) + pump, ms
print("Checked the UI template, preferences helper and 146 WAV files.")
