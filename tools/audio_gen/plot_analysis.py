"""Teknik dogrulama gorselleri: docs/screenshots/ses_*_analiz.png (dalga formu, RMS seyri, spektrogram)."""
from __future__ import annotations

import subprocess
import wave
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from scipy import signal

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MUSIC_DIR = ROOT / "assets" / "audio" / "music"
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
SHOTS = ROOT / "docs" / "screenshots"
SR = 44100


def decode_ogg(path: Path) -> np.ndarray:
    import imageio_ffmpeg
    raw = subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-v", "error", "-i", str(path), "-f", "f32le", "-acodec", "pcm_f32le", "-ar", "44100", "-ac", "2", "-"], stdout=subprocess.PIPE, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(np.float64).reshape(-1, 2)


def read_wav(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as w:
        ch, sr = w.getnchannels(), w.getframerate()
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768.0
    return x.reshape(-1, ch)


def plot_track(name: str, title: str) -> None:
    audio = decode_ogg(MUSIC_DIR / f"{name}.ogg")
    mono = audio.mean(axis=1)
    t = np.arange(len(mono)) / SR
    fig, axes = plt.subplots(3, 1, figsize=(14, 8.6), sharex=True, gridspec_kw={"height_ratios": [1.25, 1.0, 1.5]})
    fig.patch.set_facecolor("#0d1117")
    for ax in axes:
        ax.set_facecolor("#111826")
        ax.tick_params(colors="#c9d1d9", labelsize=9)
        for sp in ax.spines.values():
            sp.set_color("#30363d")
        ax.grid(True, color="#21262d", linewidth=0.6, alpha=0.8)
    # 1) dalga formu (min/max zarf, 1000 kova)
    nb = 1100
    edges = np.linspace(0, len(mono), nb + 1).astype(int)
    lo = np.array([mono[a:b].min() if b > a else 0 for a, b in zip(edges[:-1], edges[1:])])
    hi = np.array([mono[a:b].max() if b > a else 0 for a, b in zip(edges[:-1], edges[1:])])
    tc = 0.5 * (edges[:-1] + edges[1:]) / SR
    axes[0].fill_between(tc, lo, hi, color="#38bdf8", linewidth=0.0, alpha=0.9)
    axes[0].axhline(0.891, color="#f87171", linewidth=0.7, linestyle="--", label="tepe -1 dBFS (0.891)")
    axes[0].set_ylim(-1.0, 1.0)
    axes[0].set_ylabel("Genlik", color="#c9d1d9")
    axes[0].set_title(title, color="#f0f6fc", fontsize=13, loc="left", fontweight="bold")
    axes[0].legend(loc="upper right", fontsize=8, facecolor="#161b22", edgecolor="#30363d", labelcolor="#c9d1d9")
    # 2) kisa sureli RMS (0.4 s pencere, 0.1 s hop)
    win, hop = int(0.4 * SR), int(0.1 * SR)
    r = np.array([np.sqrt(np.mean(mono[i:i + win] ** 2)) for i in range(0, len(mono) - win, hop)])
    tr = (np.arange(len(r)) * hop + win / 2) / SR
    axes[1].plot(tr, 20 * np.log10(np.maximum(r, 1e-6)), color="#34d399", linewidth=1.4)
    axes[1].set_ylim(-42, -6)
    axes[1].set_ylabel("RMS (dBFS)", color="#c9d1d9")
    axes[1].axhline(20 * np.log10(np.sqrt(np.mean(mono ** 2))), color="#fbbf24", linestyle=":", linewidth=1.0, label="tum parca RMS")
    axes[1].legend(loc="lower right", fontsize=8, facecolor="#161b22", edgecolor="#30363d", labelcolor="#c9d1d9")
    # 3) spektrogram (log frekans ekseni icin mid kanali 0-12 kHz lineer, dB)
    f, tt, Sxx = signal.spectrogram(mono, fs=SR, nperseg=4096, noverlap=3072, window="hann", scaling="spectrum")
    Sdb = 10 * np.log10(np.maximum(Sxx, 1e-14))
    sel = f <= 12000
    vmax = np.percentile(Sdb[sel], 99.7)
    axes[2].pcolormesh(tt, f[sel], Sdb[sel], shading="auto", cmap="magma", vmin=vmax - 78, vmax=vmax, rasterized=True)
    axes[2].set_ylabel("Frekans (Hz)", color="#c9d1d9")
    axes[2].set_xlabel("Zaman (s)", color="#c9d1d9")
    axes[2].set_ylim(0, 12000)
    axes[2].grid(False)
    # bolum sinirlari (menu: 21.0, 41.7; yaris: 15, 30, 37.5, 45; zaman: 13.7, 27.4, 34.3)
    marks = {
        "menu_theme": [(32 * 60 / 92, "B"), (64 * 60 / 92, "C"), (96 * 60 / 92, "loop")],
        "race_theme": [(32 * 60 / 128, "B"), (64 * 60 / 128, "break"), (80 * 60 / 128, "drop"), (96 * 60 / 128, "C"), (32 * 60 / 128 * 4, "loop")],
        "time_attack_theme": [(32 * 60 / 140, "B"), (64 * 60 / 140, "break"), (80 * 60 / 140, "drop"), (96 * 60 / 140, "loop")],
    }.get(name, [])
    for ax in axes:
        for x, lab in marks:
            ax.axvline(x, color="#a78bfa", linewidth=0.8, linestyle="--", alpha=0.7)
            if ax is axes[0]:
                ax.text(x + 0.35, 0.80, lab, color="#c4b5fd", fontsize=8)
    axes[2].set_xlim(0, t[-1])
    fig.tight_layout()
    out = SHOTS / "ses_analiz" / f"ses_{name}_analiz.png"
    fig.savefig(out, dpi=118, facecolor=fig.get_facecolor())
    plt.close(fig)
    print("yazildi:", out.relative_to(ROOT))


def plot_sfx_overview() -> None:
    names = ["ui_click", "ui_hover", "ui_confirm", "ui_back", "countdown_beep", "countdown_go", "lap_complete", "new_record",
             "boost_start", "penalty", "medal_gold", "medal_silver", "medal_bronze", "ers_loop", "rain_loop", "wind_speed_loop"]
    fig, axes = plt.subplots(4, 4, figsize=(15, 8.2))
    fig.patch.set_facecolor("#0d1117")
    for ax, name in zip(axes.flat, names):
        x = read_wav(SFX_DIR / f"{name}.wav")
        m = x.mean(axis=1)
        t = np.arange(len(m)) / SR
        ax.set_facecolor("#111826")
        ax.plot(t, m, color="#38bdf8", linewidth=0.5)
        ax.tick_params(colors="#c9d1d9", labelsize=7)
        for sp in ax.spines.values():
            sp.set_color("#30363d")
        ax.set_title(f"{name}  ({len(m) / SR * 1000:.0f} ms, tepe {20*np.log10(np.max(np.abs(x))):.1f} dBFS)", color="#f0f6fc", fontsize=9.5, loc="left")
        ax.set_ylim(-1, 1)
        ax.grid(True, color="#21262d", linewidth=0.5, alpha=0.7)
        ax.set_yticks([-0.5, 0, 0.5])
    fig.suptitle("Flyby Motorsports â€” Ozgun SFX ve ambiyans dalga formlari (16-bit / 44.1 kHz WAV)", color="#f0f6fc", fontsize=13, fontweight="bold", x=0.012, ha="left")
    fig.tight_layout(rect=(0, 0, 1, 0.965))
    out = SHOTS / "ses_analiz" / "ses_sfx_genel_bakis.png"
    fig.savefig(out, dpi=115, facecolor=fig.get_facecolor())
    plt.close(fig)
    print("yazildi:", out.relative_to(ROOT))


def main() -> None:
    SHOTS.mkdir(parents=True, exist_ok=True)
    plot_track("menu_theme", "menu_theme â€” 'Midnight Grid' (D minor, 92 BPM, 24 bar loop)")
    plot_track("race_theme", "race_theme â€” 'Full Throttle Grid' (E minor, 128 BPM, 32 bar loop)")
    plot_track("time_attack_theme", "time_attack_theme â€” 'Clockwork Apex' (C minor, 140 BPM, 24 bar loop)")
    plot_track("victory_sting", "victory_sting â€” 'Chequered Flag' (D major fanfar, tek atimlik)")
    plot_sfx_overview()


if __name__ == "__main__":
    main()

