"""Procedurally synthesize all game sound effects into assets/sfx/*.wav (16-bit mono 44.1k).

run: python -I tools/gen_sfx.py
"""
import os
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "sfx")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(42)


def t_(dur):
    return np.arange(int(SR * dur)) / SR


def noise(dur):
    return rng.uniform(-1, 1, int(SR * dur))


def brown(dur):
    w = rng.normal(0, 1, int(SR * dur))
    b = np.cumsum(w)
    b = signal.lfilter([1, -1], [1, -0.995], b)
    return b / (np.abs(b).max() + 1e-9)


def lp(x, f, order=2):
    b, a = signal.butter(order, min(f, SR / 2 - 100) / (SR / 2), "low")
    return signal.lfilter(b, a, x)


def hp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), "high")
    return signal.lfilter(b, a, x)


def bp(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR / 2), min(hi, SR / 2 - 100) / (SR / 2)], "band")
    return signal.lfilter(b, a, x)


def env(n, attack=0.002, decay=0.1, curve=1.0):
    t = np.arange(n) / SR
    e = np.minimum(1.0, t / max(attack, 1e-5)) * np.exp(-np.maximum(0, t - attack) / decay) ** curve
    return e


def sweep(f0, f1, dur, kind="sin"):
    t = t_(dur)
    f = f0 * (f1 / f0) ** (t / dur)
    ph = 2 * np.pi * np.cumsum(f) / SR
    if kind == "saw":
        return 2 * ((ph / (2 * np.pi)) % 1) - 1
    if kind == "sq":
        return np.sign(np.sin(ph))
    return np.sin(ph)


def pad(x, dur):
    n = int(SR * dur)
    if len(x) >= n:
        return x[:n]
    return np.concatenate([x, np.zeros(n - len(x))])


def mix(*xs):
    n = max(len(x) for x in xs)
    out = np.zeros(n)
    for x in xs:
        out[:len(x)] += x
    return out


def reverb(x, room=0.25, wet=0.25, damp=3000):
    """cheap feedback-delay reverb tail"""
    n = len(x) + int(SR * room * 4)
    y = np.zeros(n)
    y[:len(x)] = x
    out = y.copy()
    for d, g in [(0.029, 0.5), (0.037, 0.45), (0.041, 0.42), (0.053, 0.38)]:
        ds = int(SR * d * (1 + room))
        buf = y.copy()
        for k in range(1, 8):
            if ds * k >= n:
                break
            buf[ds * k:] += y[:n - ds * k] * (g ** k)
        out += lp(buf, damp) * wet * 0.25
    return out


def norm(x, peak=0.9):
    m = np.abs(x).max()
    return x / m * peak if m > 0 else x


def fade_out(x, dur=0.01):
    n = min(len(x), int(SR * dur))
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n)
    return x


def save(name, x, peak=0.9):
    x = fade_out(norm(x, peak))
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


# ------------------------------------------------------------------ guns
def gunshot(body_f=110, crack=1.0, length=0.35, tail=0.6, boom=1.0, bright=6000, mech=1.0, room=0.35):
    dur = length + tail
    n = noise(dur)
    crack_s = hp(n, 1500) * env(len(n), 0.0005, 0.012) * crack
    blast = lp(n, bright) * env(len(n), 0.001, length * 0.18)
    thump = sweep(body_f * 2.2, body_f * 0.45, dur) * env(int(SR * dur), 0.001, length * 0.25) * boom
    low = lp(brown(dur), 300) * env(int(SR * dur), 0.003, length * 0.5) * boom * 0.8
    tail_s = lp(noise(dur), 1800) * env(int(SR * dur), 0.02, tail * 0.35) * 0.18
    mech_s = pad(np.zeros(int(SR * 0.05)), 0)
    click = np.concatenate([np.zeros(int(SR * 0.045)), bp(noise(0.02), 2500, 7000) * env(int(SR * 0.02), 0.0003, 0.004)]) * 0.35 * mech
    x = mix(crack_s * 0.9, blast, thump * 0.9, low, tail_s, click)
    x = reverb(x, room=room, wet=0.5)
    return np.tanh(x * 1.6)


def gen_guns():
    for v in range(3):
        save("shot_pistol" + ("" if v == 0 else f"_{v}"), gunshot(160 + v * 10, 1.0, 0.18, 0.35, 0.7, 7000, 0.6, 0.25), 0.8)
        save("shot_smg" + ("" if v == 0 else f"_{v}"), gunshot(140 + v * 8, 0.9, 0.14, 0.3, 0.6, 6500, 0.3, 0.2), 0.75)
        save("shot_rifle" + ("" if v == 0 else f"_{v}"), gunshot(95 + v * 6, 1.2, 0.26, 0.55, 1.0, 5500, 0.4, 0.4), 0.95)
        save("shot_shotgun" + ("" if v == 0 else f"_{v}"), gunshot(70 + v * 5, 1.0, 0.36, 0.7, 1.5, 3800, 0.2, 0.45), 0.95)
        save("shot_sniper" + ("" if v == 0 else f"_{v}"), gunshot(80 + v * 4, 1.6, 0.4, 1.1, 1.3, 7000, 0.0, 0.7), 1.0)
    # distant gunfire: no crack, low boom, long tail
    for v in range(3):
        d = 1.4
        boom = lp(noise(0.12), 380 + v * 60) * env(int(SR * 0.12), 0.004, 0.05)
        thud = np.sin(2 * np.pi * (58 + v * 7) * t_(0.3)) * env(int(SR * 0.3), 0.003, 0.09) * 0.6
        save("shot_far" + ("" if v == 0 else f"_{v}"), lp(reverb(pad(mix(boom, thud), d), 0.8, 0.55, 900), 1100), 0.7)
    # dry fire
    save("dry_fire", bp(noise(0.05), 1800, 6000) * env(int(SR * 0.05), 0.0003, 0.006), 0.5)
    # jam: dull metallic clack + rattle
    clack = metal_click(1300, 0.02, 0.9)
    thud = lp(noise(0.08), 650) * env(int(SR * 0.08), 0.0004, 0.025)
    rattle = pad(np.zeros(int(SR * 0.05)), 0.05)
    rattle = np.concatenate([rattle, metal_click(2600, 0.008, 0.4)])
    save("jam", mix(clack, thud, rattle), 0.65)


def metal_click(f=3200, d=0.012, amp=1.0):
    n = int(SR * 0.08)
    t = np.arange(n) / SR
    s = (np.sin(2 * np.pi * f * t) * 0.5 + np.sin(2 * np.pi * f * 1.73 * t) * 0.3) * np.exp(-t / d)
    s += bp(rng.uniform(-1, 1, n), 1500, 8000) * np.exp(-t / (d * 0.4))
    return s * amp


def seq(parts):
    """parts: list of (start_time, samples)"""
    n = max(int(st * SR) + len(s) for st, s in parts)
    out = np.zeros(n)
    for st, s in parts:
        i = int(st * SR)
        out[i:i + len(s)] += s
    return out


def gen_mech():
    save("reload_out", seq([(0, metal_click(2400, 0.02)), (0.05, metal_click(1400, 0.03, 0.6)),
                            (0.09, lp(noise(0.1), 2500) * env(int(SR * 0.1), 0.005, 0.03) * 0.4)]), 0.6)
    save("reload_in", seq([(0, lp(noise(0.06), 3000) * env(int(SR * 0.06), 0.002, 0.02) * 0.5),
                           (0.05, metal_click(2900, 0.015)), (0.16, metal_click(3600, 0.012, 0.9))]), 0.7)
    save("equip", seq([(0, lp(noise(0.15), 2200) * env(int(SR * 0.15), 0.01, 0.05) * 0.5), (0.1, metal_click(2600, 0.02, 0.6))]), 0.5)
    save("click", metal_click(4200, 0.006, 0.6), 0.35)
    # pump action
    save("pump", seq([(0, metal_click(1600, 0.03)), (0.12, metal_click(2000, 0.025))]), 0.6)


