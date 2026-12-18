"""Flyby Motorsports -- Tur 3 ses/muzik sentez cekirdegi.

Tum sesler bu depodaki kodla, numpy/scipy ile sifirdan sentezlenir; hicbir
harici ornek, kayit veya hazir loop kullanilmaz. Uretilen dosyalar projeye
ozgundur ve CC0 (kamu mali) olarak yayimlanir.

Gereksinimler: Python 3.10+, numpy, scipy, imageio-ffmpeg (OGG Vorbis kodlama).
"""
from __future__ import annotations

import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy import signal

SR = 44100
ROOT = Path(__file__).resolve().parents[2]
MUSIC_DIR = ROOT / "assets" / "audio" / "music"
SFX_DIR = ROOT / "assets" / "audio" / "sfx"

# ---------------------------------------------------------------------------
# Temel yardimcilar
# ---------------------------------------------------------------------------


def db_to_lin(db: float) -> float:
    return float(10.0 ** (db / 20.0))


def lin_to_db(x: float) -> float:
    return float(20.0 * np.log10(max(float(x), 1e-12)))


_NOTE_BASE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def note_to_midi(name: str) -> int:
    letter = name[0].upper()
    rest = name[1:]
    acc = 0
    if rest.startswith("#"):
        acc = 1
        rest = rest[1:]
    elif rest.startswith("b"):
        acc = -1
        rest = rest[1:]
    return 12 * (int(rest) + 1) + _NOTE_BASE[letter] + acc


def midi_to_hz(midi: float) -> float:
    return float(440.0 * 2.0 ** ((float(midi) - 69.0) / 12.0))


def nf(name: str) -> float:
    return midi_to_hz(note_to_midi(name))


def sec(s: float) -> int:
    return int(round(s * SR))


def _phase_dt(freq, n: int, sr: int = SR, phase0: float = 0.0):
    if np.isscalar(freq):
        f = float(freq)
        ph = phase0 + f * np.arange(n, dtype=np.float64) / sr
        dt = f / sr
    else:
        f = np.asarray(freq, dtype=np.float64)
        ph = phase0 + (np.cumsum(f) - f[0]) / sr
        dt = f / sr
    return ph, dt


def _polyblep(t: np.ndarray, dt):
    y = np.zeros_like(t)
    d = np.broadcast_to(np.asarray(dt, dtype=np.float64), t.shape) if not np.isscalar(dt) else dt
    m = t < d
    if np.any(m):
        tt = t[m] / d[m] if not np.isscalar(d) else t[m] / d
        y[m] = tt + tt - tt * tt - 1.0
    m = t > 1.0 - d
    if np.any(m):
        tt = (t[m] - 1.0) / (d[m] if not np.isscalar(d) else d)
        y[m] = tt * tt + tt + tt + 1.0
    return y


def osc_sine(freq, n: int, phase0: float = 0.0, sr: int = SR) -> np.ndarray:
    ph, _ = _phase_dt(freq, n, sr, phase0)
    return np.sin(2.0 * np.pi * ph)


def osc_tri(freq, n: int, phase0: float = 0.0, sr: int = SR) -> np.ndarray:
    ph, _ = _phase_dt(freq, n, sr, phase0)
    t = ph % 1.0
    return 1.0 - 4.0 * np.abs(t - 0.5)


def osc_saw(freq, n: int, phase0: float = 0.0, sr: int = SR) -> np.ndarray:
    ph, dt = _phase_dt(freq, n, sr, phase0)
    t = ph % 1.0
    return 2.0 * t - 1.0 - _polyblep(t, dt)


def osc_square(freq, n: int, duty: float = 0.5, phase0: float = 0.0, sr: int = SR) -> np.ndarray:
    ph, dt = _phase_dt(freq, n, sr, phase0)
    t = ph % 1.0
    y = np.where(t < duty, 1.0, -1.0)
    y = y + _polyblep(t, dt) - _polyblep((t - duty) % 1.0, dt)
    return y


def noise(n: int, rng: np.random.Generator, stereo: bool = False):
    if stereo:
        return rng.standard_normal((n, 2))
    return rng.standard_normal(n)


# ---------------------------------------------------------------------------
# Filtreler
# ---------------------------------------------------------------------------


