"""Flyby Motorsports -- ozgun SFX ve ambiyans uretimi (WAV 16-bit 44.1 kHz).

Kullanim: python tools/audio_gen/make_sfx.py

Kisa arayuz/oyun sesleri mono; dongu ambiyanslari (rain_loop, wind_speed_loop,
ers_loop) stereo ve dairesel (sarmali) sentezlidir; baslari-sonlari arasinda
yapay gecis olmadan sonsuz dongude calisirlar.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

from synth_core import (
    SFX_DIR, SR, adsr, db_to_lin, exp_env, fade_edges, hp, lp, bp, lin_to_db, master_bus,
    midi_to_hz, normalize_peak, osc_saw, osc_sine, osc_square, osc_tri, sec,
    to_stereo, trim_silence, write_wav, circ_filter, add_wrap, pan_gains, reverb_oneshot,
    make_hall_ir,
)


def _t(dur: float) -> np.ndarray:
    return np.arange(sec(dur), dtype=np.float64) / SR


def env_ad(n: int, attack: float, tau: float, power: float = 1.0) -> np.ndarray:
    t = np.arange(n, dtype=np.float64) / SR
    e = np.clip(t / max(attack, 1e-5), 0.0, 1.0) ** power * np.exp(-np.maximum(t - attack, 0.0) / tau)
    return e


def finish_one(name: str, x: np.ndarray, peak_db: float, fade_in: float = 0.0008, fade_out: float = 0.008,
               trim: bool = True, drive: float = 0.0) -> dict:
    """Tek atimlik SFX: kirpma yok, kenar yumusatma, tepe normalizasyonu (dBFS hedef)."""
    y = np.asarray(x, dtype=np.float64)
    if y.ndim == 1:
        y = y[:, None]
    # DC temizligi
    y = y - np.mean(y, axis=0, keepdims=True)
    if drive > 0.01:
        p = float(np.max(np.abs(y)))
        if p > 1e-12:
            y = np.tanh(y / p * drive) / np.tanh(drive)
    if trim:
        y = trim_silence(y, -75.0, 0.004)
    y = fade_edges(y, fade_in, fade_out)
    y = normalize_peak(y, peak_db)
    write_wav(SFX_DIR / f"{name}.wav", y)
    rms = float(np.sqrt(np.mean(y ** 2)))
    print(f"[sfx] {name}: {len(y) / SR * 1000:.0f} ms, {y.shape[1]} ch, peak {lin_to_db(np.max(np.abs(y))):.2f} dBFS, rms {lin_to_db(rms):.2f} dBFS")
    return {"name": name, "duration_s": len(y) / SR, "channels": int(y.shape[1]), "peak_db": lin_to_db(np.max(np.abs(y))), "rms_db": lin_to_db(rms)}


def finish_loop(name: str, x: np.ndarray, peak_db: float) -> dict:
    """Dongu SFX: dairesel HP + tepe normalizasyonu; kenarlar zaten periyodiktir."""
    y = np.asarray(x, dtype=np.float64)
    y = circ_filter(y, "highpass", 22.0, 2)
    y = y - np.mean(y, axis=0, keepdims=True)
    y = normalize_peak(y, peak_db)
    write_wav(SFX_DIR / f"{name}.wav", y)
    rms = float(np.sqrt(np.mean(y ** 2)))
    print(f"[loop] {name}: {len(y) / SR:.3f} s, {y.shape[1]} ch, peak {lin_to_db(np.max(np.abs(y))):.2f} dBFS, rms {lin_to_db(rms):.2f} dBFS")
    return {"name": name, "duration_s": len(y) / SR, "channels": int(y.shape[1]), "peak_db": lin_to_db(np.max(np.abs(y))), "rms_db": lin_to_db(rms)}


# ---------------------------------------------------------------------------
# Arayuz sesleri
# ---------------------------------------------------------------------------


def make_ui_click() -> dict:
    n = sec(0.075)
    t = _t(0.075)
    # kisa, net "tik": yuksek sinus + hafif islak gurultu; kulaga yumusak dusen hizli dusus
    f = 1850.0 * np.exp(-t / 0.035) + 820.0
    ph = np.cumsum(f) / SR
    tone = np.sin(2.0 * np.pi * ph) * np.exp(-t / 0.017)
    click = bp(np.random.default_rng(101).standard_normal(n), 2600.0, 6500.0, 2) * np.exp(-t / 0.004) * 0.5
    y = (tone + click) * np.clip(t / 0.0007, 0, 1)
    return finish_one("ui_click", y, -3.0, fade_in=0.0005, fade_out=0.006, trim=False)


def make_ui_hover() -> dict:
    n = sec(0.055)
    t = _t(0.055)
    f = 2400.0 * np.exp(-t / 0.02) + 300.0
    tone = np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.011) * 0.7
    air = hp(np.random.default_rng(102).standard_normal(n), 5200.0, 2) * np.exp(-t / 0.006) * 0.22
    y = (tone + air) * np.clip(t / 0.001, 0, 1)
    return finish_one("ui_hover", y, -11.0, fade_in=0.0006, fade_out=0.006, trim=False)


def make_ui_confirm() -> dict:
    # iki notali yumusak canli onay: E6 -> B6 (yukan dogru besli), kisa parlak kuyruk
    dur = 0.30
    n = sec(dur)
    y = np.zeros(n)
    for start, freq, g, tau in ((0.0, 1318.51, 0.75, 0.075), (0.085, 1975.53, 0.9, 0.095)):
        nn = n - sec(start)
        tt = np.arange(nn) / SR
        tone = (np.sin(2.0 * np.pi * freq * tt) + 0.28 * np.sin(2.0 * np.pi * freq * 2.0 * tt) * np.exp(-tt / 0.03)
                + 0.12 * np.sin(2.0 * np.pi * freq * 3.0 * tt) * np.exp(-tt / 0.02))
        e = np.clip(tt / 0.004, 0, 1) * np.exp(-tt / tau)
        y[sec(start):] += tone * e * g
    # hafif yankili parlama
    ir = make_hall_ir(duration=0.35, decay=16.0, predelay=0.012, damp=6500.0, seed=201)
    wet = reverb_oneshot(to_stereo(y), ir)
    y = y + (wet[:, 0] + wet[:, 1]) * 0.22
    return finish_one("ui_confirm", y, -3.5, fade_out=0.04)


def make_ui_back() -> dict:
    # asagi inen iki nota: B5 -> E5, daha kisik ve yumusak
    dur = 0.24
    n = sec(dur)
    y = np.zeros(n)
    for start, freq, g, tau in ((0.0, 987.77, 0.8, 0.055), (0.07, 659.26, 0.9, 0.075)):
        nn = n - sec(start)
        tt = np.arange(nn) / SR
        tone = (np.sin(2.0 * np.pi * freq * tt) + 0.25 * np.sin(2.0 * np.pi * freq * 1.5 * tt) * np.exp(-tt / 0.03))
        y[sec(start):] += tone * np.clip(tt / 0.004, 0, 1) * np.exp(-tt / tau) * g
    y = lp(y, 3800.0, 2)
    return finish_one("ui_back", y, -7.0, fade_out=0.035)


def make_countdown_beep() -> dict:
    # F1 tarzi kisa, net ve tok bir "bip": 880 Hz + oktav, yumusak kare kenari
    dur = 0.22
    n = sec(dur)
    t = _t(dur)
    y = (np.sin(2.0 * np.pi * 880.0 * t) + 0.32 * np.sin(2.0 * np.pi * 1760.0 * t) + 0.14 * np.sin(2.0 * np.pi * 2640.0 * t))
    y += 0.10 * lp(osc_square(880.0, n, duty=0.5), 3200.0, 2)
    env = np.clip(t / 0.004, 0, 1) * np.clip((dur - t) / 0.035, 0, 1) ** 1.5
    # kisa sustain
    env *= 0.60 + 0.40 * np.exp(-np.maximum(t - 0.01, 0) / 0.08)
    return finish_one("countdown_beep", y * env, -6.0, fade_in=0.001, fade_out=0.03, trim=False)


def make_countdown_go() -> dict:
    # yukselen parlak "GO": A5 + E6 + A6 armoni, hizli atak, parlak kuyruk
    dur = 0.95
    n = sec(dur)
    t = _t(dur)
    y = np.zeros(n)
    for freq, g, det in ((880.0, 0.9, 0.0), (1318.51, 0.62, 3.0), (1760.0, 0.5, 4.0), (2637.0, 0.25, 2.0)):
        ph = 2.0 * np.pi * freq * t
        y += g * (np.sin(ph) + 0.3 * np.sin(2.0 * ph + 0.2) * np.exp(-t / 0.16) + 0.2 * osc_saw(freq * 2 ** (det / 1200), n, phase0=0.17) * np.exp(-t / 0.25))
    # yukari suzulen enerji: kisa pozitif sweep
    sw = np.sin(2.0 * np.pi * np.cumsum(500.0 + 1100.0 * (1 - np.exp(-t / 0.09))) / SR) * np.exp(-t / 0.13) * 0.35
    env = np.clip(t / 0.004, 0, 1) * (0.35 + 0.65 * np.exp(-t / 0.28))
    y = (y * 0.34 + sw) * env
    y = hp(y, 180.0, 2)
    return finish_one("countdown_go", y, -2.0, fade_out=0.08)


def make_lap_complete() -> dict:
    # sicak, kisa melodik zil: D6 -> A6 -> D7 (acilis araligi), yumusak kuyruk
    dur = 1.45
    n = sec(dur)
    y = np.zeros(n)
    for k, (start, freq, g) in enumerate(((0.0, 1174.66, 0.85), (0.115, 1760.0, 0.9), (0.23, 2349.32, 0.8))):
        nn = n - sec(start)
        tt = np.arange(nn) / SR
        bell = (np.sin(2.0 * np.pi * freq * tt + 1.3 * np.exp(-tt / 0.05) * np.sin(2.0 * np.pi * freq * 3.01 * tt))
                * np.exp(-tt / 0.42)) * np.clip(tt / 0.0025, 0, 1)
        bell += 0.25 * np.sin(2.0 * np.pi * freq * 2.0 * tt) * np.exp(-tt / 0.12) * np.clip(tt / 0.002, 0, 1)
        y[sec(start):] += bell * g
    y = lp(y, 9000.0, 2)
    ir = make_hall_ir(duration=0.8, decay=5.0, predelay=0.015, damp=6000.0, seed=205)
    wet = reverb_oneshot(to_stereo(y), ir)
    y = y + (wet[:, 0] + wet[:, 1]) * 0.24
    return finish_one("lap_complete", y, -2.5, fade_out=0.18)


def make_new_record() -> dict:
    # parlak, hizli yukselen arpej + isilti: D major (D6 F#6 A6 D7 F#7 A7) ve final akoru
    dur = 2.2
    n = sec(dur)
    y = np.zeros(n)
    notes = [1174.66, 1479.98, 1760.0, 2349.32, 2959.96, 3520.0]
    for k, f in enumerate(notes):
        start = 0.065 * k
        nn = n - sec(start)
        tt = np.arange(nn) / SR
        bell = (np.sin(2.0 * np.pi * f * tt + 1.6 * np.exp(-tt / 0.035) * np.sin(2.0 * np.pi * f * 2.0 * tt))
                * np.exp(-tt / (0.55 - 0.04 * k))) * np.clip(tt / 0.002, 0, 1)
        bell += 0.22 * np.sin(2.0 * np.pi * f * 3.0 * tt) * np.exp(-tt / 0.06) * np.clip(tt / 0.002, 0, 1)
        y[sec(start):] += bell * (0.48 + 0.07 * k)
    # final parlak akoru
    start = 0.43
    nn = n - sec(start)
    tt = np.arange(nn) / SR
    chord = np.zeros(nn)
    for f, g in ((2349.32, 0.6), (2959.96, 0.55), (3520.0, 0.5), (4698.64, 0.26)):
        chord += g * np.sin(2.0 * np.pi * f * tt + 1.2 * np.exp(-tt / 0.08) * np.sin(2.0 * np.pi * f * 1.5 * tt)) * np.exp(-tt / 0.68)
    y[sec(start):] += chord * np.clip(tt / 0.012, 0, 1) * 0.55
    # yildiz/parilti: yuksek kisa zil taneleri
    rng = np.random.default_rng(207)
    for k in range(10):
        st = 0.5 + 0.09 * k + rng.uniform(-0.02, 0.02)
        if st > dur - 0.25:
            break
        f = rng.choice([3520.0, 4698.64, 5919.91, 7040.0])
        nn = n - sec(st)
        tt = np.arange(nn) / SR
        y[sec(st):] += 0.13 * np.sin(2.0 * np.pi * f * tt) * np.exp(-tt / 0.09) * np.clip(tt / 0.002, 0, 1)
    y = lp(y, 11000.0, 2)
    ir = make_hall_ir(duration=1.1, decay=4.0, predelay=0.018, damp=6200.0, seed=209)
    wet = reverb_oneshot(to_stereo(y), ir)
    y = y + (wet[:, 0] + wet[:, 1]) * 0.26
    return finish_one("new_record", y, -2.0, fade_out=0.25)


def make_penalty() -> dict:
    # toksik olmayan ama net "ceza" hissi: alcak, kirpikli iki kisa inis (triton araligi)
    dur = 0.72
    n = sec(dur)
    y = np.zeros(n)
    for k, (start, d, f1, f2) in enumerate(((0.0, 0.23, 392.0, 349.23), (0.27, 0.40, 369.99, 261.63))):
        nn = sec(d)
        tt = np.arange(nn) / SR
        f = f1 + (f2 - f1) * np.clip(tt / d, 0, 1)
        ph = np.cumsum(f) / SR
        tone = 0.55 * lp(osc_square(f, nn, duty=0.42), 1500.0, 2) + 0.45 * np.sin(2.0 * np.pi * ph) + 0.16 * np.sin(2.0 * np.pi * 2.0 * ph)
        env = np.clip(tt / 0.012, 0, 1) * np.clip((d - tt) / 0.045, 0, 1) ** 1.2
        env *= 0.68 + 0.32 * np.abs(np.sin(2.0 * np.pi * 28.0 * tt))
        y[sec(start):sec(start) + nn] += tone * env * (0.85 if k == 0 else 1.0)
    y = lp(y, 2400.0, 2)
    return finish_one("penalty", y, -6.5, fade_out=0.04)


def make_boost_start() -> dict:
    # kisa itis + ufleme: alcak vurus, yukari suzulen gurultu ve elektrik tirmanisi
    dur = 1.15
    n = sec(dur)
    t = _t(dur)
    u = np.clip(t / 0.9, 0, 1)
    rng = np.random.default_rng(211)
    # dusuk frekansli itis (40 -> 100 Hz) ve kisa gÃ¶vde
    fthump = 42.0 + 75.0 * np.exp(-t / 0.05)
    thump = np.sin(2.0 * np.pi * np.cumsum(fthump) / SR) * np.exp(-t / 0.20) * 0.95
    # gurultu uflemesi: bant katmanlari yukari dogru acilir
    nz = rng.standard_normal(n)
    lo = bp(nz, 220.0, 900.0, 2) * (0.35 + 0.65 * u) ** 1.2
    mid = bp(nz, 900.0, 3200.0, 2) * (u ** 1.4) * 0.9
    hi = bp(nz, 3200.0, 8000.0, 2) * (np.clip((u - 0.3) / 0.7, 0, 1) ** 1.8) * 0.7
    whoosh = (lo + mid + hi) * (0.25 + 0.75 * np.exp(-t / 0.45)) * 0.55
    # elektrik vini: hizla yukselen testere + sinus
    fw = 180.0 + 520.0 * (1.0 - np.exp(-t / 0.22)) + 300.0 * u ** 2
    ph = np.cumsum(fw) / SR
    whine = (np.sin(2.0 * np.pi * ph) + 0.28 * np.sin(2.0 * np.pi * 2.0 * ph) + 0.2 * lp(osc_saw(fw, n), 2800.0, 2))
    whine_env = np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.5) * (0.55 + 0.45 * (1 - np.exp(-t / 0.1)))
    y = thump + whoosh + whine * whine_env * 0.42
    # parlak kisa "firr" ustu
    flutter = bp(rng.standard_normal(n), 2500.0, 6000.0, 2) * np.exp(-((t - 0.12) / 0.08) ** 2) * 0.22
    y += flutter
    y = np.tanh(y * 1.25) / np.tanh(1.25)
    y = hp(y, 32.0, 2)
    return finish_one("boost_start", y, -2.0, fade_out=0.12)


def make_ers_loop() -> dict:
    # kusursuz dongu: tum bilesenler dongu uzunlugunun tam boleni frekanslarda; hafif FM dokusu
    dur = 1.8
    n = sec(dur)
    t = np.arange(n) / SR
    L = n
    # temel frekanslar 1/dur'un tam kati (0.555... Hz adim) secildi -> sinir surekliligi tam
    base = 5.0 / dur  # 50/18 Hz? base = f0; harmonikler n*base
    def hz(k: float) -> float:
        return round(k * 12.0) * (1.0 / dur) / 1.0 * 1.0  # placeholder degil, asagida dogrudan
    # dogrudan: 1.8 s icinde tam sayida cevrim -> f = m / 1.8
    partials = [(m, g) for m, g in ((378, 0.55), (540, 0.38), (756, 0.30), (1026, 0.22), (1350, 0.16), (1756, 0.10), (2280, 0.06))]
    # hafif canli titresim: AM frekanslari da 1/dur'in tam kati
    y = np.zeros((L, 2))
    rng = np.random.default_rng(213)
    for i, (m, g) in enumerate(partials):
        f = m / dur
        pan = (-0.45 + 0.9 * i / (len(partials) - 1))
        gl, gr = pan_gains(pan)
        am = 1.0 + 0.16 * np.sin(2.0 * np.pi * (3 + i) / dur * t + i * 1.3) + 0.06 * np.sin(2.0 * np.pi * (7 + 2 * i) / dur * t + i)
        ph = 2.0 * np.pi * f * t + 0.35 * np.sin(2.0 * np.pi * (2 + i) / dur * t + i * 0.7)
        s = np.sin(ph) * am * g
        y[:, 0] += s * gl
        y[:, 1] += s * gr
    # dairesel bant gurultusu (hava akisi / elektronik isi)
    f = np.fft.rfftfreq(L, 1.0 / SR)
    H = np.exp(-0.5 * ((np.log(np.maximum(f, 1.0)) - np.log(2300.0)) / 0.55) ** 2)
    nz = rng.standard_normal((L, 2))
    air = np.fft.irfft(np.fft.rfft(nz, axis=0) * H[:, None], n=L, axis=0)
    air /= max(np.sqrt(np.mean(air ** 2)), 1e-9)
    # yavas nefes: 1/dur'in tam kati AM
    breath = 0.65 + 0.35 * np.sin(2.0 * np.pi * (1.0 / dur) * t - 0.6)
    y = y / 2.3 + air * 0.085 * breath[:, None]
    # hafif harmonik doyum, dairesel (bellek siz) -> dongu bozulmaz
    y = np.tanh(y * 1.1) / np.tanh(1.1)
    return finish_loop("ers_loop", y, -11.0)


def make_medal(name: str, notes, dur: float, final_freq: float, shimmer: float, peak_db: float, seed: int) -> dict:
    n = sec(dur)
    y = np.zeros(n)
    for k, (start, f, g) in enumerate(notes):
        nn = n - sec(start)
        tt = np.arange(nn) / SR
        bell = (np.sin(2.0 * np.pi * f * tt + 1.4 * np.exp(-tt / 0.05) * np.sin(2.0 * np.pi * f * 2.01 * tt)) * np.exp(-tt / 0.36)) * np.clip(tt / 0.0025, 0, 1)
        bell += 0.24 * np.sin(2.0 * np.pi * f * 2.0 * tt) * np.exp(-tt / 0.1) * np.clip(tt / 0.002, 0, 1)
        y[sec(start):] += bell * g
    # final akoru
    start = notes[-1][0] + 0.09
    nn = n - sec(start)
    tt = np.arange(nn) / SR
    chord = np.zeros(nn)
    for mult, g in ((1.0, 0.8), (1.5, 0.4), (2.0, 0.45), (2.5, 0.2)):
        f = final_freq * mult
        chord += g * np.sin(2.0 * np.pi * f * tt + 1.1 * np.exp(-tt / 0.06) * np.sin(2.0 * np.pi * f * 1.5 * tt)) * np.exp(-tt / 0.5)
    y[sec(start):] += chord * np.clip(tt / 0.008, 0, 1) * 0.42
    rng = np.random.default_rng(seed)
    if shimmer > 0:
        for k in range(int(6 * shimmer)):
            st = start + 0.05 + 0.08 * k + rng.uniform(-0.015, 0.015)
            if st > dur - 0.2:
                break
            f = final_freq * rng.choice([2.0, 3.0, 4.0])
            nn = n - sec(st)
            tt = np.arange(nn) / SR
            y[sec(st):] += 0.12 * shimmer * np.sin(2.0 * np.pi * f * tt) * np.exp(-tt / 0.08) * np.clip(tt / 0.002, 0, 1)
    y = lp(y, 9500.0, 2)
    ir = make_hall_ir(duration=0.9, decay=4.5, predelay=0.016, damp=6000.0, seed=seed + 3)
    wet = reverb_oneshot(to_stereo(y), ir)
    y = y + (wet[:, 0] + wet[:, 1]) * 0.24
    return finish_one(name, y, peak_db, fade_out=0.2)


def make_medal_gold() -> dict:
    notes = [(0.0, 1174.66, 0.8), (0.09, 1479.98, 0.82), (0.18, 1760.0, 0.86), (0.27, 2349.32, 0.9)]
    return make_medal("medal_gold", notes, 1.85, 2349.32, 1.0, -2.0, 301)


def make_medal_silver() -> dict:
    notes = [(0.0, 987.77, 0.82), (0.10, 1174.66, 0.84), (0.20, 1479.98, 0.88)]
    return make_medal("medal_silver", notes, 1.45, 1975.53, 0.55, -2.5, 303)


def make_medal_bronze() -> dict:
    notes = [(0.0, 783.99, 0.85), (0.12, 987.77, 0.86), (0.24, 1174.66, 0.86)]
    return make_medal("medal_bronze", notes, 1.25, 1567.98, 0.15, -3.0, 305)


# ---------------------------------------------------------------------------
# Dongu ambiyanslari (stereo, dairesel)
# ---------------------------------------------------------------------------


def make_rain_loop() -> dict:
    """Yumusak yagmur + uzak firtina ambiyansi; 14.0 s tam periyodik stereo dongu."""
    dur = 14.0
    L = sec(dur)
    rng = np.random.default_rng(401)
    f = np.fft.rfftfreq(L, 1.0 / SR)
    logf = np.log(np.maximum(f, 1.0))
    # 1) yagmur hisirtisi: genis, yumusak log-Gauss bant (1.6 kHz merkez), hafif stereo fark
    def band(center, sigma, gain):
        return gain * np.exp(-0.5 * ((logf - np.log(center)) / sigma) ** 2)
    H1 = band(2100.0, 0.72, 1.0)
    H2 = band(520.0, 0.6, 0.55)
    H3 = band(120.0, 0.55, 0.26)
    wl = rng.standard_normal(L)
    wr = rng.standard_normal(L)
    wc = rng.standard_normal(L)
    def nz(w, H):
        return np.fft.irfft(np.fft.rfft(w) * H, n=L)
    # ustuste binen ortak + bagimsiz kanal: genislik korunur, tamamen korelasyonsuz degil
    rain_l = nz(0.75 * wc + 0.66 * wl, H1) + nz(0.75 * wc + 0.66 * wl, H2) + nz(0.75 * wc + 0.66 * wl, H3)
    rain_r = nz(0.75 * wc + 0.66 * wr, H1) + nz(0.75 * wc + 0.66 * wr, H2) + nz(0.75 * wc + 0.66 * wr, H3)
    # ortak dusuk frekans rumble (firtina karnÄ±): ayni sinyal iki kanala
    rum_l = nz(rng.standard_normal(L), band(62.0, 0.45, 1.0))
    rum_r = nz(rng.standard_normal(L), band(62.0, 0.45, 1.0))
    y = np.stack([rain_l + 0.42 * rum_l, rain_r + 0.42 * rum_r], axis=1)
    # 2) yavas siddet dalgalanmasi (tam periyodik: frekanslar k/dur)
    t = np.arange(L) / SR
    sw_l = 0.82 + 0.13 * np.sin(2.0 * np.pi * (1 / dur) * t + 0.3) + 0.07 * np.sin(2.0 * np.pi * (3 / dur) * t + 1.7) + 0.04 * np.sin(2.0 * np.pi * (5 / dur) * t + 0.1)
    sw_r = 0.82 + 0.13 * np.sin(2.0 * np.pi * (1 / dur) * t + 0.9) + 0.07 * np.sin(2.0 * np.pi * (3 / dur) * t + 2.3) + 0.04 * np.sin(2.0 * np.pi * (5 / dur) * t + 0.8)
    y[:, 0] *= sw_l
    y[:, 1] *= sw_r
    # 3) uzak gok gurultusu: iki yumusak dalga (6.6 s ve 10.7 s civari), dusuk gurultu + uzun zarf, dairesel
    gur = rng.standard_normal((L, 2))
    gur = lp(gur, 150.0, 2)
    gur = hp(gur, 28.0, 2)
    # dairesel lowpass icin FFT kullan (kenar surekliligi)
    Hg = np.exp(-0.5 * ((logf - np.log(58.0)) / 0.62) ** 2)
    gur = np.stack([np.fft.irfft(np.fft.rfft(rng.standard_normal(L)) * Hg, n=L) for _ in range(2)], axis=1)
    # yuvarlak (wrap) zarf: gauss tepecikleri dongu icinde, kenarlarda sifir
    def bump(center, width):
        d = np.abs(t - center)
        d = np.minimum(d, dur - d)
        return np.exp(-0.5 * (d / width) ** 2)
    env_thunder = 0.95 * bump(6.6, 0.55) + 0.55 * bump(7.35, 0.9) + 0.72 * bump(11.1, 0.65) + 0.4 * bump(11.75, 0.85)
    y += gur * env_thunder[:, None] * 0.80
    # 4) damlalar: dongu icinde sarmali, rastgele kucuk rezonans pingleri (yumusak, cok yuksek degil)
    for k in range(46):
        f0 = rng.uniform(700.0, 1900.0)
        d = rng.uniform(0.025, 0.06)
        nn = sec(d)
        tt = np.arange(nn) / SR
        drop = np.sin(2.0 * np.pi * f0 * (1.0 + 0.25 * np.exp(-tt / 0.008)) * tt) * np.exp(-tt / (d * 0.28)) * np.clip(tt / 0.0015, 0, 1)
        pan = rng.uniform(-0.85, 0.85)
        start = int(rng.uniform(0, L))
        add_wrap(y, start, drop, gain=rng.uniform(0.025, 0.07), pan=pan)
    # yumusak doyum, tepe -6 dBFS: muzigin altinda yumusak ambiyans
    y = np.tanh(y / max(np.sqrt(np.mean(y ** 2)), 1e-9) * 0.7) / np.tanh(1.8)
    return finish_loop("rain_loop", y, -14.0)


def make_wind_speed_loop() -> dict:
    """Hizli aracin icindeki yumusak ruzgar / kabin hava akisi; 8.0 s stereo dongu."""
    dur = 8.0
    L = sec(dur)
    rng = np.random.default_rng(411)
    t = np.arange(L) / SR
    f = np.fft.rfftfreq(L, 1.0 / SR)
    logf = np.log(np.maximum(f, 1.0))
    H = np.exp(-0.5 * ((logf - np.log(650.0)) / 0.85) ** 2) + 0.35 * np.exp(-0.5 * ((logf - np.log(180.0)) / 0.6) ** 2)
    wl, wr, wc = rng.standard_normal(L), rng.standard_normal(L), rng.standard_normal(L)
    l = np.fft.irfft(np.fft.rfft(0.65 * wc + 0.76 * wl) * H, n=L)
    r = np.fft.irfft(np.fft.rfft(0.65 * wc + 0.76 * wr) * H, n=L)
    # periyodik yavas gust zarfÄ±: tam sayida cevrim
    gust_l = 1.0 + 0.28 * np.sin(2.0 * np.pi * (2 / dur) * t + 0.2) + 0.14 * np.sin(2.0 * np.pi * (3 / dur) * t + 1.1)
    gust_r = 1.0 + 0.28 * np.sin(2.0 * np.pi * (2 / dur) * t + 0.6) + 0.14 * np.sin(2.0 * np.pi * (3 / dur) * t + 1.7)
    y = np.stack([l * gust_l, r * gust_r], axis=1)
    y = np.tanh(y / max(np.sqrt(np.mean(y ** 2)), 1e-9) * 0.8) / np.tanh(1.6)
    return finish_loop("wind_speed_loop", y, -15.0)


# ---------------------------------------------------------------------------
# Uretim
# ---------------------------------------------------------------------------

MAKERS = [
    make_ui_click, make_ui_hover, make_ui_confirm, make_ui_back, make_countdown_beep, make_countdown_go,
    make_lap_complete, make_new_record, make_boost_start, make_ers_loop, make_penalty,
    make_medal_gold, make_medal_silver, make_medal_bronze, make_rain_loop, make_wind_speed_loop,
]


def main(argv: list[str]) -> int:
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    only = set(argv[1:])
    for fn in MAKERS:
        name = fn.__name__.replace("make_", "")
        if only and name not in only:
            continue
        fn()
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))