def gen_impacts():
    for v in range(3):
        rico = sweep(3400 + v * 300, 1200 + v * 200, 0.35) * env(int(SR * 0.35), 0.002, 0.12) * 0.4
        rico += hp(noise(0.35), 2000) * env(int(SR * 0.35), 0.0005, 0.01)
        save("ricochet" + ("" if v == 0 else f"_{v}"), rico, 0.45)
        flesh = lp(noise(0.15), 900) * env(int(SR * 0.15), 0.001, 0.03) + sweep(180, 60, 0.15) * env(int(SR * 0.15), 0.001, 0.04) * 0.7
        flesh += bp(noise(0.15), 600, 2500) * env(int(SR * 0.15), 0.004, 0.02) * 0.4
        save("hit_flesh" + ("" if v == 0 else f"_{v}"), flesh, 0.7)
    t = t_(0.28)
    w = bp(noise(0.28), 900, 3800) * np.exp(-((t - 0.12) / 0.05) ** 2)
    save("whiz", w * (1 + 0.5 * np.sin(2 * np.pi * 40 * t)), 0.55)
    # deaths
    grunt = sweep(170, 90, 0.45, "saw") * env(int(SR * 0.45), 0.02, 0.15)
    grunt = bp(grunt, 200, 1400) + lp(noise(0.45), 600) * env(int(SR * 0.45), 0.01, 0.1) * 0.3
    save("death_human", seq([(0, grunt), (0.3, lp(noise(0.2), 400) * env(int(SR * 0.2), 0.002, 0.05) * 0.8)]), 0.7)
    yelp = bp(sweep(1300, 500, 0.35, "saw"), 400, 3000) * env(int(SR * 0.35), 0.005, 0.12)
    save("death_hound", yelp, 0.7)


def footstep(kind):
    d = 0.12
    nn = int(SR * d)
    if kind == "grass":
        s = bp(noise(d), 1500, 7000) * env(nn, 0.008, 0.03) * 0.6 + lp(noise(d), 300) * env(nn, 0.002, 0.02) * 0.5
    elif kind == "hard":
        s = bp(noise(d), 800, 5000) * env(nn, 0.0005, 0.012) + lp(noise(d), 250) * env(nn, 0.001, 0.02) * 0.8
    elif kind == "wood":
        t = np.arange(nn) / SR
        s = np.sin(2 * np.pi * rng.uniform(150, 200) * t) * np.exp(-t / 0.03) + bp(noise(d), 500, 3000) * env(nn, 0.0005, 0.01) * 0.6
    else:
        s = bp(noise(d), 400, 3000) * env(nn, 0.004, 0.025) + lp(noise(d), 200) * env(nn, 0.002, 0.03) * 0.6
    return s


def gen_steps():
    for kind in ["grass", "hard", "wood", "dirt"]:
        for v in range(4):
            save(f"step_{kind}" + ("" if v == 0 else f"_{v}"), footstep(kind), 0.5)
    t = t_(0.9)
    br = bp(noise(0.9), 500, 3000) * (np.sin(np.pi * t / 0.9) ** 2) * (0.6 + 0.4 * np.sin(2 * np.pi * 2.2 * t))
    save("breath", br, 0.4)
    use = seq([(0, bp(noise(0.3), 1500, 6000) * env(int(SR * 0.3), 0.02, 0.1) * 0.5), (0.25, metal_click(1800, 0.02, 0.4)),
               (0.4, bp(noise(0.4), 2000, 8000) * env(int(SR * 0.4), 0.05, 0.12) * 0.3)])
    save("use_med", use, 0.45)
    eat = seq([(i * 0.18, lp(noise(0.1), 1500) * env(int(SR * 0.1), 0.005, 0.03)) for i in range(4)])
    save("use_food", eat, 0.45)


def gen_hound():
    t = t_(0.9)
    g = sweep(95, 75, 0.9, "saw") * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t))
    g = bp(g, 80, 900) + bp(noise(0.9), 200, 900) * 0.35
    g *= np.sin(np.pi * t / 0.9) ** 0.5
    save("hound_growl", g, 0.75)
    for v in range(3):
        d = 0.22
        f0 = 520 + v * 60
        b = bp(sweep(f0, f0 * 0.6, d, "saw"), 300, 2600) * env(int(SR * d), 0.004, 0.06)
        b += bp(noise(d), 800, 3000) * env(int(SR * d), 0.002, 0.03) * 0.5
        b = seq([(0, b), (0.16, b * 0.7)])
        save("hound_bark" + ("" if v == 0 else f"_{v}"), np.tanh(b * 2), 0.8)
    bite = seq([(0, hp(noise(0.05), 1200) * env(int(SR * 0.05), 0.0003, 0.008)), (0.01, lp(noise(0.12), 700) * env(int(SR * 0.12), 0.002, 0.03))])
    save("hound_bite", bite, 0.8)
    save("hound_yelp", bp(sweep(900, 1500, 0.16, "saw"), 500, 3500) * env(int(SR * 0.16), 0.003, 0.06), 0.7)


def gen_ui():
    t = t_(0.9)
    chime = sum(np.sin(2 * np.pi * f * t) * np.exp(-t / 0.35) * a for f, a in [(523, 0.5), (659, 0.4), (784, 0.35), (1046, 0.2)])
    save("extract", chime, 0.6)
    save("ui_open", seq([(0, bp(noise(0.12), 600, 4000) * env(int(SR * 0.12), 0.01, 0.04))]), 0.4)
    save("ui_pick", seq([(0, bp(noise(0.06), 1500, 6000) * env(int(SR * 0.06), 0.002, 0.015))]), 0.35)
    save("ui_drop", seq([(0, lp(noise(0.08), 1200) * env(int(SR * 0.08), 0.002, 0.02)), (0.01, metal_click(1500, 0.01, 0.3))]), 0.4)
    save("ui_buy", seq([(0, metal_click(3000, 0.04, 0.7)), (0.06, metal_click(3800, 0.05, 0.6))]), 0.45)
    save("ui_error", bp(sweep(220, 180, 0.18, "sq"), 150, 1500) * env(int(SR * 0.18), 0.003, 0.08), 0.35)
    save("search", seq([(i * 0.11, bp(noise(0.09), 700, 4000) * env(int(SR * 0.09), 0.006, 0.03) * rng.uniform(0.5, 1)) for i in range(6)]), 0.4)