def _sos(kind: str, cutoff, order: int, sr: int = SR):
    nyq = sr / 2.0
    wn = np.asarray(cutoff, dtype=np.float64) / nyq if np.ndim(cutoff) else float(cutoff) / nyq
    wn = np.clip(wn, 1e-4, 0.999)
    return signal.butter(order, wn, btype=kind, output="sos")


def lp(x, cutoff, order: int = 2, sr: int = SR):
    return signal.sosfilt(_sos("lowpass", cutoff, order, sr), x, axis=0)


def hp(x, cutoff, order: int = 2, sr: int = SR):
    return signal.sosfilt(_sos("highpass", cutoff, order, sr), x, axis=0)


def bp(x, lo, hi, order: int = 2, sr: int = SR):
    return signal.sosfilt(_sos("bandpass", [lo, hi], order, sr), x, axis=0)


def circ_filter(x: np.ndarray, kind: str, cutoff: float, order: int = 2, sr: int = SR) -> np.ndarray:
    """Sifir-fazli, dairesel (FFT) filtre: dongu sinirinda sicrama uretmez."""
    L = x.shape[0]
    f = np.fft.rfftfreq(L, 1.0 / sr)
    _, h = signal.sosfreqz(_sos(kind, cutoff, order, sr), worN=f, fs=sr)
    H = np.abs(h)
    if x.ndim == 2:
        return np.fft.irfft(np.fft.rfft(x, axis=0) * H[:, None], n=L, axis=0)
    return np.fft.irfft(np.fft.rfft(x) * H, n=L)


# ---------------------------------------------------------------------------
# Zarflar
# ---------------------------------------------------------------------------


def adsr(gate: float, a: float = 0.01, d: float = 0.1, s: float = 0.7, r: float = 0.2, sr: int = SR) -> np.ndarray:
    """Yumusak ADSR; toplam uzunluk gate + r. Baslangic ve bitis sifirdir."""
    gate = max(gate, 1e-4)
    r = max(r, 1e-4)
    n = max(int(round((gate + r) * sr)), 4)
    t = np.arange(n, dtype=np.float64) / sr
    env = np.zeros(n)
    a = max(a, 1e-5)
    d = max(d, 1e-5)
    # gecikmeli (gate icinde) zarf
    att = np.clip(t / a, 0.0, 1.0)
    env_att = 0.5 - 0.5 * np.cos(np.pi * att)
    dec_u = np.clip((t - a) / d, 0.0, 1.0)
    env_dec = s + (1.0 - s) * (0.5 + 0.5 * np.cos(np.pi * dec_u))
    env = np.where(t < a, env_att, env_dec)
    # gate anindaki deger
    ig = min(int(round(gate * sr)), n - 1)
    vg = env[max(ig - 1, 0)]
    u = np.clip((t - gate) / r, 0.0, 1.0)
    rel = 1.0 - (0.5 - 0.5 * np.cos(np.pi * u))
    env = np.where(t >= gate, vg * rel, env)
    env[0] = 0.0
    env[-1] = 0.0
    return env


def exp_env(n: int, tau: float, attack: float = 0.0, sr: int = SR) -> np.ndarray:
    t = np.arange(n, dtype=np.float64) / sr
    env = np.exp(-t / max(tau, 1e-5))
    if attack > 0.0:
        env *= np.clip(t / attack, 0.0, 1.0) ** 2
    return env


