"""Flyby Motorsports -- ozgun soundtrack uretimi (menu, yaris, zaman saldirisi, zafer).

Kullanim:
    python tools/audio_gen/make_music.py                # hepsi
    python tools/audio_gen/make_music.py menu race      # secili parcalar

Muzikal yapi:
  menu_theme          D minor, 92 BPM, 24 bar (62.6 s), i-VI-iv-V -> i-VI-III-VII -> i-VII-VI-V (Andaluz)
  race_theme          E minor, 128 BPM, 32 bar (60.0 s), i-VI-III-VII; roll-up breakdown + drop
  time_attack_theme   C minor, 140 BPM, 24 bar (41.1 s), i-VII-VI-V; saat tÄ±kÄ±rtÄ±sÄ± + ostinato
  victory_sting       D major fanfar, ~11 s, tek atÄ±mlÄ±k (loop degil)
"""
from __future__ import annotations

import sys
import tempfile
import time
from pathlib import Path

import numpy as np

from synth_core import (
    MUSIC_DIR, SR, adsr, add_at, add_wrap, db_to_lin, drum_clap, drum_crash, drum_hat,
    drum_kick, drum_snare, drum_tom, encode_ogg, exp_env, fade_edges, fm_bell, fx_impact,
    fx_riser, fx_swell, hp, lead_voice, lin_to_db, lp, make_hall_ir, master_bus, midi_to_hz,
    osc_saw, osc_sine, osc_square, pingpong_circular, pingpong_oneshot, pluck, reverb_circular,
    reverb_oneshot, sec, supersaw, to_stereo, write_wav, bp, circ_filter,
)

# ---------------------------------------------------------------------------
# Akor sozlugu (pad icin ses araliklari, MIDI)
# ---------------------------------------------------------------------------

PAD = {
    # D minor dunyasi (menu)
    "Dm": [50, 53, 57, 60, 64],          # D3 F3 A3 C4 E4  (Dm9)
    "Bb": [46, 53, 58, 62, 65, 69],      # Bb2 F3 Bb3 D4 F4 A4 (Bbmaj7)
    "Gm": [43, 50, 55, 58, 62, 65],      # G2 D3 G3 Bb3 D4 F4 (Gm7)
    "F": [41, 53, 57, 60, 64, 67],       # F2 F3 A3 C4 E4 G4 (Fmaj9)
    "C": [48, 55, 60, 62, 64, 67],       # C3 G3 C4 D4 E4 G4 (Cadd9)
    "Asus": [45, 52, 57, 62, 64, 69],    # A2 E3 A3 D4 E4 A4 (Asus4)
    "A": [45, 52, 57, 61, 64, 69],       # A2 E3 A3 C#4 E4 A4 (A major)
    # E minor dunyasi (yaris)
    "Em": [52, 55, 59, 62, 66, 71],      # E3 G3 B3 D4 F#4 B4 (Em9)
    "C7": [48, 52, 55, 59, 62, 67],      # C3 E3 G3 B3 D4 G4 (Cmaj9)
    "G": [43, 50, 55, 59, 62, 67],       # G2 D3 G3 B3 D4 G4
    "D": [50, 57, 62, 66, 69, 74],       # D3 A3 D4 F#4 A4 D5
    # C minor dunyasi (zaman saldirisi)
    "Cm": [48, 51, 55, 58, 63, 67],      # C3 Eb3 G3 Bb3 Eb4 G4 (Cm7)
    "BbC": [46, 50, 53, 58, 62, 65],     # Bb2 D3 F3 Bb3 D4 F4
    "Ab": [44, 51, 56, 60, 63, 68],      # Ab2 Eb3 Ab3 C4 Eb4 Ab4
    "Gmaj": [43, 50, 55, 59, 62, 67],    # G2 D3 G3 B3 D4 G4
    # D major (zafer)
    "Dmaj": [50, 57, 62, 66, 69, 74],    # D3 A3 D4 F#4 A4 D5
    "Gmaj2": [43, 50, 55, 59, 62, 67, 71],  # G2 D3 G3 B3 D4 G4 B4
    "Bm": [47, 54, 59, 62, 66, 71],      # B2 F#3 B3 D4 F#4 B4
    "Amaj": [45, 52, 57, 61, 64, 69],    # A2 E3 A3 C#4 E4 A4
    "Dadd9": [50, 57, 62, 64, 66, 69, 74],  # D3 A3 D4 E4 F#4 A4 D5
}

# Arp icin akor sesleri (yukselen dizilim, MIDI)
ARP = {
    "Dm": [62, 65, 69, 72, 76, 81],
    "Bb": [58, 62, 65, 69, 74, 77],
    "Gm": [55, 58, 62, 65, 69, 74],
    "Asus": [57, 62, 64, 69, 74, 76],
    "A": [57, 61, 64, 69, 73, 76],
    "F": [53, 57, 60, 64, 69, 72],
    "C": [60, 64, 67, 72, 76, 79],
    "Em": [64, 67, 71, 74, 76, 79],      # E4 G4 B4 D5 E5 G5 (Em7)
    "C7": [60, 64, 67, 71, 72, 76],      # C4 E4 G4 B4 C5 E5 (Cmaj7)
    "G": [59, 62, 67, 71, 74, 79],       # B3 D4 G4 B4 D5 G5
    "D": [62, 66, 69, 74, 78, 81],       # D4 F#4 A4 D5 F#5 A5
    "Cm": [60, 63, 67, 70, 75, 79],      # C4 Eb4 G4 Bb4 Eb5 G5
    "BbC": [58, 62, 65, 70, 74, 77],
    "Ab": [56, 60, 63, 68, 72, 75],
    "Gmaj": [55, 59, 62, 67, 71, 74],
    "Dmaj": [62, 66, 69, 74, 78, 81],
    "Gmaj2": [55, 59, 62, 67, 71, 74],
    "Bm": [59, 62, 66, 71, 74, 78],
    "Amaj": [57, 61, 64, 69, 73, 76],
    "Dadd9": [62, 66, 69, 74, 76, 78],
}


# ---------------------------------------------------------------------------
# Ortak dongu/parca mikseri
# ---------------------------------------------------------------------------


class Mix:
    def __init__(self, bpm: float, bars: float, loop: bool = True, tail_s: float = 0.0):
        self.bpm = float(bpm)
        self.beat_s = 60.0 / self.bpm
        self.bars = bars
        self.loop = loop
        if loop:
            self.L = int(round(bars * 4.0 * self.beat_s * SR))
        else:
            self.L = sec(bars * 4.0 * self.beat_s + tail_s)
        self.buses: dict[str, np.ndarray] = {}

    def bus(self, name: str) -> np.ndarray:
        if name not in self.buses:
            self.buses[name] = np.zeros((self.L, 2), dtype=np.float64)
        return self.buses[name]

    def start(self, beat: float) -> int:
        return int(round(beat * self.beat_s * SR))

    def at(self, target, beat: float, sig: np.ndarray, gain: float = 1.0, pan: float = 0.0) -> None:
        buf = self.bus(target) if isinstance(target, str) else target
        s = self.start(beat)
        if self.loop:
            add_wrap(buf, s, sig, gain, pan)
        else:
            add_at(buf, s, sig, gain, pan)


def sc_gain(L: int, bpm: float, depth: float, tau_beats: float = 0.24) -> np.ndarray:
    tb = (np.arange(L, dtype=np.float64) / SR) / (60.0 / bpm)
    ph = tb % 1.0
    return (1.0 - depth * np.exp(-ph / tau_beats))[:, None]