def gen_ambience():
    dur = 24.0
    t = t_(dur)
    wind = lp(brown(dur), 500) * (0.55 + 0.45 * np.sin(2 * np.pi * t / 8.0) * np.sin(2 * np.pi * t / 5.3 + 1))
    wind += bp(noise(dur), 300, 1200) * 0.06 * (0.5 + 0.5 * np.sin(2 * np.pi * t / 6.0))
    amb = wind * 0.6
    # crickets (dusk)
    cr = np.zeros_like(t)
    for k in range(2):
        f = 4300 + k * 500
        gate = (np.sin(2 * np.pi * (14 + k * 3) * t) > 0.3).astype(float) * (np.sin(2 * np.pi * t / (3.1 + k)) > -0.2)
        cr += np.sin(2 * np.pi * f * t) * gate * 0.025
    amb += lp(cr, 7000)
    # distant birds
    for i in range(7):
        st = rng.uniform(0.5, dur - 2)
        for j in range(rng.integers(2, 5)):
            f0 = rng.uniform(1800, 3200)
            ch = sweep(f0, f0 * rng.uniform(1.2, 1.6), 0.09) * env(int(SR * 0.09), 0.01, 0.03) * 0.05
            i0 = int((st + j * 0.14) * SR)
            amb[i0:i0 + len(ch)] += ch
    # seamless loop crossfade
    xf = int(SR * 1.5)
    amb[:xf] = amb[:xf] * np.linspace(0, 1, xf) + amb[-xf:] * np.linspace(1, 0, xf)
    amb = amb[:-xf]
    save("amb_forest", amb, 0.5)
    # campfire crackle loop
    d = 6.0
    c = lp(brown(d), 300) * 0.3
    for i in range(60):
        st = rng.uniform(0, d - 0.05)
        p = hp(noise(0.02), 2000) * env(int(SR * 0.02), 0.0003, 0.003) * rng.uniform(0.2, 1.0)
        i0 = int(st * SR)
        c[i0:i0 + len(p)] += p
    save("fire_loop", c, 0.4)
    # rain loop: hiss + dense droplets + soft rumble
    d = 12.0
    t = t_(d)
    r = bp(noise(d), 800, 7000) * 0.35 + lp(brown(d), 200) * 0.25
    r *= 0.85 + 0.15 * np.sin(2 * np.pi * t / 4.7)
    for i in range(900):
        st = rng.uniform(0, d - 0.03)
        f = rng.uniform(1500, 5000)
        n = int(SR * 0.012)
        drop = np.sin(2 * np.pi * f * np.arange(n) / SR) * env(n, 0.0005, 0.006) * rng.uniform(0.05, 0.25)
        i0 = int(st * SR)
        r[i0:i0 + n] += drop
    xf = int(SR * 1.0)
    r[:xf] = r[:xf] * np.linspace(0, 1, xf) + r[-xf:] * np.linspace(1, 0, xf)
    r = r[:-xf]
    save("amb_rain", r, 0.5)
    # night: low wind, crickets, an owl
    d = 20.0
    t = t_(d)
    n_ = lp(brown(d), 300) * 0.35
    cr = np.zeros_like(t)
    for k in range(3):
        f = 3900 + k * 420
        gate = (np.sin(2 * np.pi * (11 + k * 2.5) * t) > 0.25).astype(float) * (np.sin(2 * np.pi * t / (2.7 + k * 0.8) + k) > -0.4)
        cr += np.sin(2 * np.pi * f * t) * gate * 0.04
    n_ += lp(cr, 7000)
    for st in (4.0, 4.55, 13.0, 13.6):
        nn = int(SR * 0.38)
        hoot = np.sin(2 * np.pi * (420 + 30 * np.sin(np.arange(nn) / SR * 9)) * np.arange(nn) / SR) * env(nn, 0.06, 0.25) * 0.12
        i0 = int(st * SR)
        n_[i0:i0 + nn] += hoot
    xf = int(SR * 1.5)
    n_[:xf] = n_[:xf] * np.linspace(0, 1, xf) + n_[-xf:] * np.linspace(1, 0, xf)
    n_ = n_[:-xf]
    save("amb_night", n_, 0.45)


