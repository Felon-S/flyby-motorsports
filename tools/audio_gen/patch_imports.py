"""Godot ilk import'undan sonra ses .import ayarlarini netlestirir.

- Muzik OGG: dongu parcalarinda loop=true, BPM/bar bilgisi; victory_sting loop=false.
- SFX WAV: compress/mode=0 (PCM 16-bit, kayipsiz), dongulu ambiyanslarda edit/loop_mode=2 (Forward).

Kullanim: Godot ile bir kez `--import` calistirdiktan sonra `python tools/audio_gen/patch_imports.py`,
ardindan degisen .import ayarlari icin Godot'u tekrar import ettirin.
"""
from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MUSIC_DIR = ROOT / "assets" / "audio" / "music"
SFX_DIR = ROOT / "assets" / "audio" / "sfx"

MUSIC = {
    "menu_theme": {"loop": "true", "loop_offset": "0", "bpm": "92", "beat_count": "96", "bar_beats": "4"},
    "race_theme": {"loop": "true", "loop_offset": "0", "bpm": "128", "beat_count": "128", "bar_beats": "4"},
    "time_attack_theme": {"loop": "true", "loop_offset": "0", "bpm": "140", "beat_count": "96", "bar_beats": "4"},
    "victory_sting": {"loop": "false", "loop_offset": "0", "bpm": "126", "beat_count": "24", "bar_beats": "4"},
}
WAV_LOOPS = {"ers_loop", "rain_loop", "wind_speed_loop"}


def set_param(text: str, key: str, value: str) -> str:
    pattern = re.compile(rf"^{re.escape(key)}=.*$", re.M)
    if pattern.search(text):
        return pattern.sub(f"{key}={value}", text, count=1)
    return text.rstrip("\n") + f"\n{key}={value}\n"


def main() -> int:
    changed = 0
    for name, params in MUSIC.items():
        p = MUSIC_DIR / f"{name}.ogg.import"
        if not p.exists():
            print("EKSIK .import:", p)
            continue
        text = p.read_text(encoding="utf-8")
        for k, v in params.items():
            text = set_param(text, k, v)
        p.write_text(text, encoding="utf-8")
        changed += 1
    for wav in sorted(SFX_DIR.glob("*.wav")):
        p = wav.with_suffix(".wav.import")
        if not p.exists():
            print("EKSIK .import:", p)
            continue
        text = p.read_text(encoding="utf-8")
        text = set_param(text, "compress/mode", "0")
        if wav.stem in WAV_LOOPS:
            text = set_param(text, "edit/loop_mode", "2")
            text = set_param(text, "edit/loop_begin", "0")
            text = set_param(text, "edit/loop_end", "-1")
        p.write_text(text, encoding="utf-8")
        changed += 1
    print(f"{changed} .import dosyasi guncellendi.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
