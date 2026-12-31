"""Validate the AirRideFX 0.4.3 install tree with the Python standard library."""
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
module = (root / "scripts/lib/airridefx.luau").read_bytes()
lengths = [int(x) for x in re.findall(rb"\d+", module.split(b"lengths = {")[1].split(b"}")[0])]
assert len(set(lengths)) == len(lengths) == 24


def pcm(name, ms):
    with wave.open(str(audio / (name + ".wav")), "rb") as w:
        assert w.getparams()[:4] == (1, 2, 32000, ms * 32), name
        samples = w.readframes(w.getnframes())
        assert len(samples) == ms * 64 and any(samples), name
        return samples


for prefix in ("", "soft_"):
    for take in range(1, 4):
        pcm(f"{prefix}trimup_{take}", 119)
        pcm(f"{prefix}trimdown_{take}", 137)
    pump = pcm(prefix + "compressor", 6400)
    for ms in lengths:
        pcm(f"{prefix}down_{ms}", ms)
        rise = pcm(f"{prefix}up_{ms}", ms)
        refill = pcm(f"{prefix}fill_{ms}", ms + 6850)
        assert refill == rise + bytes(450 * 64) + pump, ms
    for offset in range(200, 6400, 200):
        clip = pcm(f"{prefix}pump_{offset}", 6400 - offset)
        assert clip[:2] == bytes(2)
        assert clip[384:] == pump[offset*64+384:], offset

with wave.open(str(audio / "silence.wav"), "rb") as w:
    assert w.getparams()[:4] == (1, 2, 32000, 1024)
    assert w.readframes(1024) == bytes(2048)
assert len(list(audio.glob("*.wav"))) == 221
alternative = (root / "Optional Single Click/vi_stance.luau").read_bytes()
for template in (ui, alternative):
    assert len(template) <= 65536 and b"AIRRIDEFX  0.4.3 " in template
    for tag in (b"@STANCE_SESSION@", b"@STANCE_ADDRESS@"):
        assert template.count(tag) == 1
assert ui.replace(b"local saveGuard=true", b"local saveGuard=false") == alternative
print("Checked both templates, preferences and 221 WAV files.")