def gen_world():
    # hammering + saw rasp for construction
    parts = []
    for i, st in enumerate([0.0, 0.32, 0.6, 1.1, 1.38]):
        thump = lp(noise(0.12), 900) * env(int(SR * 0.12), 0.001, 0.03)
        parts.append((st, mix(thump, metal_click(1800 + i * 90, 0.03, 0.6))))
    rasp = bp(noise(0.5), 1500, 5000) * (0.5 + 0.5 * np.sin(2 * np.pi * 7 * t_(0.5))) * env(int(SR * 0.5), 0.05, 0.3) * 0.4
    parts.append((1.7, rasp))
    save("build", reverb(seq(parts), 0.2, 0.2), 0.7)
    # plane flyover: detuned saw drone with doppler, rising then falling
    d = 8.0
    t = t_(d)
    k = t / d
    fmul = 1.06 - 0.12 * (1 / (1 + np.exp(-(k - 0.5) * 10)))
    drone = np.zeros_like(t)
    for f0, a in [(78, 1.0), (79.3, 0.8), (156, 0.4), (234, 0.2)]:
        ph = 2 * np.pi * np.cumsum(f0 * fmul) / SR
        drone += (2 * ((ph / (2 * np.pi)) % 1) - 1) * a
    drone = lp(drone, 700) * 0.5 + lp(brown(d), 250) * 0.6
    amp = np.exp(-((k - 0.5) / 0.22) ** 2)
    save("plane", drone * amp, 0.7)
    # bullet impacts by material: dull wooden thock, gritty concrete crack
    for v in range(3):
        d = 0.14
        n = int(SR * d)
        tt = np.arange(n) / SR
        thock = np.sin(2 * np.pi * rng.uniform(150, 230) * tt) * np.exp(-tt / 0.022) * 0.8 + bp(noise(d), 300, 2200) * env(n, 0.001, 0.03) * 0.7
        save("hit_wood" + ("" if v == 0 else f"_{v}"), thock, 0.55)
        crack = bp(noise(d), 1200, 6000) * env(n, 0.0005, 0.012) * 1.2 + bp(noise(d), 200, 1200) * env(n, 0.001, 0.05) * 0.5
        save("hit_concrete" + ("" if v == 0 else f"_{v}"), crack, 0.55)
    # crows: harsh nasal caws (1-3 per call) and a wing flutter
    for v in range(3):
        parts = []
        t0 = 0.0
        for k in range(int(rng.integers(1, 4))):
            d = rng.uniform(0.22, 0.32)
            n = int(SR * d)
            tt = np.arange(n) / SR
            f0 = rng.uniform(430, 560) * (1 - 0.25 * tt / d)
            ph = 2 * np.pi * np.cumsum(f0) / SR
            tone = sum(np.sign(np.sin(ph * h)) * (0.6 / h) for h in (1, 2, 3))
            c = bp(tone + noise(d) * 0.5, 500, 3200) * env(n, 0.01, d * 0.6)
            parts.append((t0, c))
            t0 += d + rng.uniform(0.08, 0.18)
        save("crow" + ("" if v == 0 else f"_{v}"), reverb(seq(parts), 0.5, 0.25, 2500), 0.55)
    d = 0.9
    n = int(SR * d)
    tt = np.arange(n) / SR
    flap = np.maximum(0, np.sin(2 * np.pi * 11 * tt)) ** 3
    save("wings", bp(noise(d), 250, 2600) * flap * np.exp(-tt / 0.45), 0.5)
    # thunder: far rumble (rolling low noise) and a close strike (crack + rumble)
    for v in range(2):
        d = 5.0
        n = int(SR * d)
        tt = np.arange(n) / SR
        rolls = np.zeros(n)
        for _ in range(5):
            c = rng.uniform(0.2, 3.2)
            w = rng.uniform(0.25, 0.7)
            rolls += np.exp(-((tt - c) / w) ** 2) * rng.uniform(0.5, 1.0)
        rum = lp(noise(d), 140, 3) * rolls * np.minimum(1.0, tt / 0.25) * np.exp(-tt / 2.2)
        save("thunder" + ("" if v == 0 else f"_{v}"), reverb(rum, 0.9, 0.5, 600), 0.85)
    d = 4.5
    n = int(SR * d)
    tt = np.arange(n) / SR
    crack = hp(noise(d), 900) * np.exp(-tt / 0.05) * 1.2 + bp(noise(d), 200, 2500) * np.exp(-tt / 0.25) * 0.6
    rum = lp(noise(d), 160, 3) * np.exp(-((tt - 0.6) / 0.9) ** 2) * 1.6 + lp(noise(d), 110, 3) * np.exp(-tt / 2.0)
    save("thunder_close", reverb(crack + rum, 0.8, 0.4, 1500), 0.95)
    # knife: swoosh + stab
    d = 0.2
    n = int(SR * d)
    tt = np.arange(n) / SR
    sw = bp(noise(d), 900, 5000) * np.sin(np.pi * np.minimum(1.0, tt / d)) ** 2
    save("swoosh", sw, 0.45)
    stab = mix(lp(noise(0.12), 500) * env(int(SR * 0.12), 0.001, 0.04) * 1.4, metal_click(2200, 0.006, 0.25))
    save("stab", stab, 0.7)
    # distant hound howls: rising-falling tonal glide with vibrato, far away (reverb + low-pass)
    for v, base in enumerate([360, 310]):
        d = 2.6
        n = int(SR * d)
        tt = np.arange(n) / SR
        k = tt / d
        f = base + 280 * np.sin(np.pi * np.minimum(1.0, k * 1.3)) ** 0.8 - 60 * k
        f = f * (1 + 0.012 * np.sin(2 * np.pi * 5.5 * tt))
        ph = 2 * np.pi * np.cumsum(f) / SR
        tone = np.sin(ph) * 0.6 + np.sin(2 * ph) * 0.25 + np.sin(3 * ph) * 0.1
        amp = np.minimum(1.0, tt / 0.35) * np.exp(-np.maximum(0, tt - 1.6) / 0.5)
        howl = tone * amp + bp(noise(d), 300, 1500) * amp * 0.08
        save("howl" + ("" if v == 0 else f"_{v}"), lp(reverb(howl, 0.9, 0.55, 1500), 1600), 0.6)
    # grenade: pin, bounce, explosion (near + far)
    pin = metal_click(2600, 0.01, 0.7)
    spoon = pad(np.zeros(int(SR * 0.09)), 0.09)
    spoon = np.concatenate([spoon, metal_click(1800, 0.012, 0.5)])
    save("grenade_pin", mix(pin, spoon), 0.55)
    save("grenade_bounce", mix(metal_click(900, 0.012, 0.7), lp(noise(0.04), 600) * env(int(SR * 0.04), 0.0005, 0.01)), 0.5)
    d = 2.4
    n = int(SR * d)
    tt = np.arange(n) / SR
    boom = lp(noise(d), 150) * np.exp(-tt / 0.4) * 2.2
    body = lp(noise(d), 1100) * np.exp(-tt / 0.1)
    crack = hp(noise(0.03), 2000) * env(int(SR * 0.03), 0.0002, 0.008)
    sub = np.sin(2 * np.pi * (52 - 18 * tt) * tt) * np.exp(-tt / 0.3) * 0.9
    debris = bp(noise(d), 2000, 6000) * np.exp(-np.maximum(0, tt - 0.25) / 0.35) * (tt > 0.2) * 0.12
    x = mix(boom, body * 0.8, crack * 0.9, sub, debris)
    save("explosion", reverb(x, 0.6, 0.35, 1800), 0.97)
    save("explosion_far", lp(reverb(x, 0.9, 0.6, 700), 700), 0.75)
    # flare ignition: pop + fizzing hiss
    d = 1.4
    n = int(SR * d)
    tt = np.arange(n) / SR
    hiss = bp(noise(d), 1800, 7500) * (0.55 + 0.45 * np.abs(np.sin(2 * np.pi * 13 * tt))) * np.minimum(1.0, tt / 0.05) * np.exp(-tt / 0.9)
    pop = lp(noise(0.05), 900) * env(int(SR * 0.05), 0.0005, 0.015)
    save("flare", mix(pop * 1.5, hiss), 0.6)
    # truck engine: rumble swelling in, idling, a short horn
    d = 3.2
    n = int(SR * d)
    tt = np.arange(n) / SR
    rum = lp(noise(d), 200) * 1.3 + np.sin(2 * np.pi * 46 * tt + 2.5 * np.sin(2 * np.pi * 7 * tt)) * 0.45
    rum *= np.minimum(1.0, tt / 1.4) * (0.8 + 0.2 * np.sin(2 * np.pi * 11 * tt))
    horn_t = tt[: int(SR * 0.35)]
    horn = (np.sign(np.sin(2 * np.pi * 330 * horn_t)) * 0.3 + np.sin(2 * np.pi * 415 * horn_t) * 0.3) * np.minimum(1.0, horn_t / 0.02) * np.exp(-np.maximum(0, horn_t - 0.25) / 0.03)
    horn = lp(horn, 2500)
    full = rum.copy()
    s0 = int(SR * 2.2)
    full[s0:s0 + len(horn)] += horn * 0.9
    save("truck", full, 0.75)
    # crate landing: thud + rustle of the chute
    th = lp(noise(0.4), 300) * env(int(SR * 0.4), 0.002, 0.08)
    ru = bp(noise(0.9), 400, 3000) * env(int(SR * 0.9), 0.05, 0.3) * 0.3
    save("drop_land", seq([(0, th), (0.05, ru), (0.0, metal_click(900, 0.06, 0.6))]), 0.8)
    # radio static with two beeps
    st = bp(noise(0.9), 500, 4500) * (0.6 + 0.4 * np.sin(2 * np.pi * 13 * t_(0.9))) * 0.35
    beep = np.sin(2 * np.pi * 1200 * t_(0.09)) * env(int(SR * 0.09), 0.005, 0.06)
    save("radio", seq([(0, st), (0.25, beep), (0.45, beep)]), 0.5)
    # geiger counter clicks
    for v in range(3):
        n = int(SR * 0.012)
        clk = hp(noise(0.012), 2500 + v * 400) * env(n, 0.0002, 0.0015 + v * 0.0004)
        save("geiger" + ("" if v == 0 else f"_{v}"), clk, 0.5)
    # generator hum loop (2 s, seamless: whole number of cycles)
    d = 2.0
    t = t_(d)
    hum = sum(np.sin(2 * np.pi * f * t + k) * a for k, (f, a) in enumerate([(50, 1.0), (100, 0.6), (150, 0.35), (200, 0.2), (300, 0.08)]))
    chug = (0.75 + 0.25 * np.sin(2 * np.pi * 12.5 * t)) ** 2
    hum = lp(hum * chug, 900) + lp(noise(d), 1500) * 0.08 * chug
    save("gen_hum", hum, 0.5)


