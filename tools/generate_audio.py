#!/usr/bin/env python3
"""Procedural foley and ambient monsoon audio generator for Monsoon Lines.

Uses Python standard library only (wave, struct, math, random).
Generates 16-bit 22050 Hz mono WAV files in assets/audio/.
"""

import math
import os
import random
import struct
import wave

SAMPLE_RATE = 22050
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio")


def clamp(v: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def write_wav(filename: str, samples: list[float], peak_db: float = -1.5) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    target = 10.0 ** (peak_db / 20.0)
    gain = (target / peak) if peak > 1e-9 else 1.0
    path = os.path.join(OUT_DIR, filename)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for s in samples:
            val = int(round(clamp(s * gain) * 32767.0))
            frames.extend(struct.pack("<h", val))
        wf.writeframes(bytes(frames))
    print(f"wrote {path} ({len(samples)} samples, {len(samples) / SAMPLE_RATE:.2f}s)")


def lowpass(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (2.0 * math.pi * max(20.0, cutoff_hz))
    dt = 1.0 / SAMPLE_RATE
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y += alpha * (x - y)
        out[i] = y
    return out


def highpass(samples: list[float], cutoff_hz: float) -> list[float]:
    lp = lowpass(samples, cutoff_hz)
    return [x - y for x, y in zip(samples, lp)]


def bandpass(samples: list[float], low_hz: float, high_hz: float) -> list[float]:
    return highpass(lowpass(samples, high_hz), low_hz)


def pink_noise(n: int, rng: random.Random) -> list[float]:
    # Paul Kellet 3-pole refined pink-ish filter
    b0 = b1 = b2 = b3 = b4 = b5 = b6 = 0.0
    out = [0.0] * n
    for i in range(n):
        w = rng.uniform(-1.0, 1.0)
        b0 = 0.99886 * b0 + w * 0.0555179
        b1 = 0.99332 * b1 + w * 0.0750759
        b2 = 0.96900 * b2 + w * 0.1538520
        b3 = 0.86650 * b3 + w * 0.3104856
        b4 = 0.55000 * b4 + w * 0.5329522
        b5 = -0.7616 * b5 - w * 0.0168980
        out[i] = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.11
        b6 = w * 0.115926
    return out


def env_ad(t: float, attack: float, decay: float, power: float = 1.8) -> float:
    if t < 0.0:
        return 0.0
    if t < attack:
        return t / max(1e-6, attack)
    d = (t - attack) / max(1e-6, decay)
    if d >= 1.0:
        return 0.0
    return (1.0 - d) ** power


def make_rain_ambient(rng: random.Random) -> list[float]:
    """Seamless 4.0s gentle filtered pink-noise monsoon rain bed."""
    dur = 4.0
    xfade = int(0.45 * SAMPLE_RATE)
    n = int(dur * SAMPLE_RATE)
    raw = pink_noise(n + xfade, rng)
    bed = bandpass(raw, 180.0, 2600.0)
    # Soft warm low rumble + gentle high mist
    mist = bandpass(raw, 2200.0, 5200.0)
    combined = [bed[i] * 0.82 + mist[i] * 0.18 for i in range(len(bed))]

    # Add sparse very soft distant raindrop patters
    for _ in range(36):
        pos = rng.randint(xfade, n - 1)
        f0 = rng.uniform(900.0, 2100.0)
        drop_len = int(rng.uniform(0.018, 0.042) * SAMPLE_RATE)
        amp = rng.uniform(0.012, 0.032)
        for j in range(drop_len):
            idx = pos + j
            if idx >= len(combined):
                break
            tt = j / SAMPLE_RATE
            env = math.exp(-tt * 115.0) * math.sin(min(1.0, tt / 0.002) * math.pi * 0.5)
            combined[idx] += amp * env * math.sin(2.0 * math.pi * (f0 * (1.0 + 0.35 * tt / 0.03)) * tt)

    # Seamless equal-power loop crossfade of tail onto head
    out = combined[:n]
    for i in range(xfade):
        u = i / float(xfade)
        g_head = math.sin(u * math.pi * 0.5)
        g_tail = math.cos(u * math.pi * 0.5)
        out[i] = out[i] * g_head + combined[n + i] * g_tail

    # Subtle gentle monsoon breathing modulation across exact integer period
    for i in range(n):
        phase = 2.0 * math.pi * i / float(n)
        mod = 0.88 + 0.12 * math.sin(phase)
        out[i] *= mod
    return out


def make_dig_thud(rng: random.Random) -> list[float]:
    """Soft earthen shovel thump."""
    dur = 0.24
    n = int(dur * SAMPLE_RATE)
    grit = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 220.0, 1500.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 135.0 * math.exp(-t * 14.0) + 48.0
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        thump = math.sin(phase) * env_ad(t, 0.004, 0.19, 2.2)
        scrape = grit[i] * env_ad(t, 0.012, 0.14, 1.6) * 0.55
        out[i] = thump * 0.85 + scrape
    return out


def make_raise_pat(rng: random.Random) -> list[float]:
    """Tamped mud rise, slightly higher and firmer than dig_thud."""
    dur = 0.20
    n = int(dur * SAMPLE_RATE)
    puff = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 360.0, 1900.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 175.0 + 90.0 * math.exp(-t * 18.0) - 55.0 * (t / dur)
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        body = math.sin(phase) * env_ad(t, 0.003, 0.16, 2.1)
        pat = puff[i] * env_ad(t, 0.004, 0.09, 2.0) * 0.35
        # Subtle wood/clay knock overtone
        knock = math.sin(2.0 * math.pi * 310.0 * t) * env_ad(t, 0.002, 0.06, 2.6) * 0.22
        out[i] = body * 0.78 + pat + knock
    return out


def make_water_trickle(rng: random.Random) -> list[float]:
    """Short liquid plop/ripple, pitch-shifted in AudioManager by stack height."""
    dur = 0.16
    n = int(dur * SAMPLE_RATE)
    out = [0.0] * n
    phase = 0.0
    sparkle = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 1200.0, 3800.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        # Classic rising bubble resonance
        u = min(1.0, t / 0.10)
        freq = 440.0 + 420.0 * (u ** 1.35)
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        plop = math.sin(phase) * env_ad(t, 0.004, 0.125, 2.4)
        ripple = math.sin(phase * 1.98) * env_ad(t, 0.006, 0.075, 2.8) * 0.18
        splash = sparkle[i] * env_ad(t, 0.008, 0.09, 2.2) * 0.16
        out[i] = plop * 0.8 + ripple + splash
    return out


def make_water_drain(rng: random.Random) -> list[float]:
    """Gentle hollow outflow sluice."""
    dur = 0.34
    n = int(dur * SAMPLE_RATE)
    rush = bandpass(pink_noise(n, rng), 320.0, 1750.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 480.0 * math.exp(-t * 4.5) + 160.0
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        hollow = math.sin(phase) * env_ad(t, 0.015, 0.28, 1.7) * 0.28
        flow = rush[i] * env_ad(t, 0.025, 0.30, 1.45) * 1.6
        out[i] = hollow + flow
    return out


def make_erosion_carve(rng: random.Random) -> list[float]:
    """Gravelly stone-cut crunch."""
    dur = 0.38
    n = int(dur * SAMPLE_RATE)
    noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 500.0, 3400.0)
    low = lowpass(pink_noise(n, rng), 420.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        # Micro-grain bursts simulate pebbles shearing off
        grit_mod = 0.55 + 0.45 * math.sin(2.0 * math.pi * 43.0 * t + 1.4 * math.sin(2.0 * math.pi * 11.0 * t))
        crunch = noise[i] * grit_mod * env_ad(t, 0.008, 0.34, 1.55)
        grind = low[i] * env_ad(t, 0.01, 0.36, 1.8) * 1.8
        out[i] = crunch * 0.72 + grind * 0.55
    return out


def make_bund_stress(rng: random.Random) -> list[float]:
    """Creaking damp earth/timber crack warning."""
    dur = 0.36
    n = int(dur * SAMPLE_RATE)
    crack_noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 600.0, 2900.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 155.0 + 42.0 * math.sin(2.0 * math.pi * 19.0 * t) - 40.0 * (t / dur)
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        creak = (math.sin(phase) + 0.35 * math.sin(phase * 2.7)) * env_ad(t, 0.015, 0.32, 1.5)
        # Two sharp dry snaplets
        snap1 = crack_noise[i] * env_ad(t - 0.06, 0.001, 0.028, 2.5) * 1.4
        snap2 = crack_noise[i] * env_ad(t - 0.19, 0.001, 0.036, 2.4) * 1.2
        out[i] = creak * 0.42 + snap1 + snap2
    return out


def make_bund_break(rng: random.Random) -> list[float]:
    """Deep muted earthen collapse thump with falling debris wash."""
    dur = 0.55
    n = int(dur * SAMPLE_RATE)
    debris = bandpass(pink_noise(n, rng), 180.0, 2200.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 110.0 * math.exp(-t * 8.5) + 34.0
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        boom = math.tanh(1.6 * math.sin(phase)) * env_ad(t, 0.005, 0.40, 1.9)
        rubble = debris[i] * env_ad(t, 0.012, 0.50, 1.5) * 2.2
        splash = math.sin(2.0 * math.pi * (240.0 - 110.0 * t) * t) * env_ad(t - 0.04, 0.005, 0.25, 2.0) * 0.18
        out[i] = boom * 0.85 + rubble * 0.55 + splash
    return out


def make_crop_grow(_rng: random.Random) -> list[float]:
    """Warm wooden marimba/pluck."""
    dur = 0.30
    n = int(dur * SAMPLE_RATE)
    out = [0.0] * n
    f0 = 392.0  # G4 warm natural pitch
    for i in range(n):
        t = i / SAMPLE_RATE
        fund = math.sin(2.0 * math.pi * f0 * t) * env_ad(t, 0.004, 0.28, 2.4)
        overtone = math.sin(2.0 * math.pi * (f0 * 3.98) * t) * env_ad(t, 0.002, 0.065, 3.0) * 0.22
        fifth = math.sin(2.0 * math.pi * (f0 * 1.498) * (t - 0.045)) * env_ad(t - 0.045, 0.004, 0.21, 2.5) * 0.38
        out[i] = fund * 0.78 + overtone + fifth
    return out


def make_harvest_chime(_rng: random.Random) -> list[float]:
    """Joyful pentatonic bamboo chime arpeggio (D5, F#5, A5, B5, D6)."""
    notes = [587.33, 739.99, 880.00, 987.77, 1174.66]
    dur = 0.92
    n = int(dur * SAMPLE_RATE)
    out = [0.0] * n
    for k, freq in enumerate(notes):
        start = k * 0.085
        amp = 0.55 if k < 4 else 0.65
        for i in range(n):
            t = i / SAMPLE_RATE - start
            if t < 0.0:
                continue
            tone = math.sin(2.0 * math.pi * freq * t) * env_ad(t, 0.004, 0.46, 2.15)
            # Bamboo tubular overtone (~2.76x lightly damped)
            tube = math.sin(2.0 * math.pi * (freq * 2.756) * t) * env_ad(t, 0.002, 0.11, 2.8) * 0.20
            out[i] += amp * (tone + tube)
    return out


def make_crop_flood(rng: random.Random) -> list[float]:
    """Low damped splash paired with muted descending warning tone."""
    dur = 0.42
    n = int(dur * SAMPLE_RATE)
    splash_n = bandpass(pink_noise(n, rng), 260.0, 2100.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 260.0 - 95.0 * min(1.0, t / 0.34)
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        tone = math.sin(phase) * env_ad(t, 0.012, 0.36, 1.85) * 0.48
        # Soft minor second tension muted low
        tone2 = math.sin(phase * 1.189) * env_ad(t, 0.016, 0.30, 2.1) * 0.16
        splash = splash_n[i] * env_ad(t, 0.008, 0.24, 1.7) * 1.85
        out[i] = tone + tone2 + splash * 0.5
    return out


def make_ui_tap(rng: random.Random) -> list[float]:
    """Subtle crisp parchment click."""
    dur = 0.065
    n = int(dur * SAMPLE_RATE)
    snap = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 1200.0, 4600.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        tick = math.sin(2.0 * math.pi * 620.0 * t) * env_ad(t, 0.001, 0.032, 3.0) * 0.55
        paper = snap[i] * env_ad(t, 0.002, 0.045, 2.2) * 0.48
        out[i] = tick + paper
    return out


def make_handover_seal(rng: random.Random) -> list[float]:
    """Soft folio fold swoosh + muted wax seal tap."""
    dur = 0.36
    n = int(dur * SAMPLE_RATE)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    swoosh_lo = bandpass(raw, 280.0, 1300.0)
    swoosh_hi = bandpass(raw, 900.0, 3200.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / dur
        blend = 0.3 + 0.7 * math.sin(u * math.pi)
        fold = (swoosh_lo[i] * (1.0 - blend) + swoosh_hi[i] * blend) * env_ad(t, 0.05, 0.22, 1.6) * 0.9
        seal = math.sin(2.0 * math.pi * 195.0 * (t - 0.19)) * env_ad(t - 0.19, 0.003, 0.12, 2.4) * 0.55
        out[i] = fold + seal
    return out


def make_footstep_soft(rng: random.Random) -> list[float]:
    """Soft sandy soil boot step."""
    dur = 0.085
    n = int(dur * SAMPLE_RATE)
    grit = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 260.0, 1900.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        thump = math.sin(2.0 * math.pi * 135.0 * t) * env_ad(t, 0.003, 0.055, 2.8) * 0.45
        sand = grit[i] * env_ad(t, 0.004, 0.068, 1.9) * 0.55
        out[i] = thump + sand
    return out


def make_farmer_shrug(rng: random.Random) -> list[float]:
    """Gentle muted wooden knock for blocked step or action."""
    dur = 0.14
    n = int(dur * SAMPLE_RATE)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        f1 = math.sin(2.0 * math.pi * (240.0 - 45.0 * t) * t) * env_ad(t, 0.002, 0.055, 2.6) * 0.55
        f2 = math.sin(2.0 * math.pi * 165.0 * (t - 0.055)) * env_ad(t - 0.055, 0.003, 0.065, 2.4) * 0.48
        out[i] = f1 + f2 + rng.uniform(-0.04, 0.04) * env_ad(t, 0.002, 0.08, 2.0)
    return out


def main() -> None:
    rng = random.Random(20261225)
    write_wav("rain_ambient.wav", make_rain_ambient(rng), peak_db=-9.0)
    write_wav("dig_thud.wav", make_dig_thud(rng), peak_db=-2.5)
    write_wav("raise_pat.wav", make_raise_pat(rng), peak_db=-2.5)
    write_wav("water_trickle.wav", make_water_trickle(rng), peak_db=-4.0)
    write_wav("water_drain.wav", make_water_drain(rng), peak_db=-3.5)
    write_wav("erosion_carve.wav", make_erosion_carve(rng), peak_db=-2.5)
    write_wav("bund_stress.wav", make_bund_stress(rng), peak_db=-3.0)
    write_wav("bund_break.wav", make_bund_break(rng), peak_db=-1.5)
    write_wav("crop_grow.wav", make_crop_grow(rng), peak_db=-3.0)
    write_wav("harvest_chime.wav", make_harvest_chime(rng), peak_db=-2.5)
    write_wav("crop_flood.wav", make_crop_flood(rng), peak_db=-2.5)
    write_wav("ui_tap.wav", make_ui_tap(rng), peak_db=-6.0)
    write_wav("handover_seal.wav", make_handover_seal(rng), peak_db=-3.5)
    write_wav("footstep_soft.wav", make_footstep_soft(rng), peak_db=-6.5)
    write_wav("farmer_shrug.wav", make_farmer_shrug(rng), peak_db=-4.5)


if __name__ == "__main__":
    main()
