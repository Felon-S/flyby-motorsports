"""Flyby Motorsports -- ses dosyalari teknik olcum ve rapor tablosu.

Kullanim: python tools/audio_gen/analyze_audio.py

Her dosya icin: sure, dosya boyutu, ornekleme hizi, kanal, tepe dBFS, RMS dBFS,
crest faktoru, DC kaymasi, kirpilan ornek sayisi, dongu siniri sicramasi
(|x[0]-x[-1]|), komsu ornek en buyuk farki ve sinir/maks orani.
OGG dosyalari ffmpeg ile cozulup olculur (kaynak WAV degil, gercek teslim dosyasi).
"""
from __future__ import annotations

import json
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np
from scipy import signal

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MUSIC_DIR = ROOT / "assets" / "audio" / "music"
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
OUT_JSON = HERE / "audio_metrics.json"
OUT_MD = HERE / "audio_metrics.md"

LOOPS = {"menu_theme", "race_theme", "time_attack_theme", "ers_loop", "rain_loop", "wind_speed_loop"}
MUSIC = {"menu_theme", "race_theme", "time_attack_theme", "victory_sting"}


def _ffmpeg() -> str:
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()


def read_wav(path: Path) -> tuple[np.ndarray, int]:
    with wave.open(str(path), "rb") as w:
        ch = w.getnchannels()
        sr = w.getframerate()
        raw = w.readframes(w.getnframes())
    x = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    if ch > 1:
        x = x.reshape(-1, ch)
    return x, sr


def decode_ogg(path: Path, sr: int = 44100, ch: int = 2) -> np.ndarray:
    cmd = [_ffmpeg(), "-v", "error", "-i", str(path), "-f", "f32le", "-acodec", "pcm_f32le", "-ar", str(sr), "-ac", str(ch), "-"]
    raw = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(np.float64).reshape(-1, ch)


def db(x: float) -> float:
    return float(20.0 * np.log10(max(float(x), 1e-12)))