def gen_feedback():
    """Hit confirmation ticks and the low-health heartbeat."""
    d = 0.05
    n = int(SR * d)
    tt = np.arange(n) / SR
    tick = np.sin(2 * np.pi * 2600 * tt) * np.exp(-tt / 0.008) * 0.6 + bp(noise(d), 3000, 9000) * env(n, 0.0005, 0.006) * 0.4
    save("hitmark", tick, 0.4)
    d = 0.16
    n = int(SR * d)
    tt = np.arange(n) / SR
    low = np.sin(2 * np.pi * 1300 * tt) * np.exp(-tt / 0.025)
    save("killmark", seq([(0, tick), (0.05, low * 0.8)]), 0.5)

    def thump(f, dur, amp):
        m = int(SR * dur)
        t2 = np.arange(m) / SR
        return np.sin(2 * np.pi * f * t2 * (1 - t2 * 0.8)) * np.exp(-t2 / 0.05) * (1 - np.exp(-t2 / 0.004)) * amp
    for v in range(3):
        d = 0.32
        n = int(SR * d)
        out = np.zeros(n)
        for k in range(int(rng.integers(5, 9))):
            st = rng.uniform(0, d - 0.06)
            ln = rng.uniform(0.02, 0.06)
            m = int(SR * ln)
            seg = bp(noise(ln), 1800, 7000) * env(m, 0.002, ln * 0.4) * rng.uniform(0.4, 1.0)
            i0 = int(st * SR)
            out[i0:i0 + m] += seg[: n - i0]
        out += bp(noise(d), 600, 2500) * env(n, 0.03, 0.12) * 0.25
        save("rustle" + ("" if v == 0 else f"_{v}"), out, 0.5)
    save("heartbeat", lp(seq([(0, thump(52, 0.24, 1.0)), (0.27, thump(45, 0.24, 0.7))]), 400), 0.75)
    # a valuable turns up while searching: two soft bell notes
    def bell(f, dur, amp):
        m = int(SR * dur)
        t3 = np.arange(m) / SR
        return (np.sin(2 * np.pi * f * t3) + 0.35 * np.sin(2 * np.pi * f * 2.76 * t3) * np.exp(-t3 / 0.08)) * np.exp(-t3 / 0.32) * (1 - np.exp(-t3 / 0.004)) * amp
    save("find_rare", seq([(0, bell(1318.5, 0.9, 0.8)), (0.11, bell(1975.5, 0.9, 0.65))]), 0.5)
    # spent casings on a hard floor: a bright tink and a couple of smaller bounces
    for v in range(3):
        d = 0.24
        n = int(SR * d)
        out = np.zeros(n)
        for st, amp in [(0.0, 1.0), (rng.uniform(0.05, 0.09), 0.45), (rng.uniform(0.12, 0.17), 0.18)]:
            m = int(SR * 0.06)
            tt = np.arange(m) / SR
            f0 = rng.uniform(4200, 5600)
            tone = (np.sin(2 * np.pi * f0 * tt) + 0.6 * np.sin(2 * np.pi * f0 * 1.47 * tt) + 0.3 * np.sin(2 * np.pi * f0 * 2.09 * tt)) * np.exp(-tt / 0.014)
            tone = tone + bp(noise(0.06), 3000, 9000) * np.exp(-tt / 0.003) * 0.5
            i0 = int(st * SR)
            out[i0:i0 + m] += tone[: n - i0] * amp
        save("casing" + ("" if v == 0 else f"_{v}"), out, 0.5)
    # spotted: a low hit under a short, tense swell (minor-second cluster) and a breath of hiss
    d = 1.7
    n = int(SR * d)
    t2 = np.arange(n) / SR
    boom = np.sin(2 * np.pi * (46 + 34 * np.exp(-t2 * 16)) * t2) * np.exp(-t2 * 4.0) * (1 - np.exp(-t2 / 0.003))
    sw = np.minimum(1.0, t2 / 0.05) * np.exp(-np.maximum(0.0, t2 - 0.22) * 2.4)
    cl = np.zeros(n)
    for f0 in (233.1, 246.9, 349.2):
        ph = f0 * t2 * (1 + 0.004 * np.sin(2 * np.pi * 5.5 * t2))
        cl += 2 * (ph % 1.0) - 1
    cl = lp(cl, 1600) * sw * 0.32
    hiss = bp(noise(d), 2500, 7000) * np.exp(-t2 * 8) * 0.1
    save("stinger", fade_out(boom * 0.9 + cl + hiss, 0.2), 0.6)
    # ringing ears after a close blast; a gust of wind
    d = 3.2
    n = int(SR * d)
    t2 = np.arange(n) / SR
    ring = (np.sin(2 * np.pi * 3700 * t2) + 0.6 * np.sin(2 * np.pi * 3733 * t2)) * np.minimum(1.0, t2 / 0.08) * np.exp(-t2 / 1.3)
    save("tinnitus", ring, 0.3)
    d = 4.5
    n = int(SR * d)
    t2 = np.arange(n) / SR
    swell = np.sin(np.pi * np.clip(t2 / d, 0, 1)) ** 1.6 * (0.75 + 0.25 * np.sin(2 * np.pi * 0.9 * t2))
    gust = (lp(noise(d), 700) * 0.9 + bp(noise(d), 900, 2400) * 0.25) * swell
    save("wind_gust", gust, 0.6)
    # wet footsteps (rain on grass / dirt): a soft step plus a squelch
    for v in range(4):
        d = 0.16
        nn = int(SR * d)
        base = footstep("dirt") * 0.8
        sq = np.zeros(nn)
        for j in range(3):
            st = int(SR * rng.uniform(0.005, 0.05))
            m = int(SR * rng.uniform(0.02, 0.05))
            seg = bp(rng.uniform(-1, 1, m), 900, 4200) * env(m, 0.002, m / SR * 0.35) * rng.uniform(0.4, 0.8)
            sq[st:st + m] += seg[: nn - st]
        out = np.zeros(nn)
        out[: len(base)] += base[:nn]
        save("step_wet" + ("" if v == 0 else f"_{v}"), out + sq, 0.5)
    save("torch_click", seq([(0, metal_click(2600, 0.008, 0.8)), (0.035, metal_click(1900, 0.01, 0.55))]), 0.4)
    # flies over a corpse: a few buzzing voices drifting in pitch and loudness
    d = 2.6
    n = int(SR * d)
    t2 = np.arange(n) / SR
    out = np.zeros(n)
    for j in range(3):
        f0 = rng.uniform(180, 250)
        wob = f0 * (1 + 0.08 * np.sin(2 * np.pi * rng.uniform(0.3, 0.9) * t2 + rng.uniform(0, 6)) + 0.03 * np.sin(2 * np.pi * rng.uniform(3, 7) * t2))
        ph = 2 * np.pi * np.cumsum(wob) / SR
        tone = np.sign(np.sin(ph)) * 0.3 + np.sin(ph) * 0.7 + 0.3 * np.sin(2 * ph)
        am = 0.5 + 0.5 * np.sin(2 * np.pi * rng.uniform(0.2, 0.6) * t2 + rng.uniform(0, 6)) ** 2
        out += tone * am
    out = bp(out, 150, 3000) * np.minimum(1, t2 / 0.3) * np.minimum(1, (d - t2) / 0.4)
    save("flies", out, 0.35)
    # morning birds: woodpecker drumming, short whistled songs
    for v in range(2):
        parts = []
        k = int(rng.integers(12, 19))
        for j in range(k):
            m = int(SR * 0.012)
            click = bp(noise(0.012), 700, 3200) * env(m, 0.0005, 0.004) * (1.0 - j / (k + 4))
            parts.append((j / 16.5, click))
        save("bird_peck" + ("" if v == 0 else f"_{v}"), reverb(seq(parts), 0.35, 0.2, 2500), 0.4)
    for v in range(3):
        parts = []
        st = 0.0
        for j in range(int(rng.integers(3, 7))):
            d = rng.uniform(0.06, 0.13)
            m = int(SR * d)
            t2 = np.arange(m) / SR
            f0 = rng.uniform(2600, 4200)
            f1 = f0 * rng.uniform(0.7, 1.35)
            fr = f0 + (f1 - f0) * (t2 / d) + 120 * np.sin(2 * np.pi * 32 * t2)
            ph = 2 * np.pi * np.cumsum(fr) / SR
            parts.append((st, np.sin(ph) * env(m, 0.008, d * 0.5)))
            st += d + rng.uniform(0.02, 0.09)
        save("bird_song" + ("" if v == 0 else f"_{v}"), reverb(seq(parts), 0.4, 0.2, 5000), 0.35)


