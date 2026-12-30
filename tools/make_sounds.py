#!/usr/bin/env python3
"""Makes every sound in the game from scratch. No downloads, no extra packages.

Change the numbers and run it again to restyle a sound:
    python3 tools/make_sounds.py
"""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "sounds"


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def noise(seconds, fade, rng):
    """Hiss that dies away; `fade` is how many seconds it takes to drop to about a third."""
    return [rng.uniform(-1, 1) * math.exp(-i / RATE / fade) for i in range(int(RATE * seconds))]


def tone(seconds, start_hz, end_hz, fade, glide=0.03):
    """A tone that slides from one pitch to another while dying away."""
    out, phase = [], 0.0
    for i in range(int(RATE * seconds)):
        t = i / RATE
        phase += math.tau * (end_hz + (start_hz - end_hz) * math.exp(-t / glide)) / RATE
        out.append(math.sin(phase) * math.exp(-t / fade))
    return out


def _filter(samples, hz, kind):
    """Standard 12 dB/octave low-pass or high-pass filter."""
    w = math.tau * hz / RATE
    alpha, c = math.sin(w) / (2 * 0.707), math.cos(w)
    b1 = (1 - c) if kind == "low" else -(1 + c)
    b0 = abs(b1) / 2
    a0, a1, a2 = 1 + alpha, -2 * c, 1 - alpha
    x1 = x2 = y1 = y2 = 0.0
    out = []
    for x in samples:
        y = (b0 * x + b1 * x1 + b0 * x2 - a1 * y1 - a2 * y2) / a0
        x1, x2, y1, y2 = x, x1, y, y1
        out.append(y)
    return out


def low(samples, hz):
    return _filter(samples, hz, "low")


def high(samples, hz):
    return _filter(samples, hz, "high")


def level(samples, peak=1.0):
    top = max(abs(s) for s in samples) or 1.0
    return [s * peak / top for s in samples]


def mix(seconds, *layers):
    """Each layer is (samples, loudness, start time in seconds)."""
    out = silence(seconds)
    for samples, loudness, start in layers:
        offset = int(start * RATE)
        for i, s in enumerate(level(samples)):
            if offset + i < len(out):
                out[offset + i] += s * loudness
    return out


def drive(samples, amount):
    """Soft clipping: louder and denser, without harsh cut-off peaks."""
    return [math.tanh(s * amount) for s in level(samples)]


def save(name, samples, peak=0.9):
    samples = level(samples, peak)
    fade = int(RATE * 0.01)  # avoids a click at the end
    for i in range(fade):
        samples[-1 - i] *= i / fade
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(struct.pack("<h", int(s * 32767)) for s in samples))


def gunshot():
    rng = random.Random(7)
    crack = high(low(noise(0.12, 0.012, rng), 9000), 900)
    body = low(noise(0.35, 0.05, rng), 1500)
    boom = tone(0.35, 170, 48, 0.075)
    blast = drive(mix(0.75, (crack, 1.0, 0), (body, 0.9, 0), (boom, 0.9, 0)), 2.2)
    # The room answering back: a few quick echoes off the walls, then a soft tail.
    dull = low(blast, 1800)
    room = low(high(noise(0.7, 0.13, rng), 200), 2200)
    # The slide snapping back and forward.
    slide = high(noise(0.03, 0.005, rng), 2500)
    return mix(0.75, (blast, 1.0, 0), (dull, 0.22, 0.021), (dull, 0.16, 0.034), (dull, 0.10, 0.052),
               (room, 0.16, 0.012), (slide, 0.10, 0.075), (slide, 0.07, 0.115))


def shot(seed, seconds, crack_hz, crack, body_hz, body, boom_from, boom_to, boom, room_fade, room, push):
    """Any other weapon. `crack`, `body` and `boom` are how long each layer lasts: the sharp edge,
    the bang and the deep thump. `room` is how much of the place you hear after it."""
    rng = random.Random(seed)
    edge = high(low(noise(0.12, crack, rng), 11000), crack_hz)
    bang = low(noise(seconds * 0.6, body, rng), body_hz)
    thump = tone(seconds * 0.6, boom_from, boom_to, boom)
    blast = drive(mix(seconds, (edge, 1.0, 0), (bang, 0.9, 0), (thump, 0.9, 0)), push)
    dull = low(blast, 1800)
    tail = low(high(noise(seconds * 0.95, room_fade, rng), 200), 2400)
    return mix(seconds, (blast, 1.0, 0), (dull, 0.22, 0.021), (dull, 0.14, 0.037), (tail, room, 0.012))


def shot_tech_9():
    """Light and snappy."""
    return shot(51, 0.55, 1500, 0.010, 2300, 0.032, 230, 75, 0.045, 0.09, 0.13, 2.0)


def shot_deagle():
    """Deep, loud and long."""
    return shot(52, 1.1, 700, 0.016, 1200, 0.085, 135, 34, 0.14, 0.24, 0.24, 2.8)


def shot_m4():
    """Crisp and tight, because it fires so fast."""
    return shot(53, 0.5, 1900, 0.013, 1900, 0.036, 190, 62, 0.05, 0.10, 0.15, 2.4)


def shot_ak_47():
    """Heavier and rougher than the M4."""
    return shot(54, 0.6, 1000, 0.015, 1300, 0.052, 150, 44, 0.075, 0.12, 0.18, 3.0)