def analyze(path: Path, name: str, kind: str) -> dict:
    is_ogg = path.suffix.lower() == ".ogg"
    if is_ogg:
        x = decode_ogg(path)
        sr, ch = 44100, 2
        src_channels = 2
        src_rate = 44100
    else:
        x, sr = read_wav(path)
        if x.ndim == 1:
            x = x[:, None]
        ch = x.shape[1]
        src_channels, src_rate = ch, sr
    n = x.shape[0]
    dur = n / sr
    peak = float(np.max(np.abs(x)))
    rms = float(np.sqrt(np.mean(x ** 2)))
    mono = x.mean(axis=1) if x.ndim == 2 else x
    dc = float(np.max(np.abs(np.mean(x, axis=0))))
    clipped = int(np.sum(np.abs(x) >= (0.9999 if is_ogg else 0.999969)))
    # ornekten ornege farklar (kanal bazinda en buyuk)
    diffs = np.abs(np.diff(x, axis=0))
    max_delta = float(np.max(diffs))
    p999_delta = float(np.percentile(diffs, 99.9))
    # dongu siniri: son ornekten ilk ornege atlama
    wrap_delta = np.abs(x[0] - x[-1])
    jump = float(np.max(wrap_delta))
    jump_ratio = jump / max(max_delta, 1e-12)
    jump_vs_p999 = jump / max(p999_delta, 1e-12)
    start_abs = float(np.max(np.abs(x[0])))
    end_abs = float(np.max(np.abs(x[-1])))
    # stereo genislik: korelasyon ve yan/orta enerji orani
    if ch == 2:
        mid = 0.5 * (x[:, 0] + x[:, 1])
        side = 0.5 * (x[:, 0] - x[:, 1])
        side_ratio_db = db(np.sqrt(np.mean(side ** 2)) / max(np.sqrt(np.mean(mid ** 2)), 1e-12))
        corr = float(np.corrcoef(x[:, 0], x[:, 1])[0, 1])
    else:
        side_ratio_db, corr = -999.0, 1.0
    # RMS'in zaman icindeki degisimi (0.5 sn'lik pencereler, %10'luk dilimler)
    win = max(min(int(0.5 * sr), n), 1)
    nwin = max(n // win, 1)
    rms_windows = np.sqrt(np.mean((x[:nwin * win].reshape(nwin, win, ch) ** 2), axis=(1, 2)))
    rms_p10, rms_p90 = float(np.percentile(rms_windows, 10)), float(np.percentile(rms_windows, 90))
    silent_windows = int(np.sum(rms_windows < 10 ** (-60 / 20)))
    # muzik parcalarinda 4 bolumun RMS'i (dinamik seyir)
    quarters = []
    if kind == "music" and not is_ogg or kind == "music":
        q = n // 4
        for i in range(4):
            seg = x[i * q:(i + 1) * q]
            quarters.append(round(db(np.sqrt(np.mean(seg ** 2))), 2))
    # tepe noktasi zamani
    peak_time = float(np.argmax(np.max(np.abs(x), axis=1)) / sr)
    # spektral denge: bant enerjileri (toplam enerjiye gore dB)
    fs_, p_ = signal.welch(mono, fs=sr, nperseg=min(8192, n))
    tot_e = float(np.trapezoid(p_, fs_))
    bands_db = {}
    for lo, hi in ((20, 150), (150, 500), (500, 2000), (2000, 6000), (6000, 12000), (12000, 20000)):
        sel = (fs_ >= lo) & (fs_ < hi)
        if np.any(sel) and tot_e > 0:
            e = float(np.trapezoid(p_[sel], fs_[sel]))
            bands_db[f"{lo}-{hi}"] = round(10.0 * np.log10(max(e / tot_e, 1e-12)), 2)
        else:
            bands_db[f"{lo}-{hi}"] = -120.0
    return {
        "name": name, "file": path.name, "kind": kind, "format": path.suffix.lstrip(".").upper(),
        "loop": name in LOOPS, "file_bytes": path.stat().st_size, "sample_rate": src_rate,
        "channels": src_channels, "decoded_samples": int(n), "duration_s": round(dur, 4),
        "peak_dbfs": round(db(peak), 2), "rms_dbfs": round(db(rms), 2), "crest_db": round(db(peak) - db(rms), 2),
        "dc_offset": round(dc, 6), "clipped_samples": clipped,
        "boundary_jump_abs": round(jump, 6), "boundary_jump_dbfs": round(db(jump), 2),
        "boundary_jump_vs_max_delta": round(jump_ratio, 4), "boundary_jump_vs_p999_delta": round(jump_vs_p999, 3),
        "max_delta": round(max_delta, 5), "p999_delta": round(p999_delta, 5),
        "start_abs": round(start_abs, 6), "end_abs": round(end_abs, 6),
        "stereo_corr": round(corr, 3), "side_mid_db": round(side_ratio_db, 2),
        "rms_window_p10_dbfs": round(db(rms_p10), 2), "rms_window_p90_dbfs": round(db(rms_p90), 2),
        "silent_500ms_windows": silent_windows, "peak_time_s": round(peak_time, 3),
        "section_rms_dbfs_quarters": quarters,
        "band_energy_rel_db": bands_db,
        "mean_rms_left_right_db": round(db(np.sqrt(np.mean(x[:, 0] ** 2))) - db(np.sqrt(np.mean(x[:, 1] ** 2))), 3) if ch == 2 else 0.0,
    }


def main() -> int:
    rows = []
    for name in ("menu_theme", "race_theme", "time_attack_theme", "victory_sting"):
        p = MUSIC_DIR / f"{name}.ogg"
        if not p.exists():
            print(f"EKSIK: {p}", file=sys.stderr)
            return 1
        rows.append(analyze(p, name, "music"))
    for p in sorted(SFX_DIR.glob("*.wav")):
        rows.append(analyze(p, p.stem, "sfx"))
    OUT_JSON.write_text(json.dumps(rows, indent=2, ensure_ascii=False), encoding="utf-8")
    lines = [
        "| Dosya | Tur | Sure (s) | Boyut (KB) | Hz / kanal | Tepe (dBFS) | RMS (dBFS) | Crest (dB) | Sinir sicrama | Kirpilan | DC |",
        "|---|---|---:|---:|---|---:|---:|---:|---:|---:|---:|",
    ]
    for r in rows:
        jump = f"{r['boundary_jump_abs']:.5f} ({r['boundary_jump_vs_max_delta']:.2f}x max)"
        lines.append(
            f"| {r['file']} | {'muzik' if r['kind'] == 'music' else 'SFX'} | {r['duration_s']:.3f} | {r['file_bytes'] / 1024.0:.1f} | "
            f"{r['sample_rate']} / {r['channels']} | {r['peak_dbfs']:.2f} | {r['rms_dbfs']:.2f} | {r['crest_db']:.2f} | {jump} | {r['clipped_samples']} | {r['dc_offset']:.5f} |"
        )
    OUT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))
    print()
    for r in rows:
        if r["kind"] == "music":
            print(f"{r['name']}: 4 bolum RMS {r['section_rms_dbfs_quarters']} dBFS, stereo corr {r['stereo_corr']}, side/mid {r['side_mid_db']} dB, pencere RMS p10/p90 {r['rms_window_p10_dbfs']}/{r['rms_window_p90_dbfs']} dBFS, sessiz pencere {r['silent_500ms_windows']}, tepe zamani {r['peak_time_s']} s")
            print(f"    bant enerjisi (dB): {r['band_energy_rel_db']}  L/R={r['mean_rms_left_right_db']} dB  tepe={r['peak_dbfs']} dBFS  RMS={r['rms_dbfs']} dBFS")
        elif r["loop"]:
            print(f"{r['name']} (loop): sinir sicramasi {r['boundary_jump_abs']:.6f} = {r['boundary_jump_vs_max_delta']:.2f}x max komsu fark, p99.9 fark {r['p999_delta']:.5f}; pencere RMS p10/p90 {r['rms_window_p10_dbfs']}/{r['rms_window_p90_dbfs']} dBFS, stereo corr {r['stereo_corr']}, side/mid {r['side_mid_db']} dB")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