# ------------------------------------------------------------------ content pack "White Tower"
# Runs last: everything above keeps its random sequence, so the older files stay byte-identical.
def _v(name, v):
    return name + ("" if v == 0 else f"_{v}")


def voice(f0, dur, forms=((520, 900), (1000, 1700)), rough=0.5, breath=0.4, bend=None):
    """A throat: jittery saw through two formant bands, plus breath noise. f0 may be a function of 0..1."""
    n = int(SR * dur)
    k = np.linspace(0, 1, n)
    f = f0(k) if callable(f0) else np.full(n, float(f0))
    jit = lp(rng.normal(0, 1, n), 22) * 26.0 * rough
    ph = np.cumsum(np.maximum(20.0, f * (1 + jit * 0.05))) / SR
    saw = 2 * (ph % 1.0) - 1
    flut = 1 - rough * 0.6 * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(24 + 8 * lp(rng.normal(0, 1, n), 6) * 12) / SR))
    out = np.zeros(n)
    for i, (lo, hi) in enumerate(forms):
        out += bp(saw * flut, lo, hi) * (1.0 if i == 0 else 0.6)
    out += lp(saw, 260) * 0.5 + bp(rng.uniform(-1, 1, n), 700, 3600) * breath * flut
    return out


def swell(n, a=0.15, b=0.35):
    k = np.linspace(0, 1, n)
    return np.minimum(1, k / a) * np.minimum(1, (1 - k) / b)


def gen_tower_guns():
    for v in range(3):
        # heavy revolver: a hard flat crack over a big thump
        save(_v("shot_revolver", v), gunshot(92 + v * 6, 1.5, 0.26, 0.5, 1.35, 5200, 0.0, 0.35), 0.95)
        # 5.45 carbine: higher, drier and shorter than the 7.62 rifle
        save(_v("shot_carbine", v), gunshot(132 + v * 8, 1.45, 0.17, 0.42, 0.7, 7600, 0.5, 0.3), 0.88)
        # semi-auto marksman rifle: between the rifle and the bolt gun
        save(_v("shot_dmr", v), gunshot(86 + v * 5, 1.5, 0.32, 0.8, 1.15, 6200, 0.5, 0.55), 0.97)
        # light machine gun: slack heavy action, more metal
        save(_v("shot_lmg", v), gunshot(84 + v * 6, 1.05, 0.24, 0.45, 1.15, 4800, 1.1, 0.35), 0.95)
        # suppressed: a cough of gas and the bolt clacking, hardly any crack
        n = int(SR * 0.32)
        puff = lp(noise(0.32), 1500 + v * 160) * env(n, 0.002, 0.035)
        low = np.sin(2 * np.pi * (120 + v * 9) * t_(0.32)) * env(n, 0.002, 0.03) * 0.5
        air = bp(noise(0.32), 1800, 5200) * env(n, 0.004, 0.05) * 0.16
        bolt = np.zeros(n)
        for st, amp in ((0.035, 0.5), (0.085, 0.36)):
            c = metal_click(2100 + v * 130, 0.01, amp)
            i0 = int(st * SR)
            bolt[i0:i0 + len(c)] += c[: n - i0]
        save(_v("shot_sub", v), np.tanh((puff + low + air + bolt) * 1.3), 0.6)


def gen_tower_steps():
    # snow: a soft squeaky crunch - short grains packed into the step, duller at the end
    for v in range(4):
        d = 0.19
        n = int(SR * d)
        out = lp(noise(d), 420) * env(n, 0.004, 0.03) * 0.5
        for j in range(16):
            st = int(SR * rng.uniform(0.0, 0.1))
            m = int(SR * rng.uniform(0.004, 0.014))
            seg = bp(rng.uniform(-1, 1, m), 900, 4200) * env(m, 0.0006, m / SR * 0.4) * rng.uniform(0.3, 0.9)
            out[st:st + m] += seg[: n - st]
        sq = np.sin(2 * np.pi * (640 + 60 * v) * t_(d) * (1 + 0.15 * t_(d) / d)) * env(n, 0.02, 0.03) * 0.07
        save(_v("step_snow", v), out + sq, 0.5)
    # tiles: a hard step with a small room around it
    for v in range(3):
        d = 0.14
        n = int(SR * d)
        s = bp(noise(d), 1600, 6500) * env(n, 0.0004, 0.008) + np.sin(2 * np.pi * 310 * t_(d)) * env(n, 0.0005, 0.012) * 0.6
        save(_v("step_tile", v), reverb(s, 0.12, 0.35, 4200), 0.5)


def gen_mutants():
    for v in range(3):
        d = 1.1 + 0.25 * v
        g = voice(lambda k, v=v: 74 + 10 * v + 16 * np.sin(2 * np.pi * (0.7 + 0.2 * v) * k), d, ((380, 760), (900, 1500)), 0.8, 0.35)
        save(_v("mut_groan", v), reverb(g * swell(len(g), 0.25, 0.5), 0.3, 0.25, 2200), 0.6)
    for v in range(2):
        d = 0.75
        g = voice(lambda k, v=v: 150 + 40 * v + 190 * np.minimum(1, k * 3) - 120 * k, d, ((620, 1200), (1500, 2600)), 0.95, 0.7)
        save(_v("mut_alert", v), reverb(np.tanh(g * swell(len(g), 0.05, 0.45) * 2.2), 0.35, 0.3, 3200), 0.85)
    for v in range(2):
        d = 0.34
        g = voice(lambda k, v=v: 120 + 25 * v + 60 * (1 - k), d, ((500, 1000), (1100, 2000)), 0.9, 0.8)
        sw = bp(noise(d), 500, 2600) * swell(int(SR * d), 0.35, 0.4) * 0.5
        save(_v("mut_swing", v), np.tanh((g * swell(len(g), 0.08, 0.5) + sw) * 1.8), 0.7)
    for v in range(2):
        d = 1.15
        g = voice(lambda k, v=v: (190 - 30 * v) * (1 - 0.62 * k), d, ((480, 900), (1000, 1800)), 0.9, 0.6)
        fall = lp(noise(0.25), 380) * env(int(SR * 0.25), 0.003, 0.06)
        save(_v("death_mutant", v), seq([(0, np.tanh(g * swell(len(g), 0.04, 0.7) * 1.6)), (0.7, fall * 1.2)]), 0.75)
    # screamer: a long tearing scream, two voices a rough fifth apart
    d = 1.9
    a = voice(lambda k: 520 + 360 * np.minimum(1, k * 5) + 40 * np.sin(2 * np.pi * 7 * k), d, ((1100, 2000), (2300, 3900)), 1.0, 0.9)
    b = voice(lambda k: 348 + 240 * np.minimum(1, k * 5) + 30 * np.sin(2 * np.pi * 5 * k), d, ((900, 1600), (1900, 3200)), 1.0, 0.6)
    save("mut_scream", reverb(np.tanh((a + b * 0.8) * swell(len(a), 0.06, 0.35) * 2.4), 0.8, 0.45, 4200), 0.95)
    # brute: chest-deep roar, heavy tread, slam
    d = 1.5
    g = voice(lambda k: 52 + 26 * np.sin(np.pi * k), d, ((180, 480), (520, 1100)), 0.9, 0.4)
    sub = np.sin(2 * np.pi * np.cumsum(38 + 14 * np.sin(np.pi * np.linspace(0, 1, len(g)))) / SR)
    save("brute_roar", reverb(np.tanh((g + sub * 0.5) * swell(len(g), 0.1, 0.4) * 2.0), 0.7, 0.4, 1600), 0.95)
    for v in range(2):
        n = int(SR * 0.3)
        th = np.sin(2 * np.pi * (44 + 5 * v) * t_(0.3)) * env(n, 0.003, 0.07) + lp(noise(0.3), 260) * env(n, 0.002, 0.04)
        save(_v("brute_step", v), th, 0.7)
    n = int(SR * 0.9)
    hit = np.sin(2 * np.pi * (34 + 50 * np.exp(-t_(0.9) * 18)) * t_(0.9)) * env(n, 0.002, 0.16) * 1.2
    deb = np.zeros(n)
    for j in range(26):
        st = int(SR * rng.uniform(0.05, 0.6))
        m = int(SR * rng.uniform(0.01, 0.04))
        deb[st:st + m] += (bp(rng.uniform(-1, 1, m), 500, 3200) * env(m, 0.0006, m / SR * 0.35) * rng.uniform(0.1, 0.5))[: n - st]
    save("brute_slam", reverb(hit + lp(noise(0.9), 700) * env(n, 0.002, 0.07) + deb * 0.7, 0.4, 0.3, 1500), 0.95)