def hit_body():
    rng = random.Random(11)
    thud = tone(0.2, 230, 85, 0.045, 0.02)
    slap = high(low(noise(0.08, 0.014, rng), 2600), 350)
    return drive(mix(0.2, (thud, 1.0, 0), (slap, 0.7, 0)), 1.5)


def hit_head():
    rng = random.Random(13)
    knock = tone(0.12, 520, 260, 0.025, 0.012)
    slap = high(low(noise(0.05, 0.008, rng), 5000), 700)
    ding = mix(0.4, (tone(0.4, 1568, 1568, 0.10), 1.0, 0), (tone(0.4, 2349, 2349, 0.07), 0.5, 0),
               (tone(0.4, 4120, 4120, 0.03), 0.25, 0))
    return mix(0.4, (knock, 1.0, 0), (slap, 0.6, 0), (ding, 0.55, 0.004))


def footstep(seed):
    rng = random.Random(seed)
    vary = lambda spread: rng.uniform(1 - spread, 1 + spread)
    heel = tone(0.1, 150 * vary(0.12), 70 * vary(0.1), 0.02, 0.012)
    tap = high(low(noise(0.06, 0.010 * vary(0.2), rng), 1500 * vary(0.2)), 250)
    sole = high(low(noise(0.09, 0.022, rng), 3600 * vary(0.15)), 900)
    return mix(0.2, (heel, 0.9, 0), (tap, 1.0, 0), (sole, 0.22 * vary(0.3), 0.045 * vary(0.2)))


def hurt():
    rng = random.Random(41)
    thud = tone(0.25, 180, 62, 0.06, 0.025)
    dull = low(noise(0.2, 0.035, rng), 900)
    return drive(mix(0.25, (thud, 1.0, 0), (dull, 0.6, 0)), 1.6)


def knocked_down():
    rng = random.Random(42)
    fall = tone(0.7, 210, 55, 0.22, 0.16)
    first = drive(mix(0.25, (tone(0.25, 150, 48, 0.07), 1.0, 0), (low(noise(0.2, 0.04, rng), 700), 0.7, 0)), 1.6)
    return mix(0.9, (fall, 0.55, 0), (first, 1.0, 0.30), (first, 0.45, 0.46))


def clack(rng, pitch, fade):
    """Two hard parts meeting: a sharp tick with a short metallic ring."""
    tick = high(noise(0.03, 0.003, rng), 1800)
    ring = mix(0.12, (tone(0.12, pitch, pitch, fade), 1.0, 0), (tone(0.12, pitch * 2.63, pitch * 2.63, fade * 0.6), 0.6, 0))
    return mix(0.12, (tick, 1.0, 0), (ring, 0.45, 0))


def empty_click():
    rng = random.Random(31)
    return mix(0.12, (clack(rng, 1900, 0.008), 1.0, 0), (clack(rng, 1300, 0.006), 0.35, 0.03))


def magazine_out():
    rng = random.Random(32)
    scrape = low(high(noise(0.18, 0.06, rng), 900), 4200)
    return mix(0.25, (clack(rng, 1150, 0.010), 0.9, 0), (scrape, 0.4, 0.025))


def magazine_in():
    rng = random.Random(33)
    scrape = low(high(noise(0.07, 0.05, rng), 900), 3800)
    thunk = tone(0.12, 330, 140, 0.028, 0.015)
    return mix(0.3, (scrape, 0.3, 0), (thunk, 0.9, 0.07), (clack(rng, 950, 0.014), 0.8, 0.07))


def slide_snap():
    rng = random.Random(34)
    thunk = tone(0.12, 420, 190, 0.022, 0.012)
    return mix(0.25, (clack(rng, 1500, 0.010), 0.6, 0), (thunk, 0.7, 0.045), (clack(rng, 1050, 0.018), 1.0, 0.045))


def knife_swing():
    """A quick whoosh that swells and fades."""
    rng = random.Random(61)
    air = high(low(noise(0.24, 0.2, rng), 3200), 600)
    n = len(air)
    swell = [math.sin(math.pi * (i / n) ** 0.7) ** 2 for i in range(n)]
    return [x * s for x, s in zip(air, swell)]


def knife_wall():
    """Metal on stone."""
    rng = random.Random(62)
    return mix(0.3, (clack(rng, 2300, 0.010), 0.8, 0), (tone(0.28, 3150, 3080, 0.045), 0.35, 0),
               (tone(0.28, 4720, 4650, 0.03), 0.2, 0))


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    save("gunshot", gunshot())
    save("shot_tech_9", shot_tech_9())
    save("shot_deagle", shot_deagle())
    save("shot_m4", shot_m4())
    save("shot_ak_47", shot_ak_47())
    save("hit_body", hit_body())
    save("hit_head", hit_head())
    save("hurt", hurt())
    save("knocked_down", knocked_down())
    save("empty_click", empty_click())
    save("magazine_out", magazine_out())
    save("magazine_in", magazine_in())
    save("slide_snap", slide_snap())
    save("knife_swing", knife_swing())
    save("knife_wall", knife_wall())
    for n in range(4):
        save(f"footstep_{n + 1}", footstep(20 + n))
    print("Saved", ", ".join(sorted(p.name for p in OUT.glob("*.wav"))))