def fade_edges(sig: np.ndarray, fade_in: float = 0.002, fade_out: float = 0.01, sr: int = SR) -> np.ndarray:
    y = sig.copy()
    ni = min(int(fade_in * sr), len(y) // 2)
    no = min(int(fade_out * sr), len(y) // 2)
    if ni > 1:
        ramp_in = 0.5 - 0.5 * np.cos(np.pi * np.arange(ni) / (ni - 1))
        if y.ndim == 2:
            y[:ni] *= ramp_in[:, None]
        else:
            y[:ni] *= ramp_in
    if no > 1:
        ramp = 0.5 + 0.5 * np.cos(np.pi * np.arange(no) / (no - 1))
        if y.ndim == 2:
            y[-no:] *= ramp[:, None]
        else:
            y[-no:] *= ramp
    return y


# ---------------------------------------------------------------------------
# Stereo / karistirma yardimcilari
# ---------------------------------------------------------------------------


def pan_gains(pan: float):
    th = (float(np.clip(pan, -1.0, 1.0)) + 1.0) * np.pi / 4.0
    return float(np.cos(th)), float(np.sin(th))


def to_stereo(sig: np.ndarray, pan: float = 0.0) -> np.ndarray:
    if sig.ndim == 2:
        return sig
    gl, gr = pan_gains(pan)
    return np.stack([sig * gl, sig * gr], axis=1)


def add_wrap(buf: np.ndarray, start: int, sig: np.ndarray, gain: float = 1.0, pan: float = 0.0) -> None:
    """Dongu tamponuna sarmali (wrap-around) ekleme; kuyruklar basa doner."""
    s = to_stereo(sig, pan) * gain
    L = buf.shape[0]
    n = s.shape[0]
    pos = int(start) % L
    off = 0
    while off < n:
        take = min(n - off, L - pos)
        buf[pos:pos + take] += s[off:off + take]
        off += take
        pos = 0


def add_at(buf: np.ndarray, start: int, sig: np.ndarray, gain: float = 1.0, pan: float = 0.0) -> None:
    """Sonlu (loop olmayan) tampona ekleme; tasan kisim kirpilir."""
    s = to_stereo(sig, pan) * gain
    n = len(buf)
    if start >= n or start + len(s) <= 0:
        return
    a = max(start, 0)
    b = min(start + len(s), n)
    buf[a:b] += s[a - start:b - start]


# ---------------------------------------------------------------------------
# Reverb / delay
# ---------------------------------------------------------------------------


def make_hall_ir(duration: float = 2.8, decay: float = 2.0, predelay: float = 0.018,
                 damp: float = 5600.0, seed: int = 11, build: float = 0.025) -> np.ndarray:
    """Sentetik stereo salon durtu yaniti (gurultuden, ustel sonum)."""
    rng = np.random.default_rng(seed)
    n = int(duration * SR)
    t = np.arange(n, dtype=np.float64) / SR
    x = rng.standard_normal((n, 2))
    x = lp(x, damp, 2)
    x = hp(x, 160.0, 2)
    x *= np.exp(-t * decay)[:, None]
    x *= np.minimum(1.0, t / max(build, 1e-4))[:, None]
    # yumusak kuyruk sonu
    tail = min(int(0.15 * SR), n // 4)
    x[-tail:] *= (0.5 + 0.5 * np.cos(np.pi * np.arange(tail) / max(tail - 1, 1)))[:, None]
    pre = int(predelay * SR)
    ir = np.zeros((pre + n, 2))
    ir[pre:] = x
    for c in range(2):
        ir[:, c] /= max(np.sqrt(np.sum(ir[:, c] ** 2)), 1e-9)
    return ir


def reverb_circular(send: np.ndarray, ir: np.ndarray) -> np.ndarray:
    L = send.shape[0]
    k = min(len(ir), L)
    irp = np.zeros((L, 2))
    irp[:k] = ir[:k]
    out = np.empty_like(send)
    for c in range(2):
        out[:, c] = np.fft.irfft(np.fft.rfft(send[:, c]) * np.fft.rfft(irp[:, c]), n=L)
    return out


def reverb_oneshot(send: np.ndarray, ir: np.ndarray) -> np.ndarray:
    out = np.empty_like(send)
    for c in range(2):
        out[:, c] = signal.fftconvolve(send[:, c], ir[:, c])[:len(send)]
    return out


def pingpong_circular(x: np.ndarray, delay: int, feedback: float = 0.42, taps: int = 5) -> np.ndarray:
    """Dairesel ping-pong delay (islak sinyal dondurur)."""
    L = x.shape[0]
    wet = np.zeros_like(x)
    for i in range(1, taps + 1):
        g = feedback ** (i - 1)
        sh = np.roll(x, (delay * i) % L, axis=0) * g
        if i % 2 == 1:
            sh = sh[:, ::-1]
        wet += sh
    return wet


def pingpong_oneshot(x: np.ndarray, delay: int, feedback: float = 0.42, taps: int = 5) -> np.ndarray:
    wet = np.zeros_like(x)
    for i in range(1, taps + 1):
        g = feedback ** (i - 1)
        d = delay * i
        if d >= len(x):
            break
        sh = x[:len(x) - d].copy() * g
        if i % 2 == 1:
            sh = sh[:, ::-1]
        wet[d:] += sh
    return wet


# ---------------------------------------------------------------------------
# Sentez kaliplari
# ---------------------------------------------------------------------------


def supersaw(freq: float, n: int, voices: int = 7, detune_cents: float = 16.0,
             spread: float = 0.85, rng: np.random.Generator | None = None) -> np.ndarray:
    """Genis, sicak supersaw: ustuste binmis, hafif akort kaymali testere dalgalari."""
    rng = rng or np.random.default_rng(1234)
    out = np.zeros((n, 2))
    offs = np.linspace(-1.0, 1.0, voices) if voices > 1 else np.array([0.0])
    for i, o in enumerate(offs):
        cents = o * detune_cents + rng.uniform(-1.5, 1.5)
        f = freq * 2.0 ** (cents / 1200.0)
        s = osc_saw(f, n, phase0=rng.random())
        pan = o * spread if voices > 1 else 0.0
        gl, gr = pan_gains(pan)
        out[:, 0] += s * gl
        out[:, 1] += s * gr
    out /= np.sqrt(max(voices, 1))
    return out


def fm_bell(freq: float, dur: float, ratio: float = 3.5, index: float = 3.0,
            decay: float = 0.35, index_decay: float = 0.08, attack: float = 0.003,
            rng: np.random.Generator | None = None) -> np.ndarray:
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    # modulator zarfı hizli soner -> parlak atak, yumusak kuyruk
    idx_env = index * np.exp(-t / max(index_decay, 1e-4))
    mod = np.sin(2.0 * np.pi * freq * ratio * t) * idx_env
    car = np.sin(2.0 * np.pi * freq * t + mod)
    env = np.exp(-t / max(decay, 1e-4)) * np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    out = car * env
    out[-min(64, n):] *= np.linspace(1.0, 0.0, min(64, n))
    return out


def pluck(freq: float, dur: float, cutoff: float = 2800.0, tau: float = 0.16,
          mix_sq: float = 0.35, detune: float = 7.0, attack: float = 0.002) -> np.ndarray:
    n = sec(dur)
    a = osc_saw(freq * 2.0 ** (detune / 1200.0), n, phase0=0.12)
    b = osc_square(freq * 2.0 ** (-detune / 1200.0), n, duty=0.42, phase0=0.37)
    c = osc_saw(freq * 2.0 ** (-detune / 1200.0), n, phase0=0.61)
    raw = (a + c) * 0.5 * (1.0 - mix_sq) + b * mix_sq
    y = lp(raw, cutoff, 2)
    t = np.arange(n, dtype=np.float64) / SR
    env = np.exp(-t / tau) * np.clip(t / attack, 0.0, 1.0)
    # kisa parlak atak
    y = y * env + hp(raw, 2500.0, 1) * np.exp(-t / 0.012) * 0.12 * np.clip(t / attack, 0.0, 1.0)
    return fade_edges(y, 0.0005, 0.01)


def lead_voice(freq: float, gate: float, cutoff: float = 4200.0, vibrato_hz: float = 5.6,
               vibrato_cents: float = 9.0, release: float = 0.16, detune_cents: float = 9.0,
               square_mix: float = 0.22) -> np.ndarray:
    total = gate + release
    n = sec(total)
    t = np.arange(n, dtype=np.float64) / SR
    vib_env = np.clip((t - 0.12) / 0.25, 0.0, 1.0)
    vib = 2.0 ** ((vibrato_cents * vib_env * np.sin(2.0 * np.pi * vibrato_hz * t)) / 1200.0)
    f = freq * vib
    a = osc_saw(f * 2.0 ** (detune_cents / 1200.0), n, phase0=0.13)
    b = osc_saw(f * 2.0 ** (-detune_cents / 1200.0), n, phase0=0.57)
    c = osc_square(f, n, duty=0.46, phase0=0.21)
    raw = (a + b) * 0.5 * (1.0 - square_mix) + c * square_mix
    y = lp(raw, cutoff, 2)
    env = adsr(gate, a=0.012, d=0.12, s=0.78, r=release)[:n]
    return y * env


# ---------------------------------------------------------------------------
# Davul sentezi
# ---------------------------------------------------------------------------


def drum_kick(dur: float = 0.42, f_start: float = 165.0, f_end: float = 46.0, pitch_tau: float = 0.035,
              amp_tau: float = 0.15, click: float = 0.35, drive: float = 1.8, seed: int = 3) -> np.ndarray:
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    f = f_end + (f_start - f_end) * np.exp(-t / pitch_tau)
    ph = np.cumsum(f) / SR
    body = np.sin(2.0 * np.pi * ph) * np.exp(-t / amp_tau)
    rng = np.random.default_rng(seed)
    tick = hp(rng.standard_normal(n) * np.exp(-t / 0.0035), 1800.0, 2) * click
    y = np.tanh((body + tick) * drive) / np.tanh(drive)
    y = fade_edges(y, 0.0004, 0.02)
    return y


def drum_snare(dur: float = 0.30, tone: float = 188.0, noise_mix: float = 0.75, decay: float = 0.085,
               seed: int = 5) -> np.ndarray:
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    rng = np.random.default_rng(seed)
    nz = rng.standard_normal(n)
    nz = bp(nz, 900.0, 6500.0, 2) * np.exp(-t / decay)
    body = (np.sin(2.0 * np.pi * tone * t) + 0.55 * np.sin(2.0 * np.pi * tone * 1.72 * t)) * np.exp(-t / 0.06)
    y = nz * noise_mix + body * (1.0 - noise_mix) * 1.1
    y = np.tanh(y * 1.4) / np.tanh(1.4)
    return fade_edges(y, 0.0003, 0.015)


def drum_clap(dur: float = 0.30, seed: int = 7) -> np.ndarray:
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    rng = np.random.default_rng(seed)
    nz = bp(rng.standard_normal(n), 850.0, 3800.0, 2)
    env = np.zeros(n)
    for off in (0.0, 0.010, 0.021, 0.033):
        d = t - off
        m = d >= 0
        env[m] += np.exp(-d[m] / 0.012) * (0.8 if off < 0.03 else 0.5)
    d = t - 0.040
    m = d >= 0
    env[m] += 0.55 * np.exp(-d[m] / 0.075)
    y = nz * env * 1.6
    return fade_edges(y, 0.0003, 0.02)


def drum_hat(dur: float = 0.08, decay: float = 0.028, cutoff: float = 7200.0, seed: int = 9,
             metallic: float = 0.35) -> np.ndarray:
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    rng = np.random.default_rng(seed)
    nz = rng.standard_normal(n)
    y = hp(nz, cutoff, 4) * np.exp(-t / decay)
    # metalik parlaklik: yuksek frekansli kare osilator karisimi
    met = np.zeros(n)
    for f in (5200.0, 6730.0, 8110.0, 9550.0, 11200.0):
        met += osc_square(f, n, duty=0.5, phase0=rng.random())
    met = hp(met, cutoff, 2) * np.exp(-t / (decay * 0.85))
    y = y + met * metallic
    return fade_edges(y, 0.0003, 0.01)


def drum_tom(freq: float = 120.0, dur: float = 0.32, tau: float = 0.12, seed: int = 13) -> np.ndarray:
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    f = freq * (1.0 + 0.55 * np.exp(-t / 0.035))
    ph = np.cumsum(f) / SR
    y = np.tanh(np.sin(2.0 * np.pi * ph) * np.exp(-t / tau) * 1.7) / np.tanh(1.7)
    rng = np.random.default_rng(seed)
    y += hp(rng.standard_normal(n) * np.exp(-t / 0.005), 1500.0, 1) * 0.15
    return fade_edges(y, 0.0004, 0.02)


def drum_crash(dur: float = 2.2, decay: float = 0.55, seed: int = 17) -> np.ndarray:
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    rng = np.random.default_rng(seed)
    nz = rng.standard_normal((n, 2))
    x = hp(nz, 3800.0, 2) + bp(nz, 6000.0, 11000.0, 2) * 0.6
    env = (np.clip(t / 0.004, 0.0, 1.0) * np.exp(-t / decay) + np.exp(-t / 0.09) * 0.45)
    y = x * env[:, None] * 0.45
    return fade_edges(y, 0.0005, 0.05)


def fx_riser(dur: float, seed: int = 19, bright: float = 1.0) -> np.ndarray:
    """Yukselen gurultu + tonik tirmanis; sonu ani kesilir (drop'a baglanir)."""
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    u = t / dur
    rng = np.random.default_rng(seed)
    nz = rng.standard_normal((n, 2))
    # kademeli acilan bant katmanlari
    lo = bp(nz, 250.0, 900.0, 2) * (0.35 + 0.65 * u)[:, None] ** 2
    mid = bp(nz, 900.0, 2600.0, 2) * np.clip((u - 0.15) / 0.85, 0.0, 1.0)[:, None] ** 2.2
    hi = bp(nz, 2600.0, 7500.0, 2) * np.clip((u - 0.45) / 0.55, 0.0, 1.0)[:, None] ** 2.5 * bright
    wash = (lo + mid * 0.9 + hi * 0.8) * (u ** 1.8)[:, None]
    # tonik tirmanis (iki oktav yukari, hafif tremolo)
    f0 = 110.0 * 2.0 ** (2.0 * u ** 1.4)
    ph = np.cumsum(f0) / SR
    tone = (np.sin(2.0 * np.pi * ph) + 0.35 * osc_saw(f0 * 2.0, n)) * u ** 2.2 * 0.35
    tone *= 1.0 + 0.15 * np.sin(2.0 * np.pi * (4.0 + 10.0 * u) * t)
    y = wash + tone[:, None]
    # son 4 ms'de hizli ama tiklamasiz kesim
    cut = min(sec(0.004), n // 4)
    y[-cut:] *= np.linspace(1.0, 0.0, cut)[:, None]
    return y * 0.55


def fx_impact(dur: float = 2.6, seed: int = 23) -> np.ndarray:
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    f = 34.0 + 42.0 * np.exp(-t / 0.12)
    ph = np.cumsum(f) / SR
    sub = np.sin(2.0 * np.pi * ph) * np.exp(-t / 0.62) * 1.0
    rng = np.random.default_rng(seed)
    wash = lp(rng.standard_normal((n, 2)), 2600.0, 2) * np.exp(-t / 0.75)[:, None] * 0.28
    wash = hp(wash, 180.0, 2)
    y = sub[:, None] * 0.85 + wash
    return fade_edges(y, 0.002, 0.25)


def fx_swell(dur: float = 1.3, seed: int = 29, cutoff: float = 6000.0) -> np.ndarray:
    """Ters zil hissi veren yumusak kabarma (bar basina girislerde)."""
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    u = t / dur
    rng = np.random.default_rng(seed)
    nz = rng.standard_normal((n, 2))
    x = hp(nz, 1800.0, 2) + 0.5 * bp(nz, 4000.0, 9000.0, 2)
    x = lp(x, cutoff, 2)
    env = np.exp((u - 1.0) * 5.2) * np.clip(u / 0.06, 0.0, 1.0) * (1.0 - np.clip((u - 0.985) / 0.015, 0.0, 1.0))
    y = x * env[:, None] * 0.45
    return y


# ---------------------------------------------------------------------------
# Dosya yazimi / kodlama
# ---------------------------------------------------------------------------


def write_wav(path: Path | str, x: np.ndarray, sr: int = SR) -> None:
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    x = np.asarray(x, dtype=np.float64)
    if x.ndim == 1:
        x = x[:, None]
    x = np.clip(x, -1.0, 1.0)
    ints = np.round(x * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(int(x.shape[1]))
        w.setsampwidth(2)
        w.setframerate(int(sr))
        w.writeframes(ints.tobytes())


def _ffmpeg_exe() -> str:
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()


def encode_ogg(wav_path: Path | str, ogg_path: Path | str, quality: int = 6) -> None:
    """WAV'i libvorbis (VBR q6, 44.1 kHz stereo) ile OGG'ye kodlar."""
    wav_path = Path(wav_path)
    ogg_path = Path(ogg_path)
    ogg_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        _ffmpeg_exe(), "-y", "-hide_banner", "-loglevel", "error",
        "-i", str(wav_path), "-map_metadata", "-1",
        "-c:a", "libvorbis", "-q:a", str(int(quality)), "-ar", str(SR), "-ac", "2",
        str(ogg_path),
    ]
    subprocess.run(cmd, check=True)


def _tone_curve(freqs: np.ndarray, low_db: float = -3.2, low_fc: float = 130.0,
                high_db: float = 3.6, high_fc: float = 2600.0) -> np.ndarray:
    """Yumusak raf (shelf) ton dengesi: kalin basi biraz kisip ust-orta/parlakligi acar.
    Sifir-fazli, gercek katsayili yanit; dongude dairesel FFT ile sicramasiz uygulanir."""
    f = np.maximum(np.asarray(freqs, dtype=np.float64), 1e-3)
    g_low = 10.0 ** (low_db / 20.0)
    g_high = 10.0 ** (high_db / 20.0)
    x_l = (f / low_fc) ** 2
    x_h = (f / high_fc) ** 2
    return (1.0 + (g_low - 1.0) / (1.0 + x_l)) * (1.0 + (g_high - 1.0) * x_h / (1.0 + x_h))


def apply_master_tone(x: np.ndarray, loop: bool = True, low_db: float = -3.2, low_fc: float = 130.0,
                      high_db: float = 3.6, high_fc: float = 2600.0, sr: int = SR) -> np.ndarray:
    if loop:
        L = x.shape[0]
        H = _tone_curve(np.fft.rfftfreq(L, 1.0 / sr), low_db, low_fc, high_db, high_fc)
        return np.fft.irfft(np.fft.rfft(x, axis=0) * H[:, None], n=L, axis=0)
    pad = 4096
    xp = np.pad(x, ((pad, pad), (0, 0)), mode="constant")
    n = xp.shape[0]
    H = _tone_curve(np.fft.rfftfreq(n, 1.0 / sr), low_db, low_fc, high_db, high_fc)
    y = np.fft.irfft(np.fft.rfft(xp, axis=0) * H[:, None], n=n, axis=0)
    return y[pad:pad + x.shape[0]]


def master_bus(mix: np.ndarray, target_peak_db: float = -1.0, drive: float = 1.0,
               hp_hz: float = 28.0, loop: bool = True, dc_cut: bool = True,
               tone: bool = True, low_db: float = -3.2, low_fc: float = 130.0,
               high_db: float = 3.6, high_fc: float = 2600.0) -> np.ndarray:
    """Subsonik temizlik + yumusak doyum (tanh) + tepe normalizasyonu.

    Dongu tamponlarinda filtre daireseldir; boylece dongu sinirinda sicrama
    olusmaz. Tepe noktasi tam hedef dBFS'e oturur; kirpma (hard clip) yoktur.
    """
    x = np.asarray(mix, dtype=np.float64).copy()
    if loop:
        x = circ_filter(x, "highpass", hp_hz, 2)
        if dc_cut:
            x -= np.mean(x, axis=0, keepdims=True)
    else:
        x = hp(x, hp_hz, 2)
    if tone:
        x = apply_master_tone(x, loop=loop, low_db=low_db, low_fc=low_fc, high_db=high_db, high_fc=high_fc)
    peak = float(np.max(np.abs(x)))
    if peak < 1e-12:
        return x
    x /= peak
    if drive > 0.01:
        k = float(drive)
        x = np.tanh(x * k) / np.tanh(k)
    x *= db_to_lin(target_peak_db)
    return x


def trim_silence(x: np.ndarray, threshold_db: float = -70.0, pad: float = 0.005) -> np.ndarray:
    th = db_to_lin(threshold_db)
    a = np.max(np.abs(x), axis=1) if x.ndim == 2 else np.abs(x)
    idx = np.where(a > th)[0]
    if len(idx) == 0:
        return x
    p = sec(pad)
    s = max(int(idx[0]) - p, 0)
    e = min(int(idx[-1]) + p + 1, len(x))
    return x[s:e]


def normalize_peak(x: np.ndarray, peak_db: float) -> np.ndarray:
    p = float(np.max(np.abs(x)))
    if p < 1e-12:
        return x
    return x * (db_to_lin(peak_db) / p)