def gen_town():
    # empty town: wind through streets, a loose sheet of metal, a far dog. Loops (ends match by cross-fade)
    d = 14.0
    n = int(SR * (d + 1.0))
    tt = np.arange(n) / SR
    g1 = 0.55 + 0.45 * np.sin(2 * np.pi * tt / 7.0 + 0.6) * np.sin(2 * np.pi * tt / 14.0)
    wind = lp(rng.uniform(-1, 1, n), 420) * g1 * 1.6 + bp(rng.uniform(-1, 1, n), 480, 760) * (0.35 + 0.65 * g1) * 0.5
    whist = np.sin(2 * np.pi * np.cumsum(430 + 60 * lp(rng.normal(0, 1, n), 1.2) * 60) / SR) * np.clip(g1 - 0.55, 0, 1) ** 2 * 0.22
    out = wind + lp(whist, 900)
    for st in (2.4, 3.1, 8.9, 11.6):
        c = lp(metal_click(540, 0.12, 1.0), 1400)
        cr = bp(sweep(310, 250, 0.5, "saw"), 260, 900) * env(int(SR * 0.5), 0.12, 0.14) * 0.16
        for i0, s in ((int(st * SR), c * 0.2), (int((st + 0.2) * SR), cr)):
            out[i0:i0 + len(s)] += s[: max(0, n - i0)]
    m = int(SR * 1.0)
    f = np.linspace(0, 1, m)
    out[:m] = out[:m] * f + out[-m:] * (1 - f)
    save("amb_town", out[: n - m], 0.4)
    # lab: ventilation and mains hum
    d = 8.0
    n = int(SR * (d + 1.0))
    tt = np.arange(n) / SR
    hum = sum(np.sin(2 * np.pi * f0 * tt + p) * a for f0, p, a in ((50, 0, 0.5), (100, 1, 0.35), (150, 2, 0.14), (200, 0.5, 0.1)))
    out = hum * (0.85 + 0.15 * np.sin(2 * np.pi * tt / 4.0)) + lp(rng.uniform(-1, 1, n), 500) * 0.5
    out[:m] = out[:m] * f + out[-m:] * (1 - f)
    save("amb_lab", out[: n - m], 0.35)
    # breaker lever: heavy clunk, relays, then the line starts to hum
    n = int(SR * 1.8)
    tt = np.arange(n) / SR
    hm = (np.sin(2 * np.pi * 50 * tt) + 0.6 * np.sin(2 * np.pi * 100 * tt) + 0.3 * np.sign(np.sin(2 * np.pi * 100 * tt))) * np.clip((tt - 0.35) / 0.5, 0, 1) * np.clip((1.8 - tt) / 0.5, 0, 1) * 0.28
    save("breaker", mix(seq([(0, metal_click(700, 0.05, 1.0)), (0.02, lp(noise(0.12), 500) * env(int(SR * 0.12), 0.001, 0.03)), (0.28, metal_click(1900, 0.012, 0.6)),
                             (0.34, metal_click(2300, 0.01, 0.5)), (0.46, metal_click(1700, 0.012, 0.5))]), hm), 0.75)
    # steel gate: motor, grinding, final clang
    d = 2.8
    n = int(SR * d)
    tt = np.arange(n) / SR
    mot = bp(sweep(64, 72, d, "saw"), 60, 700) * 0.5
    gr = bp(rng.uniform(-1, 1, n), 700, 2600) * (0.4 + 0.6 * np.abs(np.sin(2 * np.pi * 3.1 * tt))) * 0.35
    body_ = (mot + gr) * np.minimum(1, tt / 0.25) * np.clip((2.5 - tt) / 0.1, 0, 1)
    save("gate", reverb(mix(body_, seq([(0, metal_click(600, 0.05, 0.8)), (2.45, metal_click(420, 0.12, 1.3))])), 0.5, 0.35, 2400), 0.8)
    # alarm: two-tone institute siren, loops every 2 s
    d = 2.0
    tt = t_(d)
    f1 = np.where((tt % 1.0) < 0.5, 620.0, 466.0)
    al = np.sign(np.sin(2 * np.pi * np.cumsum(f1) / SR)) * 0.5 + np.sin(2 * np.pi * np.cumsum(f1) / SR) * 0.5
    save("alarm", lp(al, 1700), 0.45)
    # terminal: key clicks and a data chirp
    parts = [(0.0, metal_click(3400, 0.006, 0.6)), (0.12, metal_click(3000, 0.006, 0.6)), (0.22, metal_click(3600, 0.006, 0.5))]
    for j in range(14):
        ln = 0.035
        parts.append((0.45 + j * 0.05, np.sin(2 * np.pi * float(rng.choice([880, 1175, 1320, 1760])) * t_(ln)) * env(int(SR * ln), 0.002, 0.015) * 0.35))
    save("terminal", seq(parts), 0.45)
    # transmitter spinning up (finale): rising drone that settles on a chord
    d = 7.0
    n = int(SR * d)
    k = np.linspace(0, 1, n)
    fr = 40 * (3.0 ** np.minimum(1, k * 1.4))
    ph = 2 * np.pi * np.cumsum(fr) / SR
    dr = np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.35 * np.sin(3 * ph + 0.4) + 0.2 * np.sign(np.sin(ph * 1.005))
    sh = bp(rng.uniform(-1, 1, n), 1500, 6000) * np.clip(k - 0.3, 0, 1) * 0.25
    save("tower_up", (lp(dr, 1600) + sh) * swell(n, 0.3, 0.25), 0.8)


def gen_sparks():
    """A damaged power line: a dry snap, a fizzing arc that breaks off and catches again, a few late ticks."""
    for v in range(3):
        d = 0.62 + 0.14 * v
        n = int(SR * d)
        t = t_(d)
        snap = bp(noise(0.05), 1800, 9000) * env(int(SR * 0.05), 0.0003, 0.005) * 0.9
        low = np.sin(2 * np.pi * (150 - 14 * v) * t_(0.09)) * env(int(SR * 0.09), 0.0006, 0.02) * 0.7
        # the arc hums with twice the mains frequency, cut to pieces by its own crackling
        hum = np.abs(np.sin(2 * np.pi * 50 * t)) ** 6
        gate = lp((rng.uniform(0, 1, n) > 0.9994).astype(float), 60)
        gate = np.clip(gate / max(gate.max(), 1e-6) * 2.2, 0, 1)
        arc = bp(noise(d), 1500, 7500) * (0.3 + 0.7 * hum) * (0.35 + gate) * env(n, 0.004, 0.2 + 0.04 * v) * 1.5
        parts = [(0, mix(snap, low)), (0.006, arc)]
        for j in range(5 + v * 2):
            m = 0.004 + 0.008 * rng.random()
            tick = bp(noise(m), 2200, 8500) * env(int(SR * m), 0.0002, m * 0.4) * rng.uniform(0.12, 0.45)
            parts.append((rng.uniform(0.1, d - 0.05), tick))
        out = np.tanh(reverb(seq(parts), 0.16, 0.22, 4600) * 1.4)
        save(_v("spark", v), out[: int(SR * (d + 0.22))], 0.6)