def _ss(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def apply_ride(m: Mix, mix: np.ndarray, baseline_db: float, steps: list[tuple[float, float, float]]) -> np.ndarray:
    """Bolum bazli dinamik seyir (dB). Dongude adimlarin toplami sifirdir; gecisler
    yumusak (smoothstep) ve sinirda keskindir olmadigi icin tiklamasiz calisir.
    steps: (sinir_beat, delta_dB, gecis_genisligi_beat)."""
    tb = ((np.arange(m.L, dtype=np.float64) / SR) / m.beat_s) % (m.bars * 4.0)
    g_db = np.full(m.L, float(baseline_db))
    for boundary, delta, width in steps:
        g_db += delta * _ss((tb - (boundary - width * 0.5)) / max(width, 1e-6))
    return mix * (10.0 ** (g_db / 20.0))[:, None]


def norm_peak(x: np.ndarray, peak: float = 1.0) -> np.ndarray:
    p = float(np.max(np.abs(x)))
    return x * (peak / p) if p > 1e-12 else x


def sub_note(freq: float, gate: float, attack: float = 0.02, release: float = 0.15, sustain: float = 0.88,
             harm=(1.0, 0.32, 0.10)) -> np.ndarray:
    n = sec(gate + release)
    t = np.arange(n, dtype=np.float64) / SR
    y = np.zeros(n)
    for i, h in enumerate(harm):
        y += h * np.sin(2.0 * np.pi * freq * (i + 1) * t)
    y /= float(np.sum(harm))
    env = adsr(gate, a=attack, d=0.35, s=sustain, r=release)[:n]
    return y * env


def pulse_bass_note(freq: float, gate: float, cutoff: float = 520.0, sub_mix: float = 0.62,
                    release: float = 0.05, decay: float = 0.09, sustain: float = 0.62) -> np.ndarray:
    n = sec(gate + release)
    t = np.arange(n, dtype=np.float64) / SR
    raw = 0.62 * osc_saw(freq, n, phase0=0.1) + 0.38 * osc_square(freq, n, duty=0.46, phase0=0.33)
    body = lp(raw, cutoff, 2) + 0.4 * lp(raw, cutoff * 2.4, 1)
    sub = np.sin(2.0 * np.pi * freq * t) + 0.25 * np.sin(2.0 * np.pi * 2.0 * freq * t)
    env = adsr(gate, a=0.006, d=decay, s=sustain, r=release)[:n]
    y = (body * (1.0 - sub_mix) * 1.35 + sub * sub_mix) * env
    y = np.tanh(y * 1.25) / np.tanh(1.25)
    return norm_peak(y, 0.9)


def add_pad(m: Mix, beat: float, dur_beats: float, chord: str, gain: float, cutoff: float,
            attack: float, release_s: float = 1.1, voices: int = 5, detune: float = 14.0,
            rng: np.random.Generator | None = None, transpose: int = 0, width: float = 0.82,
            target: str = "pad", send: str | None = None, send_gain: float = 0.0) -> None:
    gate = dur_beats * m.beat_s
    n = sec(gate + release_s)
    sig = np.zeros((n, 2))
    notes = PAD[chord]
    for midi in notes:
        f = midi_to_hz(midi + transpose)
        sig += supersaw(f, n, voices=voices, detune_cents=detune, spread=width, rng=rng)
    sig /= float(len(notes))
    sig = lp(sig, cutoff, 2)
    sig = lp(sig, cutoff * 1.35, 1)
    env = adsr(gate, a=attack, d=0.45, s=0.86, r=release_s)[:n]
    sig *= env[:, None]
    m.at(target, beat, sig, gain)
    if send is not None and send_gain > 0.0:
        m.at(send, beat, sig, gain * send_gain)


def pluck_note(midi: int, dur_s: float = 0.55, cutoff: float = 3200.0, tau: float = 0.15,
               mix_sq: float = 0.35, detune: float = 7.0) -> np.ndarray:
    return norm_peak(pluck(midi_to_hz(midi), dur_s, cutoff=cutoff, tau=tau, mix_sq=mix_sq, detune=detune), 0.85)


def add_pluck(m: Mix, beat: float, midi: int, dur_s: float, cutoff: float, tau: float, gain: float,
              pan: float, target: str = "arp", rev: str | None = None, rev_gain: float = 0.0,
              dly: str | None = None, dly_gain: float = 0.0, mix_sq: float = 0.35, cache: dict | None = None) -> None:
    key = (midi, round(dur_s, 3), round(cutoff, 1), round(tau, 4), round(mix_sq, 2))
    if cache is not None and key in cache:
        y = cache[key]
    else:
        y = pluck_note(midi, dur_s, cutoff, tau, mix_sq)
        if cache is not None:
            cache[key] = y
    m.at(target, beat, y, gain, pan)
    if rev is not None and rev_gain > 0.0:
        m.at(rev, beat, y, gain * rev_gain, pan)
    if dly is not None and dly_gain > 0.0:
        m.at(dly, beat, y, gain * dly_gain, pan)


def add_bell(m: Mix, beat: float, midi: int, gain: float, pan: float = 0.0, dur_s: float = 2.6,
             ratio: float = 3.5, index: float = 1.9, decay: float = 0.9, rev: str | None = None,
             rev_gain: float = 0.0, dly: str | None = None, dly_gain: float = 0.0, cache: dict | None = None) -> None:
    key = ("bell", midi, round(dur_s, 2), ratio, index, decay)
    if cache is not None and key in cache:
        y = cache[key]
    else:
        y = norm_peak(fm_bell(midi_to_hz(midi), dur_s, ratio=ratio, index=index, decay=decay, index_decay=0.10), 0.8)
        if cache is not None:
            cache[key] = y
    m.at("bells", beat, y, gain, pan)
    if rev is not None and rev_gain > 0.0:
        m.at(rev, beat, y, gain * rev_gain, pan)
    if dly is not None and dly_gain > 0.0:
        m.at(dly, beat, y, gain * dly_gain, pan)


def add_lead(m: Mix, beat: float, dur_beats: float, midi: int, gain: float = 0.5, pan: float = 0.0,
             cutoff: float = 4300.0, vibrato_hz: float = 5.6, vibrato_cents: float = 9.0,
             release: float = 0.16, detune_cents: float = 9.0, square_mix: float = 0.22,
             target: str = "lead", cache: dict | None = None) -> None:
    gate = dur_beats * m.beat_s
    key = ("lead", midi, round(gate, 4), cutoff, vibrato_hz, vibrato_cents, release, detune_cents, square_mix)
    if cache is not None and key in cache:
        y = cache[key]
    else:
        y = norm_peak(lead_voice(midi_to_hz(midi), gate, cutoff=cutoff, vibrato_hz=vibrato_hz,
                                 vibrato_cents=vibrato_cents, release=release, detune_cents=detune_cents,
                                 square_mix=square_mix), 0.8)
        if cache is not None:
            cache[key] = y
    m.at(target, beat, y, gain, pan)


# ---------------------------------------------------------------------------
# 1) MENU THEME -- "Midnight Grid" (D minor, 92 BPM, 24 bar)
# ---------------------------------------------------------------------------


def build_menu() -> tuple[np.ndarray, dict]:
    bpm, bars = 92.0, 24
    m = Mix(bpm, bars, loop=True)
    rng = np.random.default_rng(9201)
    cache: dict = {}

    # --- bolum ve akor plani ------------------------------------------------
    # A: bars 0-7 (intro)   Dm9(2) Bb(2) Gm(2) Asus(1) A(1)
    # B: bars 8-15 (lift)   Dm(2) Bb(2) F(2) C(2)
    # C: bars 16-23 (climax) Dm C Bb A | Dm C Bb A  (Andaluz, her bar bir akor)
    plan = [
        (0, 8, "Dm", "A"), (8, 8, "Bb", "A"), (16, 8, "Gm", "A"), (24, 4, "Asus", "A"), (28, 4, "A", "A"),
        (32, 8, "Dm", "B"), (40, 8, "Bb", "B"), (48, 8, "F", "B"), (56, 8, "C", "B"),
        (64, 4, "Dm", "C"), (68, 4, "C", "C"), (72, 4, "Bb", "C"), (76, 4, "A", "C"),
        (80, 4, "Dm", "C"), (84, 4, "C", "C"), (88, 4, "Bb", "C"), (92, 4, "A", "C"),
    ]

    # --- pad + reverb gonderimi --------------------------------------------
    for beat, dur, ch, sec_name in plan:
        if sec_name == "A":
            add_pad(m, beat, dur, ch, gain=0.80, cutoff=1450.0 if beat < 16 else 1650.0, attack=0.85,
                    release_s=1.6, voices=5, detune=13.0, rng=rng, send="rev_send", send_gain=0.42)
        elif sec_name == "B":
            add_pad(m, beat, dur, ch, gain=0.74, cutoff=2150.0, attack=0.30, release_s=0.95, voices=5,
                    detune=14.0, rng=rng, send="rev_send", send_gain=0.36)
        else:
            add_pad(m, beat, dur, ch, gain=0.70, cutoff=2650.0, attack=0.16, release_s=0.75, voices=5,
                    detune=15.0, rng=rng, send="rev_send", send_gain=0.34)
    # analtarih (high shimmer) C bolumunde
    for beat, dur, ch, sec_name in plan:
        if sec_name == "C" and ch in ("Dm", "C", "Bb", "A"):
            add_pad(m, beat, dur, ch, gain=0.20, cutoff=5200.0, attack=0.5, release_s=0.6, voices=5,
                    detune=17.0, rng=rng, transpose=12, send="rev_send",
                    send_gain=0.6, target="shimmer")

    # --- bas ----------------------------------------------------------------
    sub_plan_a = [(0, 8, "D2", 7.6), (8, 8, "Bb1", 7.6), (16, 8, "G1", 7.6), (24, 8, "A1", 7.6)]
    for beat, dur, note, gate in sub_plan_a:
        y = sub_note(midi_to_hz(_n(note)), gate * m.beat_s, attack=0.22, release=0.75, sustain=0.82)
        m.at("bass", beat, y, 0.52)
    # B: sekizlik nabiz basi
    bass_roots = {"Dm": "D2", "Bb": "Bb1", "F": "F1", "C": "C2", "Gm": "G1", "A": "A1", "Asus": "A1"}
    pat_b = [(0.0, 0, 0.42, 1.0), (0.5, 0, 0.42, 0.82), (1.0, 12, 0.42, 0.88), (1.5, 0, 0.42, 0.82),
             (2.0, 0, 0.42, 0.95), (2.5, 7, 0.42, 0.85), (3.0, 12, 0.42, 0.9), (3.5, 0, 0.42, 0.8)]
    for beat0, ch, _dur in [(32, "Dm", 8), (40, "Bb", 8), (48, "F", 8), (56, "C", 8)]:
        f0 = midi_to_hz(_n(bass_roots[ch]))
        for b, semi, gate_b, g in pat_b:
            for bar in range(2):
                f = f0 * 2.0 ** (semi / 12.0)
                y = pulse_bass_note(f, gate_b * m.beat_s, cutoff=430.0, sub_mix=0.66, decay=0.07, sustain=0.55)
                m.at("bass", beat0 + bar * 4 + b, y, 0.43 * g)
    # C: daha parlak, daha guclu sekizlik bas; D-C-Bb-A inis hatti
    pat_c = [(0.0, 0, 0.42, 1.0), (0.5, 0, 0.40, 0.85), (1.0, 12, 0.40, 0.92), (1.5, 0, 0.40, 0.85),
             (2.0, 7, 0.40, 0.9), (2.5, 0, 0.40, 0.85), (3.0, 12, 0.40, 0.95), (3.5, 7, 0.40, 0.86)]
    bass_c = {64: "D2", 68: "C2", 72: "Bb1", 76: "A1", 80: "D2", 84: "C2", 88: "Bb1", 92: "A1"}
    for beat0, note in bass_c.items():
        f0 = midi_to_hz(_n(note))
        for b, semi, gate_b, g in pat_c:
            f = f0 * 2.0 ** (semi / 12.0)
            y = pulse_bass_note(f, gate_b * m.beat_s, cutoff=620.0, sub_mix=0.60, decay=0.085, sustain=0.58)
            m.at("bass", beat0 + b, y, 0.46 * g)

    # --- arp / pluck / bell -------------------------------------------------
    arp_idx_a = [0, 1, 2, 3, 4, 3, 2, 1]
    arp_idx_b = [0, 2, 3, 1, 2, 4, 3, 2, 5, 4, 3, 2, 3, 1, 2, 4]
    arp_idx_c = [0, 2, 4, 3, 1, 2, 4, 5, 3, 4, 2, 3, 1, 2, 4, 3]
    # A: ilk 4 bar sadece canli bell motifi; 4-7 yumusak sekizlik arp
    bell_motif = [(0.0, 3), (1.5, 4), (2.5, 2), (4.0, 3), (5.5, 4), (6.5, 5)]
    for beat0, dur, ch, sec_name in plan[:5]:
        if ch == "Asus":
            continue
        for off, idx in bell_motif:
            if off >= dur:
                continue
            note = ARP[ch][idx]
            add_bell(m, beat0 + off, note, gain=0.23, pan=(-0.28 if idx % 2 else 0.28), dur_s=2.8,
                     ratio=3.5, index=1.8, decay=0.95, rev="rev_send", rev_gain=0.55, dly="dly_in",
                     dly_gain=0.42, cache=cache)
    # A bars 4-7: soft 8th arp (beats 16..31)
    for bar in range(4, 8):
        beat0 = bar * 4
        ch = "Gm" if bar < 6 else ("Asus" if bar == 6 else "A")
        for j in range(8):
            idx = arp_idx_a[j]
            add_pluck(m, beat0 + j * 0.5, ARP[ch][idx], 0.5, 2400.0, 0.17, 0.22, pan=(-0.35 if j % 2 else 0.35),
                      rev="rev_send", rev_gain=0.35, dly="dly_in", dly_gain=0.3, cache=cache)
    # B: 16lik arp
    for beat0, dur, ch, sec_name in plan[5:9]:
        for bar in range(2):
            for j in range(16):
                idx = arp_idx_b[j]
                if j in (7, 15) and bar == 1:
                    idx = 5
                add_pluck(m, beat0 + bar * 4 + j * 0.25, ARP[ch][idx], 0.5, 3000.0, 0.14,
                          (0.30 if j % 4 == 0 else 0.24), pan=(-0.42 if j % 2 else 0.42), rev="rev_send",
                          rev_gain=0.30, dly="dly_in", dly_gain=0.34, cache=cache)
    # C: 16lik parlak arp (oktav yukarida), her akor 1 bar
    for beat0, dur, ch, sec_name in plan[9:]:
        for j in range(16):
            idx = arp_idx_c[j]
            note = ARP[ch][idx] + (12 if ch in ("Dm", "A", "Bb", "C") else 0)
            add_pluck(m, beat0 + j * 0.25, note, 0.52, 3700.0, 0.13, (0.31 if j % 4 == 0 else 0.24),
                      pan=(-0.45 if j % 2 else 0.45), rev="rev_send", rev_gain=0.30, dly="dly_in",
                      dly_gain=0.36, cache=cache, mix_sq=0.42)
        # aksan bell
        for off, idx in ((0.0, 4), (2.0, 5)):
            add_bell(m, beat0 + off, ARP[ch][idx] + (12 if idx < 5 else 0), gain=0.16, pan=(-0.2 if off else 0.2),
                     dur_s=2.2, ratio=3.5, index=1.6, decay=0.7, rev="rev_send", rev_gain=0.5,
                     dly="dly_in", dly_gain=0.35, cache=cache)
    # B girisinde de seyrek bell
    for beat0, dur, ch, sec_name in plan[5:9]:
        add_bell(m, beat0, ARP[ch][4], gain=0.16, pan=0.15, dur_s=2.6, decay=0.9, rev="rev_send",
                 rev_gain=0.5, dly="dly_in", dly_gain=0.36, cache=cache)

    # --- davullar -----------------------------------------------------------
    soft_kick = drum_kick(dur=0.55, f_start=132.0, f_end=45.0, pitch_tau=0.055, amp_tau=0.20, click=0.12, drive=1.35)
    main_kick = drum_kick(dur=0.46, f_start=152.0, f_end=47.0, pitch_tau=0.042, amp_tau=0.16, click=0.26, drive=1.65)
    clap = norm_peak(drum_clap(dur=0.30), 0.95)
    snare = norm_peak(drum_snare(dur=0.28, tone=184.0, seed=15), 0.95)
    hat_closed = norm_peak(drum_hat(dur=0.075, decay=0.024, cutoff=7400.0, seed=91), 0.9)
    hat_soft = norm_peak(drum_hat(dur=0.06, decay=0.018, cutoff=8200.0, seed=92, metallic=0.2), 0.9)
    hat_open = norm_peak(drum_hat(dur=0.30, decay=0.105, cutoff=6800.0, seed=93, metallic=0.3), 0.9)
    crash = drum_crash(dur=2.6, decay=0.62, seed=171)
    toms = [norm_peak(drum_tom(freq=f, dur=0.34, tau=0.11, seed=200 + i), 0.95) for i, f in enumerate((160.0, 132.0, 108.0, 88.0))]

    def kick_at(beat, gain, sample=None):
        m.at("drums", beat, main_kick if sample is None else sample, gain)

    # A bolumu: yumusak kalp atisi
    for bar in range(0, 4):
        kick_at(bar * 4, 0.62, soft_kick)
    for bar in range(4, 8):
        kick_at(bar * 4, 0.68, soft_kick)
        kick_at(bar * 4 + 2, 0.42, soft_kick)
        if bar >= 6:
            kick_at(bar * 4 + 3.5, 0.28, soft_kick)
        for j in range(16):
            accent = 0.12 if j % 4 == 2 else (0.065 if j % 2 == 1 else 0.035)
            m.at("drums", bar * 4 + j * 0.25, hat_soft, accent, 0.12 if j % 2 else -0.12)
    # B: dortluk kick + clap + ofset hats
    for bar in range(8, 16):
        beat0 = bar * 4
        for q in range(4):
            kick_at(beat0 + q, 0.82)
        for q in (1, 3):
            m.at("drums", beat0 + q, clap, 0.36, 0.05)
            m.at("rev_send", beat0 + q, clap, 0.36 * 0.26, 0.05)
        for j in range(16):
            if j % 4 == 2:
                m.at("drums", beat0 + j * 0.25, hat_closed, 0.19, 0.15 if (j // 2) % 2 else -0.12)
                if bar >= 12:
                    m.at("drums", beat0 + j * 0.25, hat_open, 0.085, 0.15)
            elif j % 2 == 1:
                m.at("drums", beat0 + j * 0.25, hat_soft, 0.075, -0.18)
            else:
                m.at("drums", beat0 + j * 0.25, hat_soft, 0.045, 0.08)
    # B sonu: trampet/tom dolgusu
    for i, (off, g) in enumerate(((3.0, 0.24), (3.25, 0.3), (3.5, 0.36), (3.75, 0.42))):
        m.at("drums", 15 * 4 + off, toms[i], g, 0.25 - i * 0.12)
        m.at("rev_send", 15 * 4 + off, toms[i], g * 0.2, 0.1)
    m.at("drums", 15 * 4 + 3.75, snare, 0.28, 0.0)
    # C: tam enerji
    for bar in range(16, 24):
        beat0 = bar * 4
        for q in range(4):
            kick_at(beat0 + q, 0.92)
        if bar in (19, 23):
            kick_at(beat0 + 3.5, 0.55)
        for q in (1, 3):
            m.at("drums", beat0 + q, clap, 0.46, 0.04)
            m.at("drums", beat0 + q, snare, 0.25, -0.04)
            m.at("rev_send", beat0 + q, clap, 0.46 * 0.30, 0.04)
        for j in range(16):
            if j % 4 == 2:
                m.at("drums", beat0 + j * 0.25, hat_closed, 0.20, 0.16 if (j // 2) % 2 else -0.14)
                m.at("drums", beat0 + j * 0.25, hat_open, 0.12, 0.16)
            elif j % 2 == 1:
                m.at("drums", beat0 + j * 0.25, hat_soft, 0.10, -0.2)
            else:
                m.at("drums", beat0 + j * 0.25, hat_soft, 0.06, 0.1)
    # gecis dolgulari
    for i, (off, g) in enumerate(((3.25, 0.3), (3.5, 0.38), (3.75, 0.46))):
        m.at("drums", 19 * 4 + off, toms[i + 1], g, 0.15)
    for i, (off, g) in enumerate(((3.0, 0.3), (3.25, 0.36), (3.5, 0.42), (3.75, 0.5))):
        m.at("drums", 23 * 4 + off, toms[i], g, 0.18 - i * 0.1)
        m.at("rev_send", 23 * 4 + off, toms[i], g * 0.22, 0.0)
    # crash / swell / riser / impact
    for beat, g in ((0, 0.60), (32, 0.34), (64, 0.46), (80, 0.30)):
        m.at("fx", beat, crash, g, 0.0)
        m.at("rev_send", beat, crash, g * 0.25, 0.0)
    for end_beat, dur_beats, g in ((32, 4, 0.42), (64, 8, 0.62), (96, 8, 0.58)):
        y = fx_swell(dur=dur_beats * m.beat_s, seed=29 + end_beat, cutoff=6200.0)
        m.at("fx", end_beat - dur_beats, y, g)
    for end_beat, dur_beats, g in ((64, 8, 0.42), (96, 8, 0.40)):
        y = fx_riser(dur=dur_beats * m.beat_s, seed=41 + end_beat, bright=0.85)
        m.at("fx", end_beat - dur_beats, y, g)
        m.at("rev_send", end_beat - dur_beats, y, g * 0.18)
    imp = fx_impact(dur=2.8, seed=23)
    m.at("fx", 0, imp, 0.62)
    m.at("fx", 64, imp, 0.34)

    # --- dongu icinde gonderimler, delay, reverb ----------------------------
    send = m.bus("rev_send")
    dly_out = pingpong_circular(m.bus("dly_in"), int(round(0.75 * m.beat_s * SR)), feedback=0.40, taps=5)
    # delay cikisinin bir kismi da reverb'e
    rev = reverb_circular(send + dly_out * 0.22, make_hall_ir(duration=3.4, decay=1.55, damp=4800.0, predelay=0.024, seed=31))

    sc_pad = sc_gain(m.L, bpm, 0.17, 0.26)
    sc_bass = sc_gain(m.L, bpm, 0.20, 0.24)
    sc_arp = sc_gain(m.L, bpm, 0.12, 0.22)
    mix = (
        m.bus("pad") * 0.86 * sc_pad
        + m.bus("shimmer") * 0.72 * sc_pad
        + m.bus("bass") * sc_bass
        + m.bus("arp") * sc_arp
        + m.bus("bells") * sc_gain(m.L, bpm, 0.06, 0.22)
        + m.bus("drums")
        + m.bus("fx")
        + dly_out * 0.72
        + rev * 0.95
    )
    # A (giris) daha sessiz ve ferah; B'de yukselir, C'de tam enerji; dongu sonunda yumusak iniÅŸ
    mix = apply_ride(m, mix, -3.6, [(32.0, 2.1, 1.2), (64.0, 1.5, 0.8), (96.0, -3.6, 1.0)])
    target_peak_db = -1.0
    info = {"name": "menu_theme", "bpm": bpm, "bars": bars, "loop": True, "key": "D minor"}
    return mix, info, target_peak_db


def _n(name: str) -> int:
    from synth_core import note_to_midi
    return note_to_midi(name)


# ---------------------------------------------------------------------------
# 2) RACE THEME -- "Full Throttle Grid" (E minor, 128 BPM, 32 bar)
# ---------------------------------------------------------------------------


def build_race() -> tuple[np.ndarray, dict]:
    bpm, bars = 128.0, 32
    m = Mix(bpm, bars, loop=True)
    rng = np.random.default_rng(12801)
    cache: dict = {}

    # 32 bar: A (0-7 groove) | B (8-15 + lead) | lift/build (16-19) | drop (20-23) | C (24-31 full)
    # Akorlar her bar: Em C G D
    cycle = ["Em", "C7", "G", "D"]
    def chord_at(bar):
        return cycle[bar % 4]
    # breakdown: bars 16-19 -> Em, C7, G, D (16-17 yumusak, 18-19 yukselis)
    section = {}
    for bar in range(0, 8):
        section[bar] = "A"
    for bar in range(8, 16):
        section[bar] = "B"
    for bar in range(16, 20):
        section[bar] = "L"
    for bar in range(20, 24):
        section[bar] = "X"
    for bar in range(24, 32):
        section[bar] = "C"

    # --- pad ----------------------------------------------------------------
    for bar in range(32):
        s = section[bar]
        ch = chord_at(bar)
        beat0 = bar * 4
        if s == "A":
            add_pad(m, beat0, 4.0, ch, gain=0.62, cutoff=1900.0, attack=0.08, release_s=0.55, voices=5,
                    detune=15.0, rng=rng, send="rev_send", send_gain=0.24)
        elif s == "B":
            add_pad(m, beat0, 4.0, ch, gain=0.52, cutoff=2400.0, attack=0.06, release_s=0.45, voices=5,
                    detune=15.0, rng=rng, send="rev_send", send_gain=0.24)
        elif s == "L":
            # breakdown: 2 bar uzun akor (Em, C) sonra G, D yukselis
            if bar in (16, 18):
                add_pad(m, beat0, 8.0, ch, gain=0.82 if bar == 16 else 0.76, cutoff=1500.0 if bar == 16 else 2500.0,
                        attack=0.5, release_s=1.4, voices=7, detune=16.0, rng=rng, send="rev_send", send_gain=0.42)
        else:
            add_pad(m, beat0, 4.0, ch, gain=0.62, cutoff=2950.0 if s == "X" else 2750.0, attack=0.05,
                    release_s=0.42, voices=5, detune=16.0, rng=rng, send="rev_send", send_gain=0.22)
    # oktav shimmer (drop ve C bolumu)
    for bar in list(range(20, 24)) + list(range(24, 32)):
        ch = chord_at(bar)
        add_pad(m, bar * 4, 4.0, ch, gain=0.26, cutoff=5600.0, attack=0.12, release_s=0.5, voices=5,
                detune=18.0, rng=rng, transpose=12, send="rev_send", send_gain=0.4, target="shimmer")

    # --- bass: 16lik yuvarlanan bas ------------------------------------------
    root_map = {"Em": "E1", "C7": "C1", "G": "G1", "D": "D1"}
    # E1=28 (41 Hz) dusuk; E2 kullanip octave ile zenginlestir
    root_map = {"Em": "E2", "C7": "C2", "G": "G2", "D": "D2"}
    bass_pat = [(0, 0, 0.9), (0.25, 0, 0.8), (0.5, 12, 0.86), (0.75, 0, 0.8),
                (1.0, 0, 0.9), (1.25, 7, 0.82), (1.5, 12, 0.88), (1.75, 0, 0.8),
                (2.0, 0, 0.92), (2.25, 0, 0.8), (2.5, 12, 0.86), (2.75, 0, 0.8),
                (3.0, 0, 0.9), (3.25, 7, 0.84), (3.5, 12, 0.9), (3.75, 19 if False else 12, 0.82)]
    for bar in range(32):
        s = section[bar]
        if s == "L" and bar in (16, 17):
            # breakdown ilk 2 bar: uzun sub + hafif 8lik bas
            ch = chord_at(bar)
            f0 = midi_to_hz(_n(root_map[ch]))
            y = sub_note(f0, 4.0 * m.beat_s - 0.1, attack=0.05, release=0.3, sustain=0.8)
            m.at("bass", bar * 4, y, 0.40)
            for j in range(8):
                f = f0 * 2.0 ** ((12 if j in (2, 6) else 0) / 12.0)
                y = pulse_bass_note(f, 0.36 * m.beat_s, cutoff=330.0, sub_mix=0.7, decay=0.07, sustain=0.5)
                m.at("bass", bar * 4 + j * 0.5, y, 0.30 * (0.85 if j % 2 else 1.0))
            continue
        if s == "L" and bar == 18:
            # yukselis: sekizlikler, filtre aciliyor
            f0 = midi_to_hz(_n(root_map[chord_at(bar)]))
            for j in range(8):
                f = f0 * 2.0 ** ((12 if j % 4 == 2 else 0) / 12.0)
                y = pulse_bass_note(f, 0.40 * m.beat_s, cutoff=450.0 + j * 35.0, sub_mix=0.65, decay=0.08, sustain=0.55)
                m.at("bass", bar * 4 + j * 0.5, y, 0.32 + j * 0.006)
            continue
        if s == "L" and bar == 19:
            # bar 19: 16lik roll, yukselen enerji
            f0 = midi_to_hz(_n(root_map[chord_at(bar)]))
            for j in range(16):
                semi = 12 if j % 4 == 2 else 0
                f = f0 * 2.0 ** (semi / 12.0)
                y = pulse_bass_note(f, 0.21 * m.beat_s, cutoff=520.0 + j * 28.0, sub_mix=0.55, decay=0.06, sustain=0.6)
                m.at("bass", bar * 4 + j * 0.25, y, 0.26 + j * 0.010)
            continue
        ch = chord_at(bar)
        f0 = midi_to_hz(_n(root_map[ch]))
        g_bus = 0.44 if s in ("A", "B") else 0.48
        cut = 500.0 if s in ("A", "B") else 720.0
        for b, semi, g in bass_pat:
            f = f0 * 2.0 ** (semi / 12.0)
            gate = 0.205 if (b * 4) % 2 == 0 else 0.18
            y = pulse_bass_note(f, gate * m.beat_s, cutoff=cut, sub_mix=0.56, decay=0.055, sustain=0.6, release=0.035)
            m.at("bass", bar * 4 + b, y, g_bus * g * (1.0 if b * 4 % 4 == 0 else 0.9))

    # --- arp / stab ---------------------------------------------------------
    arp_pat_a = [0, 2, 4, 2, 3, 5, 4, 2, 0, 2, 4, 2, 5, 4, 3, 2]
    arp_pat_b = [0, 3, 4, 2, 5, 4, 3, 1, 2, 4, 5, 3, 4, 2, 3, 5]
    for bar in range(32):
        s = section[bar]
        ch = chord_at(bar)
        beat0 = bar * 4
        tones = ARP[ch]
        if s == "L" and bar in (16, 17):
            # seyrek, yuksek arp (8lik)
            for j in range(8):
                note = tones[[0, 2, 4, 3, 5, 4, 2, 3][j]] + 12
                add_pluck(m, beat0 + j * 0.5, note, 0.6, 2300.0 if bar == 16 else 2900.0, 0.18,
                          0.24 + (0.04 if bar == 17 else 0.0), pan=(-0.4 if j % 2 else 0.4), rev="rev_send",
                          rev_gain=0.40, dly="dly_in", dly_gain=0.40, cache=cache)
            continue
        if s == "L" and bar in (18, 19):
            # 16lik tirmanis
            for j in range(16):
                idx = arp_pat_b[j] if bar == 18 else arp_pat_a[(j + 4) % 16]
                note = tones[idx] + 12
                add_pluck(m, beat0 + j * 0.25, note, 0.45, 2400.0 + (j + (bar - 18) * 16) * 60.0, 0.12,
                          0.20 + 0.10 * (j / 16.0) + 0.08 * (bar - 18), pan=(-0.45 if j % 2 else 0.45),
                          rev="rev_send", rev_gain=0.30, dly="dly_in", dly_gain=0.32, cache=cache)
            continue
        pat = arp_pat_b if s in ("B", "C") else arp_pat_a
        for j in range(16):
            idx = pat[j]
            note = tones[idx] + (12 if (s in ("X", "C") or (s == "B" and j % 8 >= 4)) else 0)
            cutoff = 3300.0 if s == "A" else 3800.0
            g = (0.27 if j % 4 == 0 else 0.21) * (0.92 if s == "A" else 1.0)
            if s == "B":
                g *= 0.88
            add_pluck(m, beat0 + j * 0.25, note, 0.5, cutoff, 0.125, g, pan=(-0.48 if j % 2 else 0.48),
                      rev="rev_send", rev_gain=0.26, dly="dly_in", dly_gain=0.33, cache=cache, mix_sq=0.38)

    # --- lead (B: bars 8-15, C: bars 24-31) ---------------------------------
    # (bar offset, note, start beat, duration beats)
    lead_a = [
        # Em
        [("B4", 0.0, 0.5), ("E5", 0.5, 0.5), ("D5", 1.0, 0.75), ("B4", 1.75, 0.25), ("G4", 2.0, 0.5), ("B4", 2.5, 0.5), ("D5", 3.0, 0.9)],
        # C
        [("C5", 0.0, 0.5), ("E5", 0.5, 0.5), ("G5", 1.0, 0.75), ("E5", 1.75, 0.25), ("D5", 2.0, 0.5), ("E5", 2.5, 0.5), ("G5", 3.0, 0.9)],
        # G
        [("D5", 0.0, 0.5), ("G5", 0.5, 0.5), ("A5", 1.0, 0.75), ("G5", 1.75, 0.25), ("D5", 2.0, 0.5), ("B4", 2.5, 0.5), ("D5", 3.0, 0.9)],
        # D
        [("A4", 0.0, 0.5), ("D5", 0.5, 0.5), ("F#5", 1.0, 0.75), ("E5", 1.75, 0.25), ("D5", 2.0, 0.5), ("A4", 2.5, 0.5), ("D5", 3.0, 0.9)],
    ]
    lead_b = [
        # Em (yuksek varyasyon)
        [("B4", 0.0, 0.5), ("E5", 0.5, 0.5), ("G5", 1.0, 0.5), ("F#5", 1.5, 0.25), ("E5", 1.75, 0.25), ("D5", 2.0, 0.5), ("B4", 2.5, 0.5), ("D5", 3.0, 0.5), ("E5", 3.5, 0.45)],
        [("C5", 0.0, 0.5), ("E5", 0.5, 0.5), ("G5", 1.0, 0.75), ("A5", 1.75, 0.25), ("G5", 2.0, 0.5), ("E5", 2.5, 0.5), ("D5", 3.0, 0.5), ("E5", 3.5, 0.45)],
        [("D5", 0.0, 0.5), ("G5", 0.5, 0.5), ("B5", 1.0, 0.75), ("A5", 1.75, 0.25), ("G5", 2.0, 0.5), ("D5", 2.5, 0.5), ("B4", 3.0, 0.5), ("D5", 3.5, 0.45)],
        [("A4", 0.0, 0.5), ("D5", 0.5, 0.5), ("F#5", 1.0, 0.75), ("A5", 1.75, 0.25), ("F#5", 2.0, 0.5), ("E5", 2.5, 0.5), ("D5", 3.0, 1.2)],
    ]
    for bar_base in (8, 24):
        for bar in range(bar_base, bar_base + 8):
            phrase = lead_b if (bar - bar_base) >= 4 else lead_a
            for note, off, dur in phrase[(bar - bar_base) % 4]:
                midi = _n(note)
                # C bolumunde son 4 bar bir oktav yuksege cikarmak yerine hafif suslemeli varyasyon
                add_lead(m, bar * 4 + off, dur, midi, gain=0.44 if bar_base == 8 else 0.50, pan=0.0,
                         cutoff=4200.0 if bar_base == 8 else 4700.0, vibrato_cents=9.0, cache=cache)
                # harmonik ikinci ses (uzun notalarda besli/oktav)
                if dur >= 0.7:
                    harm = _n(note) + (7 if note in ("D5", "E5", "G5", "A5", "B4", "F#5") else 0)
                    add_lead(m, bar * 4 + off, dur, harm - 12, gain=0.15, pan=0.22, cutoff=3000.0,
                             vibrato_cents=6.0, cache=cache)
                # lead'i delay ve reverb'e gonder
                # (lead bus'ini sonradan ayirip gonderiyoruz: asagida)
    # C bolumunde lead'e ek aksan: kisa paralel ust sesler icin ek gonderim bus'i
    # Lead bus'ini kopyalayip send'e ekle (reverb/delay miktari kontrollu)
    m.at("dly_in", 0.0, m.bus("lead") * 0.0, 1.0)  # no-op (bus'un var olmasini garanti eder)
    dly_in_buf = m.bus("dly_in") + np.roll(m.bus("lead"), 0, axis=0) * 0.30
    rev_send_total = m.bus("rev_send") + m.bus("lead") * 0.24

    # --- davullar -----------------------------------------------------------
    kick = norm_peak(drum_kick(dur=0.42, f_start=172.0, f_end=48.0, pitch_tau=0.032, amp_tau=0.135, click=0.42, drive=2.0), 1.0)
    kick_soft = norm_peak(drum_kick(dur=0.42, f_start=150.0, f_end=46.0, pitch_tau=0.04, amp_tau=0.15, click=0.22, drive=1.6), 1.0)
    clap = norm_peak(drum_clap(dur=0.30), 0.95)
    snare = norm_peak(drum_snare(dur=0.26, tone=196.0, noise_mix=0.8, decay=0.08, seed=25), 0.95)
    hat_c = norm_peak(drum_hat(dur=0.06, decay=0.022, cutoff=7800.0, seed=101, metallic=0.25), 0.9)
    hat_o = norm_peak(drum_hat(dur=0.26, decay=0.085, cutoff=7000.0, seed=103, metallic=0.32), 0.9)
    ride = norm_peak(drum_hat(dur=0.5, decay=0.17, cutoff=6400.0, seed=105, metallic=0.5), 0.85)
    crash = drum_crash(dur=2.4, decay=0.55, seed=173)
    toms = [norm_peak(drum_tom(freq=f, dur=0.32, tau=0.105, seed=300 + i), 0.95) for i, f in enumerate((175.0, 142.0, 112.0, 90.0))]

    def add_k(clk, beat, gain, sample=None, rev=0.0):
        m.at("drums", beat, kick if sample is None else sample, gain)
        if rev > 0:
            m.at("rev_send", beat, kick if sample is None else sample, gain * rev)

    for bar in range(32):
        s = section[bar]
        beat0 = bar * 4
        if s in ("A", "B", "X", "C"):
            for q in range(4):
                add_k(kick, beat0 + q, 0.92 if s in ("X", "C") else 0.86, rev=0.03)
            # clap + snare katmani 2 ve 4
            for q in (1, 3):
                m.at("drums", beat0 + q, clap, 0.46, 0.06)
                m.at("drums", beat0 + q, snare, 0.36, -0.05)
                m.at("rev_send", beat0 + q, clap, 0.46 * 0.26, 0.06)
                m.at("rev_send", beat0 + q, snare, 0.36 * 0.14, -0.05)
            if s == "A" and bar < 4:
                # ilk 4 bar: daha seyrek hats, giris hissi
                for q in (0, 1, 2, 3):
                    for sub in (0.0, 0.25, 0.5, 0.75):
                        j = q * 4 + int(sub * 4)
                        if sub == 0.5:
                            m.at("drums", beat0 + q + sub, hat_o, 0.16, 0.1)
                        elif sub == 0.25 or sub == 0.75:
                            m.at("drums", beat0 + q + sub, hat_c, 0.065, -0.15)
                        else:
                            m.at("drums", beat0 + q + sub, hat_c, 0.055, 0.1)
                continue
            for j in range(16):
                q, sub = divmod(j, 4)
                if sub == 2:
                    m.at("drums", beat0 + j * 0.25, hat_o, 0.18 if s in ("A", "B") else 0.21, 0.12)
                    m.at("drums", beat0 + j * 0.25, hat_c, 0.085, 0.12)
                elif sub in (1, 3):
                    m.at("drums", beat0 + j * 0.25, hat_c, 0.11, -0.2)
                else:
                    m.at("drums", beat0 + j * 0.25, hat_c, 0.075, 0.16)
            if s in ("B", "X", "C"):
                for q in (0, 1, 2, 3):
                    m.at("drums", beat0 + q, ride, 0.085 if s == "B" else 0.105, 0.3)
            # trampet rulosu / gecis dolgulari
            if s == "A" and bar == 7:
                for j in range(4):
                    m.at("drums", beat0 + 3.0 + j * 0.25, snare, 0.28 + j * 0.06, 0.0)
            if s == "B" and bar == 15:
                for j in range(4):
                    m.at("drums", beat0 + 3.0 + j * 0.25, snare, 0.30 + j * 0.07, 0.0)
                for i, (off, g) in enumerate(((3.25, 0.3), (3.5, 0.38), (3.75, 0.46))):
                    m.at("drums", beat0 + off, toms[i], g, 0.15 - i * 0.1)
            if s == "C" and bar in (27, 31):
                for i, (off, g) in enumerate(((3.0, 0.30), (3.25, 0.36), (3.5, 0.42), (3.75, 0.5))):
                    m.at("drums", beat0 + off, toms[i], g, 0.18 - i * 0.1)
                    m.at("rev_send", beat0 + off, toms[i], g * 0.18, 0.0)
        elif s == "L":
            if bar == 16:
                # yumusak giris: yarim zamanli kick ve clap
                add_k(kick_soft, beat0, 0.62, rev=0.04)
                add_k(kick_soft, beat0 + 2.0, 0.52, rev=0.04)
                m.at("rev_send", beat0 + 1.0, clap, 0.26 * 0.5, 0.0)
            elif bar == 17:
                add_k(kick_soft, beat0, 0.68, rev=0.04)
                add_k(kick_soft, beat0 + 1.0, 0.5, rev=0.04)
                add_k(kick_soft, beat0 + 2.0, 0.62, rev=0.04)
                add_k(kick_soft, beat0 + 3.0, 0.5, rev=0.04)
                m.at("drums", beat0 + 1.0, clap, 0.2, 0.0)
                m.at("drums", beat0 + 3.0, clap, 0.24, 0.0)
                for q in range(8):
                    m.at("drums", beat0 + q * 0.5, hat_c, 0.055, 0.1)
            elif bar == 18:
                for q in range(4):
                    add_k(kick, beat0 + q, 0.72)
                for q in (1, 3):
                    m.at("drums", beat0 + q, snare, 0.28, -0.05)
                for j in range(16):
                    m.at("drums", beat0 + j * 0.25, hat_c, 0.05 + j * 0.005, 0.1 if j % 2 else -0.1)
            elif bar == 19:
                # build: kick her vurusta + 16lik trampet rulosu (yumusaktan gucluye) + tom
                for q in range(4):
                    add_k(kick, beat0 + q, 0.80 + q * 0.03)
                for j in range(16):
                    m.at("drums", beat0 + j * 0.25, snare, 0.12 + j * 0.024, -0.03)
                    m.at("rev_send", beat0 + j * 0.25, snare, (0.12 + j * 0.024) * 0.22, 0.0)
                for j in range(8):
                    m.at("drums", beat0 + 2.0 + j * 0.25, toms[min(j // 2, 3)], 0.24 + j * 0.035, 0.2 - j * 0.05)
    # crash / riser / impact / swell
    for beat, g in ((0, 0.42), (32, 0.38), (80, 0.55), (96, 0.44), (112, 0.30)):
        m.at("fx", beat, crash, g, 0.0)
        m.at("rev_send", beat, crash, g * 0.22, 0.0)
    # 16-20 arasi (breakdown basi ile drop arasi) riser: bar 18-20 = 2 bar = 8 beat = 3.75 s
    y = fx_riser(dur=8 * m.beat_s, seed=311, bright=1.0)
    m.at("fx", 72.0, y, 0.52)
    m.at("rev_send", 72.0, y, 0.52 * 0.15)
    # 30-32 arasi turnaround riser: 4 bar kisa? 2 bar = 8 beat
    y = fx_riser(dur=8 * m.beat_s, seed=317, bright=0.85)
    m.at("fx", 120.0, y, 0.34)
    m.at("rev_send", 120.0, y, 0.34 * 0.15)
    # downlifter / impact at drops
    imp = fx_impact(dur=2.4, seed=227)
    m.at("fx", 0.0, imp, 0.36)
    m.at("fx", 80.0, imp, 0.55)
    m.at("fx", 96.0, imp, 0.36)
    # swell into drop
    y = fx_swell(dur=4 * m.beat_s, seed=333, cutoff=6800.0)
    m.at("fx", 76.0, y, 0.48)

    # --- karistirma ---------------------------------------------------------
    dly_out = pingpong_circular(dly_in_buf, int(round(0.75 * m.beat_s * SR)), feedback=0.36, taps=4)
    rev = reverb_circular(rev_send_total + dly_out * 0.16, make_hall_ir(duration=2.4, decay=2.1, damp=5200.0, predelay=0.018, seed=41))
    sc_pad = sc_gain(m.L, bpm, 0.36, 0.23)
    sc_bass = sc_gain(m.L, bpm, 0.34, 0.20)
    sc_arp = sc_gain(m.L, bpm, 0.22, 0.20)
    # breakdown (bars 16-19 = beats 64-80) ve A girisi icin pad/bass ducking'i yumusat
    # (kick olmayan bolumlerde sidechain zayiflatilir; 64-72 beat yarim zaman)
    t_beat = (np.arange(m.L) / SR) / m.beat_s
    def region_env(a, b, fade=0.5):
        return np.clip((t_beat - a) / fade, 0, 1) * np.clip((b - t_beat) / fade, 0, 1)
    soft_region = region_env(64.0, 72.0, 0.5)  # breakdown ilk 2 bar: neredeyse sidechain yok
    sc_pad = sc_pad * (1.0 - soft_region[:, None]) + soft_region[:, None] * 1.0
    sc_bass = sc_bass * (1.0 - soft_region[:, None]) + soft_region[:, None] * 1.0
    mix = (
        m.bus("pad") * 0.80 * sc_pad
        + m.bus("shimmer") * 0.62 * sc_pad
        + m.bus("bass") * 0.98 * sc_bass
        + m.bus("arp") * sc_arp
        + m.bus("bells") * 1.0
        + m.bus("lead") * 1.0
        + m.bus("drums")
        + m.bus("fx")
        + dly_out * 0.72
        + rev * 0.95
    )
    # A -1.6 dB, B +0.8 dB, breakdown -2.5 dB, drop 0 dB, C 0 dB; dongu basina yumusak donus
    mix = apply_ride(m, mix, -1.6, [(32.0, 0.8, 1.0), (64.0, -1.7, 1.0), (80.0, 2.5, 0.5), (96.0, -1.6, 1.0)])
    info = {"name": "race_theme", "bpm": bpm, "bars": bars, "loop": True, "key": "E minor"}
    return mix, info, -1.0


# ---------------------------------------------------------------------------
# 3) TIME ATTACK THEME -- "Clockwork Apex" (C minor, 140 BPM, 24 bar)
# ---------------------------------------------------------------------------


def build_time_attack() -> tuple[np.ndarray, dict]:
    bpm, bars = 140.0, 24
    m = Mix(bpm, bars, loop=True)
    rng = np.random.default_rng(14007)
    cache: dict = {}
    # 24 bar = 3 x 8 bar; Andaluz: Cm Cm Bb Bb Ab Ab Gmaj Gmaj -> her 8 barda 4 akor x 2 bar
    cycle = [("Cm", 2), ("BbC", 2), ("Ab", 2), ("Gmaj", 2)]
    # bolumler: A bars 0-7 (ana ostinato), B bars 8-15 (+ lead, daha yogun), C bars 16-19 (break/build), D bars 20-23 (drop)
    def sec_of(bar):
        if bar < 8:
            return "A"
        if bar < 16:
            return "B"
        if bar < 20:
            return "C"
        return "D"

    # --- pad ----------------------------------------------------------------
    for cyc in range(3):
        base = cyc * 8
        for ch, nbars in cycle:
            beat0 = base * 4 + (0 if ch == "Cm" else (2 if ch == "BbC" else (4 if ch == "Ab" else 6))) * 4
            bk = beat0 // 4
            s = sec_of(bk)
            if s == "A":
                add_pad(m, beat0, nbars * 4.0, ch, gain=0.58, cutoff=1900.0, attack=0.10, release_s=0.5,
                        voices=5, detune=14.0, rng=rng, send="rev_send", send_gain=0.28)
            elif s == "B":
                add_pad(m, beat0, nbars * 4.0, ch, gain=0.56, cutoff=2350.0, attack=0.07, release_s=0.45,
                        voices=5, detune=15.0, rng=rng, send="rev_send", send_gain=0.28)
            elif s == "C":
                add_pad(m, beat0, nbars * 4.0, ch, gain=0.68 + 0.04 * (bk - 16), cutoff=1700.0 + (bk - 16) * 350.0,
                        attack=0.25 if bk == 16 else 0.10, release_s=0.8, voices=5, detune=16.0, rng=rng,
                        send="rev_send", send_gain=0.4)
            else:
                add_pad(m, beat0, nbars * 4.0, ch, gain=0.62, cutoff=2700.0, attack=0.06, release_s=0.45,
                        voices=5, detune=16.0, rng=rng, send="rev_send", send_gain=0.24)
    # D bolumunde oktav shimmer
    for bar in range(20, 24):
        ch = ["Cm", "BbC", "Ab", "Gmaj"][(bar % 8) // 2]
        add_pad(m, bar * 4, 4.0, ch, gain=0.25, cutoff=5400.0, attack=0.12, release_s=0.5, voices=5,
                detune=18.0, rng=rng, transpose=12, send="rev_send", send_gain=0.4, target="shimmer")

    # --- bass: 16lik ostinato -----------------------------------------------
    root_map = {"Cm": "C2", "BbC": "Bb1", "Ab": "Ab1", "Gmaj": "G1"}
    cycle8 = ["Cm", "Cm", "BbC", "BbC", "Ab", "Ab", "Gmaj", "Gmaj"]
    bass_pat = [(0, 0, 0.95), (0.25, 0, 0.8), (0.5, 12, 0.9), (0.75, 0, 0.8),
                (1.0, 0, 0.92), (1.25, 0, 0.8), (1.5, 7, 0.86), (1.75, 12, 0.82),
                (2.0, 0, 0.95), (2.25, 0, 0.8), (2.5, 12, 0.9), (2.75, 0, 0.8),
                (3.0, 0, 0.92), (3.25, 7, 0.84), (3.5, 12, 0.9), (3.75, 7, 0.82)]
    for bar in range(24):
        s = sec_of(bar)
        ch = cycle8[bar % 8]
        f0 = midi_to_hz(_n(root_map[ch]))
        if s == "C" and bar in (16, 17):
            # seyrek, uzun sub
            y = sub_note(f0, 3.85 * m.beat_s, attack=0.04, release=0.25, sustain=0.82)
            m.at("bass", bar * 4, y, 0.40)
            for j in range(4):
                f = f0 * 2.0 ** ((12 if j == 2 else 0) / 12.0)
                y = pulse_bass_note(f, 0.55 * m.beat_s, cutoff=360.0, sub_mix=0.68, decay=0.09, sustain=0.5)
                m.at("bass", bar * 4 + j * 1.0, y, 0.30)
            continue
        if s == "C" and bar in (18, 19):
            # build: 16lik roll, filtre aciliyor
            k = bar - 18
            for j in range(16):
                semi = 12 if j % 4 == 2 else (7 if j % 4 == 3 else 0)
                f = f0 * 2.0 ** (semi / 12.0)
                g = (0.26 + k * 0.03) * (0.75 + 0.3 * (j / 16.0))
                y = pulse_bass_note(f, 0.20 * m.beat_s, cutoff=480.0 + k * 130.0 + j * 14.0, sub_mix=0.6,
                                    decay=0.06, sustain=0.56, release=0.035)
                m.at("bass", bar * 4 + j * 0.25, y, g)
            continue
        g_bus = 0.44 if s in ("A", "B") else 0.48
        cut = 560.0 if s in ("A", "B") else 760.0
        for b, semi, g in bass_pat:
            f = f0 * 2.0 ** (semi / 12.0)
            gate = 0.205 if (round(b * 4) % 2 == 0) else 0.17
            y = pulse_bass_note(f, gate * m.beat_s, cutoff=cut, sub_mix=0.55, decay=0.055, sustain=0.58, release=0.035)
            m.at("bass", bar * 4 + b, y, g_bus * g * (1.0 if round(b * 4) % 4 == 0 else 0.9))

    # --- "saat" ostinatolari: 16lik parlak arp + 8lik tik-tak ----------------
    ost_a = [0, 2, 4, 2, 1, 3, 5, 3, 0, 2, 4, 2, 5, 4, 3, 2]
    ost_b = [0, 3, 4, 2, 5, 4, 3, 1, 2, 4, 5, 3, 4, 2, 3, 5]
    for bar in range(24):
        s = sec_of(bar)
        ch = cycle8[bar % 8]
        beat0 = bar * 4
        tones = ARP[ch]
        if s == "C" and bar in (16, 17):
            # filtreli, yarim tempoda ostinato: 8lik
            for j in range(8):
                idx = [0, 2, 4, 3, 5, 4, 2, 3][j]
                add_pluck(m, beat0 + j * 0.5, tones[idx], 0.55, 1900.0 if bar == 16 else 2400.0, 0.16,
                          0.25 if bar == 16 else 0.28, pan=(-0.42 if j % 2 else 0.42), rev="rev_send",
                          rev_gain=0.42, dly="dly_in", dly_gain=0.42, cache=cache)
            continue
        if s == "C" and bar in (18, 19):
            k = bar - 18
            for j in range(16):
                idx = ost_b[j] if k == 0 else ost_a[(j + 3) % 16]
                note = tones[idx] + 12
                add_pluck(m, beat0 + j * 0.25, note, 0.42, 2200.0 + k * 700.0 + j * 55.0, 0.11,
                          (0.22 + k * 0.07) * (0.8 + 0.3 * j / 16.0), pan=(-0.46 if j % 2 else 0.46),
                          rev="rev_send", rev_gain=0.30, dly="dly_in", dly_gain=0.34, cache=cache, mix_sq=0.45)
            continue
        pat = ost_b if s in ("B", "D") else ost_a
        for j in range(16):
            idx = pat[j]
            bright = s in ("B", "D")
            note = tones[idx] + (12 if bright and j % 8 >= 4 else 0)
            if s == "D":
                note = tones[idx] + (12 if j % 2 == 1 or idx >= 3 else 0)
            g = (0.27 if j % 4 == 0 else 0.21) * (0.96 if s == "A" else 1.0)
            add_pluck(m, beat0 + j * 0.25, note, 0.46, 3400.0 if bright else 3000.0, 0.115, g,
                      pan=(-0.48 if j % 2 else 0.48), rev="rev_send", rev_gain=0.26, dly="dly_in",
                      dly_gain=0.34, cache=cache, mix_sq=0.44)
        # saat tÄ±klamasÄ±: yuksek, kisa FM tik (8lik ofsetlerde, hafif pan)
        for j in range(8):
            tick = _tick_clock(1760.0 if j % 2 == 0 else 1318.5, 0.05)
            m.at("ticks", beat0 + j * 0.5 + 0.5, tick, 0.17 if s in ("A", "B") else 0.13,
                 -0.35 if j % 2 else 0.35)
            m.at("rev_send", beat0 + j * 0.5 + 0.5, tick, 0.05, 0.0)

    # --- lead (B bars 8-15 ve D bars 20-23) ---------------------------------
    # C minor: C D Eb F G Ab Bb; akorlar Cm Cm Bb Bb Ab Ab G Gmaj
    lead_cm = [
        [("G4", 0.0, 0.5), ("C5", 0.5, 0.5), ("Eb5", 1.0, 0.75), ("D5", 1.75, 0.25), ("C5", 2.0, 0.5), ("G4", 2.5, 0.5), ("Bb4", 3.0, 0.9)],
        [("G4", 0.0, 0.5), ("C5", 0.5, 0.5), ("Eb5", 1.0, 0.5), ("F5", 1.5, 0.5), ("G5", 2.0, 0.75), ("Eb5", 2.75, 0.25), ("D5", 3.0, 0.9)],
    ]
    lead_bb = [
        [("F4", 0.0, 0.5), ("Bb4", 0.5, 0.5), ("D5", 1.0, 0.75), ("C5", 1.75, 0.25), ("Bb4", 2.0, 0.5), ("F4", 2.5, 0.5), ("G4", 3.0, 0.9)],
        [("F4", 0.0, 0.5), ("Bb4", 0.5, 0.5), ("D5", 1.0, 0.5), ("F5", 1.5, 0.5), ("G5", 2.0, 0.75), ("F5", 2.75, 0.25), ("D5", 3.0, 0.9)],
    ]
    lead_ab = [
        [("Eb4", 0.0, 0.5), ("Ab4", 0.5, 0.5), ("C5", 1.0, 0.75), ("Bb4", 1.75, 0.25), ("Ab4", 2.0, 0.5), ("Eb4", 2.5, 0.5), ("G4", 3.0, 0.9)],
        [("Eb4", 0.0, 0.5), ("Ab4", 0.5, 0.5), ("C5", 1.0, 0.5), ("Eb5", 1.5, 0.5), ("F5", 2.0, 0.75), ("Eb5", 2.75, 0.25), ("C5", 3.0, 0.9)],
    ]
    lead_g = [
        [("D4", 0.0, 0.5), ("G4", 0.5, 0.5), ("B4", 1.0, 0.75), ("A4", 1.75, 0.25), ("G4", 2.0, 0.5), ("D4", 2.5, 0.5), ("G4", 3.0, 0.9)],
        [("B4", 0.0, 0.5), ("D5", 0.5, 0.5), ("E5", 1.0, 0.5), ("D5", 1.5, 0.5), ("B4", 2.0, 0.75), ("A4", 2.75, 0.25), ("G4", 3.0, 1.0)],
    ]
    for bar in range(8, 24):
        s = sec_of(bar)
        if s == "C":
            continue
        idx = (bar % 8) // 2
        phrase = [lead_cm, lead_bb, lead_ab, lead_g][idx]
        bars_in_pair = bar % 2
        for note, off, dur in phrase[bars_in_pair]:
            midi = _n(note)
            g = 0.44 if s == "B" else 0.52
            add_lead(m, bar * 4 + off, dur, midi, gain=g, pan=0.0, cutoff=4500.0 if s == "B" else 5000.0,
                     vibrato_hz=6.0, vibrato_cents=10.0, cache=cache)
            if dur >= 0.7:
                add_lead(m, bar * 4 + off + 0.02, dur, midi - 12, gain=g * 0.38, pan=0.2, cutoff=3200.0,
                         vibrato_cents=6.0, cache=cache)
    # C bolumunde yukselen alarm motifi (bar 18-19): 16lik notalar, transpose yukari
    alarm = ["G5", "Ab5", "G5", "Eb5", "F5", "G5", "Ab5", "Bb5", "C6", "Bb5", "Ab5", "G5", "Ab5", "Bb5", "C6", "D6",
             "Eb6", "D6", "C6", "Bb5", "Ab5", "G5", "F5", "Eb5", "F5", "G5", "Ab5", "Bb5", "C6", "D6", "Eb6", "G6"]
    for j, nt in enumerate(alarm):
        beat = 72.0 + j * 0.25  # bar 18 beat 72
        add_lead(m, beat, 0.22, _n(nt), gain=0.20 + 0.20 * (j / len(alarm)), pan=0.15 if j % 2 else -0.15,
                 cutoff=3200.0 + j * 75.0, vibrato_cents=4.0, release=0.08, cache=cache, square_mix=0.35)
        m.at("rev_send", beat, np.zeros(0), 0.0)
    # D bolumunde lead'e ust oktav parlaklik katan kisa yanit cumleleri (bar 22-23)
    for j, (nt, off, dur) in enumerate([("G5", 0.0, 0.25), ("B5", 0.25, 0.25), ("D6", 0.5, 0.5), ("B5", 1.0, 0.25), ("G5", 1.25, 0.25),
                                       ("D5", 1.5, 0.5), ("E5", 2.0, 0.25), ("G5", 2.25, 0.25), ("A5", 2.5, 0.25), ("B5", 2.75, 0.25),
                                       ("D6", 3.0, 0.45), ("E6", 3.5, 0.45)]):
        add_lead(m, 92.0 + off, dur, _n(nt), gain=0.26, pan=0.25, cutoff=5400.0, vibrato_cents=5.0,
                 release=0.1, cache=cache, square_mix=0.3)

    # --- davullar -----------------------------------------------------------
    kick = norm_peak(drum_kick(dur=0.38, f_start=182.0, f_end=50.0, pitch_tau=0.030, amp_tau=0.115, click=0.46, drive=2.2), 1.0)
    kick_soft = norm_peak(drum_kick(dur=0.42, f_start=152.0, f_end=47.0, pitch_tau=0.04, amp_tau=0.15, click=0.2, drive=1.6), 1.0)
    clap = norm_peak(drum_clap(dur=0.28, seed=71), 0.95)
    rim = norm_peak(drum_snare(dur=0.18, tone=320.0, noise_mix=0.45, decay=0.045, seed=27), 0.95)
    snare = norm_peak(drum_snare(dur=0.24, tone=205.0, noise_mix=0.82, decay=0.075, seed=29), 0.95)
    hat_c = norm_peak(drum_hat(dur=0.055, decay=0.020, cutoff=8000.0, seed=111, metallic=0.28), 0.9)
    hat_o = norm_peak(drum_hat(dur=0.22, decay=0.075, cutoff=7200.0, seed=113, metallic=0.34), 0.9)
    crash = drum_crash(dur=2.2, decay=0.5, seed=175)
    toms = [norm_peak(drum_tom(freq=f, dur=0.30, tau=0.10, seed=400 + i), 0.95) for i, f in enumerate((186.0, 150.0, 118.0, 94.0))]

    for bar in range(24):
        s = sec_of(bar)
        beat0 = bar * 4
        if s == "C" and bar in (16, 17):
            # sadece tik-tak + yumusak kick (1 ve 3), gergin bekleyis
            m.at("drums", beat0, kick_soft, 0.62)
            m.at("drums", beat0 + 2.0, kick_soft, 0.52)
            for j in range(16):
                m.at("drums", beat0 + j * 0.25, hat_c, 0.035 + 0.025 * (j % 4 == 2), 0.12 if j % 2 else -0.12)
            if bar == 17:
                for q in (1, 3):
                    m.at("drums", beat0 + q, rim, 0.26, 0.05)
                    m.at("rev_send", beat0 + q, rim, 0.07, 0.0)
            continue
        if s == "C" and bar in (18, 19):
            k = bar - 18
            for q in range(4):
                m.at("drums", beat0 + q, kick_soft, 0.70 + k * 0.06 + q * 0.015)
            for j in range(16):
                g = (0.11 if k == 0 else 0.16) + j * (0.012 if k == 0 else 0.018)
                m.at("drums", beat0 + j * 0.25, snare, g, -0.04 if j % 2 == 0 else 0.04)
                m.at("rev_send", beat0 + j * 0.25, snare, g * 0.24, 0.0)
            for j in range(8):
                m.at("drums", beat0 + 2.0 + j * 0.25, toms[min(j // 2, 3)], 0.22 + j * 0.04 + k * 0.04, 0.2 - j * 0.05)
            continue
        # A / B / D
        gk = 0.86 if s == "A" else (0.90 if s == "B" else 0.94)
        for q in range(4):
            m.at("drums", beat0 + q, kick, gk)
        # senkop: bazi barlarin sonunda ekstra kick
        if s == "D":
            m.at("drums", beat0 + 2.75, kick, 0.42)
            m.at("drums", beat0 + 3.5, kick, 0.52)
        elif s == "B" and bar % 2 == 1:
            m.at("drums", beat0 + 3.5, kick, 0.48)
        for q in (1, 3):
            m.at("drums", beat0 + q, clap, 0.42 if s == "A" else 0.46, 0.05)
            m.at("drums", beat0 + q, rim, 0.30, -0.04)
            if s != "A":
                m.at("drums", beat0 + q, snare, 0.26 if s == "B" else 0.32, -0.04)
            m.at("rev_send", beat0 + q, clap, 0.42 * 0.26, 0.05)
        for j in range(16):
            q, sub = divmod(j, 4)
            if sub == 2:
                m.at("drums", beat0 + j * 0.25, hat_o, 0.19 if s != "D" else 0.22, 0.12)
                m.at("drums", beat0 + j * 0.25, hat_c, 0.08, 0.12)
            elif sub in (1, 3):
                m.at("drums", beat0 + j * 0.25, hat_c, 0.115, -0.2)
                if s == "D":
                    m.at("drums", beat0 + j * 0.25 + 0.125, hat_c, 0.05, 0.2)
            else:
                m.at("drums", beat0 + j * 0.25, hat_c, 0.08, 0.15)
        # dolgular
        if bar == 7:
            for j in range(4):
                m.at("drums", beat0 + 3.0 + j * 0.25, snare, 0.28 + j * 0.06, 0.0)
        if bar == 15:
            for j in range(8):
                m.at("drums", beat0 + 2.0 + j * 0.25, snare, 0.2 + j * 0.045, 0.0)
                if j >= 4:
                    m.at("drums", beat0 + 2.0 + j * 0.25, toms[j - 4], 0.32, 0.1)
        if s == "D" and bar in (21, 23):
            for j in range(4):
                m.at("drums", beat0 + 3.0 + j * 0.25, toms[3 - j if bar == 23 else j], 0.30 + j * 0.05, 0.16 - j * 0.1)
                m.at("rev_send", beat0 + 3.0 + j * 0.25, toms[j], 0.07, 0.0)
    # crash / riser / impact
    for beat, g in ((0, 0.40), (32, 0.36), (64, 0.28), (80, 0.56), (96, 0.36)):
        m.at("fx", beat, crash, g, 0.0)
        m.at("rev_send", beat, crash, g * 0.22, 0.0)
    imp = fx_impact(dur=2.2, seed=229)
    m.at("fx", 0.0, imp, 0.38)
    m.at("fx", 80.0, imp, 0.50)
    y = fx_riser(dur=8 * m.beat_s, seed=347, bright=1.05)
    m.at("fx", 72.0, y, 0.55)
    m.at("rev_send", 72.0, y, 0.55 * 0.15)
    y = fx_riser(dur=4 * m.beat_s, seed=349, bright=0.8)
    m.at("fx", 92.0, y, 0.26)
    y = fx_swell(dur=4 * m.beat_s, seed=337, cutoff=7200.0)
    m.at("fx", 76.0, y, 0.45)

    # --- karistirma ---------------------------------------------------------
    lead_bus = m.bus("lead")
    dly_in = m.bus("dly_in") + lead_bus * 0.32
    dly_out = pingpong_circular(dly_in, int(round(0.75 * m.beat_s * SR)), feedback=0.36, taps=4)
    rev = reverb_circular(m.bus("rev_send") + lead_bus * 0.24 + dly_out * 0.15,
                          make_hall_ir(duration=2.2, decay=2.3, damp=5400.0, predelay=0.016, seed=47))
    sc_pad = sc_gain(m.L, bpm, 0.34, 0.22)
    sc_bass = sc_gain(m.L, bpm, 0.32, 0.20)
    sc_arp = sc_gain(m.L, bpm, 0.24, 0.20)
    t_beat = (np.arange(m.L) / SR) / m.beat_s
    def region_env(a, b, fade=0.5):
        return np.clip((t_beat - a) / fade, 0, 1) * np.clip((b - t_beat) / fade, 0, 1)
    soft = region_env(64.0, 72.0, 0.5)[:, None]
    sc_pad = sc_pad * (1.0 - soft) + soft * 1.0
    sc_bass = sc_bass * (1.0 - soft) + soft * 1.0
    sc_arp = sc_arp * (1.0 - soft) + soft * 1.0
    mix = (
        m.bus("pad") * 0.78 * sc_pad
        + m.bus("shimmer") * 0.60 * sc_pad
        + m.bus("bass") * 0.98 * sc_bass
        + m.bus("arp") * sc_arp
        + m.bus("ticks") * 1.0
        + lead_bus * 1.0
        + m.bus("drums")
        + m.bus("fx")
        + dly_out * 0.68
        + rev * 0.95
    )
    # A -1.8, B -1.0, breakdown -3.5, drop -0.3 dB; dongu basina yumusak donus
    mix = apply_ride(m, mix, -1.8, [(32.0, 0.8, 1.0), (64.0, -2.5, 1.0), (80.0, 3.2, 0.5), (96.0, -1.5, 1.0)])
    info = {"name": "time_attack_theme", "bpm": bpm, "bars": bars, "loop": True, "key": "C minor"}
    return mix, info, -1.0


def _tick_clock(freq: float, dur: float) -> np.ndarray:
    """Kisa, yuksek 'tik' sesi (FM tik + hafif gurultu)."""
    n = sec(dur)
    t = np.arange(n, dtype=np.float64) / SR
    y = np.sin(2.0 * np.pi * freq * t + 1.4 * np.exp(-t / 0.004) * np.sin(2.0 * np.pi * freq * 2.41 * t))
    env = np.exp(-t / 0.012) * np.clip(t / 0.0006, 0.0, 1.0)
    rng = np.random.default_rng(int(freq) % 10000)
    nz = hp(rng.standard_normal(n), 6000.0, 2) * np.exp(-t / 0.003) * 0.25
    return fade_edges(y * env * 0.8 + nz, 0.0002, 0.004)


# ---------------------------------------------------------------------------
# 4) VICTORY STING -- "Chequered Flag" (D major fanfar, tek atimlik)
# ---------------------------------------------------------------------------


def build_victory() -> tuple[np.ndarray, dict]:
    bpm = 126.0
    bars = 6
    m = Mix(bpm, bars, loop=False, tail_s=2.2)
    beat = 60.0 / bpm
    rng = np.random.default_rng(777)
    cache: dict = {}
    L = m.L

    # Fanfar armonisi: D | D | G | Bm | A - A | D(add9) sustained
    chords = [
        (0.0, 4.0, "Dmaj"), (4.0, 4.0, "Dmaj"), (8.0, 4.0, "Gmaj2"),
        (12.0, 4.0, "Bm"), (16.0, 2.0, "Amaj"), (18.0, 2.0, "Amaj"), (20.0, 8.0, "Dadd9"),
    ]
    for b, d, ch in chords:
        add_pad(m, b, d, ch, gain=0.80 if b < 20 else 0.92, cutoff=2800.0 if b < 20 else 3600.0,
                attack=0.025 if b < 20 else 0.06, release_s=0.6 if b < 20 else 1.6, voices=7, detune=14.0,
                rng=rng, send="rev_send", send_gain=0.36)
        # Brass benzeri parlak katman (supersaw + kare), kisik
        add_pad(m, b, d, ch, gain=0.36 if b < 20 else 0.30, cutoff=5200.0, attack=0.02, release_s=0.35 if b < 20 else 1.2,
                voices=5, detune=10.0, rng=rng, transpose=12, target="brass", send="rev_send", send_gain=0.3)

    # Bas: guclu kok notalar
    bass_notes = [(0.0, 1.9, "D2"), (2.0, 1.9, "D2"), (4.0, 1.8, "D2"), (6.0, 1.8, "A1"),
                  (8.0, 1.9, "G1"), (10.0, 1.8, "G1"), (12.0, 1.9, "B1"), (14.0, 1.8, "F#1"),
                  (16.0, 1.8, "A1"), (18.0, 1.8, "A1"), (20.0, 4.0, "D2")]
    for b, gb, note in bass_notes:
        f = midi_to_hz(_n(note))
        y = pulse_bass_note(f, gb * beat, cutoff=520.0, sub_mix=0.5, decay=0.14, sustain=0.7, release=0.15)
        m.at("bass", b, y, 0.52)

    # Fanfar melodisi (brass/lead): tum notalar D major
    melody = [
        (0.0, 0.5, "D5"), (0.5, 0.25, "D5"), (0.75, 0.25, "D5"), (1.0, 0.75, "F#5"), (1.75, 0.25, "A5"), (2.0, 1.0, "D6"), (3.0, 0.5, "A5"), (3.5, 0.5, "F#5"),
        (4.0, 0.5, "D5"), (4.5, 0.25, "D5"), (4.75, 0.25, "D5"), (5.0, 0.75, "F#5"), (5.75, 0.25, "A5"), (6.0, 1.0, "B5"), (7.0, 0.5, "A5"), (7.5, 0.5, "F#5"),
        (8.0, 1.0, "G5"), (9.0, 0.5, "B5"), (9.5, 0.5, "D6"), (10.0, 1.0, "G6"), (11.0, 0.5, "F#6"), (11.5, 0.5, "E6"),
        (12.0, 1.0, "F#6"), (13.0, 0.5, "D6"), (13.5, 0.5, "B5"), (14.0, 1.0, "D6"), (15.0, 0.5, "F#6"), (15.5, 0.5, "E6"),
        (16.0, 1.0, "E6"), (17.0, 0.5, "C#6"), (17.5, 0.5, "A5"), (18.0, 1.0, "C#6"), (19.0, 0.5, "E6"), (19.5, 0.5, "A5"),
        (20.0, 3.6, "D6"), (20.0, 3.6, "F#5"), (20.0, 3.6, "A5"),
    ]
    for b, d, nt in melody:
        add_lead(m, b, d, _n(nt), gain=0.46 if nt != "D6" else 0.5, pan=0.0 if nt != "F#5" else -0.2,
                 cutoff=5200.0, vibrato_cents=8.0 if d > 0.8 else 3.0, vibrato_hz=5.8, release=0.22,
                 detune_cents=8.0, square_mix=0.3, cache=cache)
    # Karsi melodi (ucku armoni, harmoni ortunde)
    harm_notes = [(0.0, 0.75, "A4"), (1.75, 0.5, "D5"), (2.0, 1.0, "F#5"),
                  (8.0, 1.0, "D5"), (10.0, 1.0, "B5"), (11.0, 0.5, "A5"),
                  (12.0, 1.0, "D6"), (14.0, 1.0, "B5"), (16.0, 1.0, "C#6"), (18.0, 1.0, "A5"),
                  (20.0, 3.6, "A4")]
    for b, d, nt in harm_notes:
        add_lead(m, b, d, _n(nt), gain=0.22, pan=0.28, cutoff=3600.0, vibrato_cents=5.0, release=0.2,
                 detune_cents=7.0, cache=cache)

    # Arp pariltisi (yuksek pluck, 16lik kisa bir tirmanis girisleri)
    for b0, ch in ((0.0, "Dmaj"), (4.0, "Dmaj"), (8.0, "Gmaj2"), (12.0, "Bm"), (16.0, "Amaj"), (20.0, "Dadd9")):
        n_bars = 2 if b0 < 20 else 2
        for j in range(16):
            if b0 >= 16 and j >= 8:
                break
            note = ARP[ch][[0, 2, 4, 3, 5, 4, 2, 3, 1, 3, 5, 4, 3, 2, 4, 3][j]] + 12
            add_pluck(m, b0 + j * 0.25, note, 0.5, 4200.0, 0.12, 0.27 if j % 4 == 0 else 0.21,
                      pan=(-0.45 if j % 2 else 0.45), rev="rev_send", rev_gain=0.34, dly="dly_in",
                      dly_gain=0.34, cache=cache, mix_sq=0.4)
    # final arpeji: D major yukari yayilim (bars 5-6)
    for j, nt in enumerate(["D5", "F#5", "A5", "D6", "E6", "F#6", "A6", "D7"]):
        add_pluck(m, 20.0 + j * 0.25, _n(nt), 1.2, 5200.0, 0.45, 0.26 - j * 0.012, pan=(-0.5 + j * 0.14),
                  rev="rev_send", rev_gain=0.5, dly="dly_in", dly_gain=0.4, cache=cache, mix_sq=0.45)

    # --- davullar: mars ritmi + final vurusu --------------------------------
    kick = norm_peak(drum_kick(dur=0.42, f_start=165.0, f_end=47.0, pitch_tau=0.036, amp_tau=0.15, click=0.36, drive=1.9), 1.0)
    snare = norm_peak(drum_snare(dur=0.28, tone=190.0, noise_mix=0.72, decay=0.085, seed=41), 0.95)
    clap = norm_peak(drum_clap(dur=0.28, seed=43), 0.95)
    crash = drum_crash(dur=2.4, decay=0.6, seed=177)
    toms = [norm_peak(drum_tom(freq=f, dur=0.34, tau=0.12, seed=500 + i), 0.95) for i, f in enumerate((170.0, 138.0, 110.0, 88.0))]
    timp = [norm_peak(drum_tom(freq=f, dur=0.55, tau=0.24, seed=520 + i), 0.95) for i, f in enumerate((73.42, 98.0, 110.0))]  # D2, G2, A2 timpani

    # fanfar ritmi: vuruslar (bar bazli)
    for b0 in (0.0, 4.0):
        m.at("drums", b0, kick, 0.88); m.at("drums", b0 + 0.75, kick, 0.5); m.at("drums", b0 + 2.0, kick, 0.8)
        m.at("drums", b0 + 1.0, snare, 0.34); m.at("drums", b0 + 3.0, snare, 0.38)
        m.at("drums", b0 + 0.0, timp[0], 0.55); m.at("drums", b0 + 2.0, timp[0], 0.48)
    # G: yukselen mars
    m.at("drums", 8.0, kick, 0.86); m.at("drums", 8.0, timp[1], 0.55)
    for off, g in ((0.75, 0.45), (1.0, 0.6), (1.5, 0.5), (2.0, 0.85), (3.0, 0.55)):
        m.at("drums", 8.0 + off, kick, g)
    for off in (1.0, 2.0, 2.5, 3.5):
        m.at("drums", 8.0 + off, snare, 0.34 if off in (1.0, 3.5) else 0.28)
    # Bm: tirmanis
    m.at("drums", 12.0, kick, 0.9); m.at("drums", 12.0, timp[0], 0.5)
    for off, g in ((0.5, 0.5), (1.0, 0.82), (1.5, 0.55), (2.0, 0.85), (2.5, 0.6), (3.0, 0.88), (3.25, 0.35), (3.5, 0.5), (3.75, 0.6)):
        m.at("drums", 12.0 + off, kick, g)
    for off, g in ((1.0, 0.36), (1.5, 0.28), (2.0, 0.38), (2.5, 0.3), (3.0, 0.4), (3.25, 0.34), (3.5, 0.4), (3.75, 0.46)):
        m.at("drums", 12.0 + off, snare, g)
    for i, off in enumerate((3.0, 3.25, 3.5, 3.75)):
        m.at("drums", 12.0 + off, toms[i], 0.34 + i * 0.05, 0.2 - i * 0.12)
    # A: iki vurusluk gerilim + rulo
    for k, b0 in enumerate((16.0, 18.0)):
        m.at("drums", b0, kick, 0.9); m.at("drums", b0, timp[2], 0.55)
        m.at("drums", b0 + 1.0, kick, 0.55)
        m.at("drums", b0 + 1.0, snare, 0.36)
        for j in range(8):
            if k == 1 or j >= 4:
                m.at("drums", b0 + j * 0.25, snare, (0.12 if k == 0 else 0.2) + j * (0.018 if k == 0 else 0.028), 0.0)
    # final vurusu: 20.0
    m.at("drums", 20.0, kick, 1.0); m.at("drums", 20.0, timp[0], 0.75); m.at("drums", 20.0, clap, 0.5)
    m.at("drums", 20.0, crash, 0.6)
    m.at("rev_send", 20.0, crash, 0.15)
    m.at("drums", 22.0, timp[0], 0.45)
    m.at("drums", 24.0, timp[0], 0.6)
    m.at("drums", 24.0, crash, 0.35)
    # kucuk zil parlamalari
    for b0, g in ((0.0, 0.42), (8.0, 0.36), (12.0, 0.3)):
        m.at("fx", b0, crash, g)
        m.at("rev_send", b0, crash, g * 0.2)

    # --- karistirma (tek atimlik) --------------------------------------------
    lead_bus = m.bus("lead")
    dly_in = m.bus("dly_in") + lead_bus * 0.22
    dly_out = pingpong_oneshot(dly_in, int(round(0.75 * beat * SR)), feedback=0.34, taps=4)
    rev = reverb_oneshot(m.bus("rev_send") + lead_bus * 0.20 + dly_out * 0.14,
                         make_hall_ir(duration=3.2, decay=1.35, damp=5400.0, predelay=0.022, seed=53))
    mix = (
        m.bus("pad") * 0.82
        + m.bus("brass") * 0.78
        + m.bus("bass") * 0.98
        + m.bus("arp") * 0.9
        + lead_bus
        + m.bus("drums") * 0.95
        + m.bus("fx")
        + dly_out * 0.65
        + rev * 0.95
    )
    info = {"name": "victory_sting", "bpm": bpm, "bars": bars, "loop": False, "key": "D major"}
    return mix, info, -1.0


# ---------------------------------------------------------------------------
# Uretim
# ---------------------------------------------------------------------------

BUILDERS = {
    # drive: yumusak tanh doyum miktari (tepe hedefe normalize edilir; RMS'i belirler)
    # low_db/high_db: master ton raflari (kalabalik basi azalt, ust-orta/parlakligi ac)
    "menu": ("menu_theme", build_menu, {"drive": 2.05, "target_peak_db": -1.7, "low_db": -4.8, "low_fc": 140.0, "high_db": 3.4, "high_fc": 2600.0}),
    "race": ("race_theme", build_race, {"drive": 2.55, "target_peak_db": -1.6, "low_db": -5.0, "low_fc": 140.0, "high_db": 4.0, "high_fc": 2600.0}),
    "time_attack": ("time_attack_theme", build_time_attack, {"drive": 2.65, "target_peak_db": -2.0, "low_db": -4.9, "low_fc": 140.0, "high_db": 4.0, "high_fc": 2600.0}),
    "victory": ("victory_sting", build_victory, {"drive": 1.6, "target_peak_db": -1.7, "low_db": -4.0, "low_fc": 140.0, "high_db": 3.6, "high_fc": 2600.0}),
}


def render(key: str, out_dir: Path = MUSIC_DIR, keep_wav: bool = False) -> dict:
    name, fn, mix_cfg = BUILDERS[key]
    t0 = time.time()
    mix, info, _unused_peak = fn()
    t1 = time.time()
    loop = bool(info["loop"])
    cfg = mix_cfg
    tone_kwargs = {
        "drive": float(cfg["drive"]),
        "target_peak_db": float(cfg["target_peak_db"]),
        "low_db": float(cfg["low_db"]),
        "low_fc": float(cfg["low_fc"]),
        "high_db": float(cfg["high_db"]),
        "high_fc": float(cfg["high_fc"]),
    }
    if loop:
        master = master_bus(mix, hp_hz=28.0, loop=True, **tone_kwargs)
    else:
        master = master_bus(mix, hp_hz=28.0, loop=False, **tone_kwargs)
        # yumusak giris/cikis (tek atimlik)
        master = fade_edges(master, 0.003, 0.45)
    out_dir.mkdir(parents=True, exist_ok=True)
    ogg_path = out_dir / f"{name}.ogg"
    with tempfile.TemporaryDirectory() as td:
        wav_path = Path(td) / f"{name}.wav"
        write_wav(wav_path, master)
        encode_ogg(wav_path, ogg_path, quality=6)
        if keep_wav:
            write_wav(out_dir / f"{name}.wav", master)
    dt = time.time() - t0
    dur = len(master) / SR
    rms = float(np.sqrt(np.mean(master ** 2)))
    peak = float(np.max(np.abs(master)))
    print(f"[music] {name}: {dur:.3f} s, peak {lin_to_db(peak):.2f} dBFS, rms {lin_to_db(rms):.2f} dBFS, "
          f"samples {len(master)}, build {t1 - t0:.1f}s, encode {time.time() - t1:.1f}s -> {ogg_path.name} ({ogg_path.stat().st_size} B)")
    info.update({"duration_s": dur, "samples": int(len(master)), "peak_db": lin_to_db(peak), "rms_db": lin_to_db(rms),
                 "drive": float(cfg["drive"]), "target_peak_db": float(cfg["target_peak_db"]),
                 "low_db": float(cfg["low_db"]), "high_db": float(cfg["high_db"]), "build_s": round(t1 - t0, 1)})
    return info


def main(argv: list[str]) -> int:
    keys = argv[1:] or list(BUILDERS.keys())
    for k in keys:
        if k not in BUILDERS:
            print(f"bilinmeyen parca: {k}; secenekler: {', '.join(BUILDERS)}")
            return 2
        render(k)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