# ------------------------------------------------------------------ snow
def crackle(g, dur, count, shape, lo, hi, decay=0.0016, tail=1.6):
    """Grains of snow that break one after the other: short bursts, few loud and many quiet ones. shape: list of
    (middle s, width s, share) saying when most of them break."""
    n = int(SR * dur)
    out = np.zeros(n)
    w = np.array([c for _, _, c in shape])
    for i in range(count):
        m, s, _ = shape[g.choice(len(shape), p=w / w.sum())]
        at = abs(g.normal(m, s))
        ln = int(SR * decay * g.uniform(3.0, 7.0))
        k = int(at * SR)
        if k + ln >= n:
            continue
        f = lo * (hi / lo) ** g.random()
        t = np.arange(ln) / SR
        # a click that rings a little at its own pitch, rough at the edges
        b = np.sin(2 * np.pi * f * t + g.uniform(0, 6.28)) * 0.6 + g.uniform(-1, 1, ln) * 0.7
        amp = min(g.pareto(tail) + 0.12, 5.0)
        out[k:k + ln] += b * np.exp(-t / (decay * g.uniform(0.6, 1.5))) * amp
    return out


def creak(g, dur, at, ln, f0, f1, ring):
    """Cold snow sticks and slips under the sole: a quick row of little knocks that get closer together."""
    n = int(SR * dur)
    out = np.zeros(n)
    t = at
    while t < at + ln:
        u = (t - at) / ln
        k = int(t * SR)
        m = int(SR * 0.011)
        if k + m >= n:
            break
        tt = np.arange(m) / SR
        f = ring * g.uniform(0.9, 1.12) * (1.0 + 0.25 * u)
        out[k:k + m] += np.sin(2 * np.pi * f * tt) * np.exp(-tt / 0.0028) * np.sin(np.pi * u) * g.uniform(0.5, 1.0)
        t += 1.0 / (f0 * (f1 / f0) ** u * g.uniform(0.86, 1.16))
    return out


def snow_step(g, dur, shape, count, lo=900.0, hi=6500.0, thump=80.0, low=0.5, squeak=0.3, dull=7000.0, loose=0.0):
    n = int(SR * dur)
    c = crackle(g, dur, count, shape, lo, hi)
    # under the grains the snow gives way as a whole: soft noise that follows the same push
    e = sum(a * np.exp(-((np.arange(n) / SR - m) / (s * 1.5)) ** 2) for m, s, a in shape)
    body_ = bp(g.uniform(-1, 1, n), lo * 0.45, hi * 0.55) * e
    t = np.arange(n) / SR
    m0 = shape[0][0]
    th = np.sin(2 * np.pi * thump * (t + 0.02 * np.exp(-t / 0.02))) * np.minimum(1, t / 0.006) * np.exp(-np.maximum(0, t - m0 * 0.5) / 0.045)
    th += lp(g.uniform(-1, 1, n), thump * 3.5) * 4.0 * np.exp(-((t - m0) / 0.045) ** 2)
    x = norm(c, 1.0) * 0.85 + norm(body_, 1.0) * 0.42 + norm(th, 1.0) * low
    if squeak > 0:
        x += norm(creak(g, dur, m0 * 0.6, (shape[-1][0] - m0 * 0.6) * g.uniform(0.7, 1.1), g.uniform(70, 95), g.uniform(120, 175), g.uniform(620, 980)), 1.0) * squeak
    if loose > 0:                                  # what flies up comes down again
        x += norm(hp(g.uniform(-1, 1, n), 2600), 1.0) * loose * np.clip((t - m0) / 0.03, 0, 1) * np.exp(-np.maximum(0, t - m0 - 0.03) / 0.07)
    x = lp(x, dull)
    return np.tanh(norm(x, 1.0) * 1.5)


def gen_snow():
    """Steps in deep snow (Actor.foot_down): they replace the thin ones of gen_tower_steps. Own random numbers, so all
    the sounds before stay as they are."""
    g = np.random.default_rng(2612)
    for v in range(6):             # walking: the heel breaks in, then the sole rolls over it
        roll = g.uniform(0.125, 0.165)
        save(_v("step_snow", v), snow_step(g, 0.32, [(0.042, 0.020, 1.0), (roll, 0.034, 0.55 + 0.2 * g.random())], 210, thump=g.uniform(72, 92),
             squeak=g.uniform(0.14, 0.32), low=0.2), 0.5)
    for v in range(4):             # running: one hard blow and snow that flies
        save(_v("step_snow_run", v), snow_step(g, 0.26, [(0.026, 0.013, 1.0), (0.078, 0.022, 0.5)], 230, lo=800, hi=7200, thump=g.uniform(66, 84),
             low=0.30, squeak=g.uniform(0.05, 0.14), dull=8600, loose=0.34), 0.6)
    for v in range(3):             # sneaking: slow, every grain for itself
        save(_v("step_snow_soft", v), snow_step(g, 0.46, [(0.07, 0.034, 0.8), (0.16, 0.05, 1.0), (0.27, 0.05, 0.6)], 120, lo=750, hi=4600, thump=70,
             low=0.14, squeak=g.uniform(0.18, 0.30), dull=5200), 0.30)
    for v in range(3):             # paws
        save(_v("step_snow_paw", v), snow_step(g, 0.15, [(0.018, 0.010, 1.0), (0.045, 0.014, 0.6)], 80, lo=1100, hi=6800, thump=130, low=0.12, squeak=0.0), 0.36)
    for v in range(3):             # something very heavy
        x = snow_step(g, 0.55, [(0.06, 0.028, 1.0), (0.17, 0.055, 0.9)], 320, lo=380, hi=3600, thump=g.uniform(43, 52), low=0.6, squeak=g.uniform(0.15, 0.3), dull=4600)
        t = np.arange(len(x)) / SR
        x += np.sin(2 * np.pi * (46 * t + 0.9 * np.exp(-t / 0.05))) * np.minimum(1, t / 0.012) * np.exp(-t / 0.13) * 0.55
        save(_v("step_snow_big", v), np.tanh(x), 0.75)
    for v in range(2):             # a body falls into it
        x = snow_step(g, 0.95, [(0.07, 0.035, 1.0), (0.20, 0.07, 0.75), (0.42, 0.12, 0.28)], 420, lo=420, hi=5200, thump=g.uniform(54, 64), low=0.45,
                      squeak=0.12, dull=5600, loose=0.22)
        save(_v("fall_snow", v), x, 0.75)


if __name__ == "__main__":
    gen_world()
    gen_guns()
    gen_mech()
    gen_impacts()
    gen_steps()
    gen_hound()
    gen_ui()
    gen_ambience()
    gen_feedback()
    gen_tower_guns()
    gen_tower_steps()
    gen_mutants()
    gen_town()
    gen_sparks()
    gen_snow()
    print("sfx:", len([f for f in os.listdir(OUT) if f.endswith(".wav")]))
