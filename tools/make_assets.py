"""Generate the chain-link texture and every sound effect (no outside audio assets).
Run: python3 tools/make_assets.py
"""
import os
import wave

import numpy as np
from PIL import Image
from scipy import signal

ROOT = os.path.join(os.path.dirname(__file__), "..")
SR = 22050
rng = np.random.default_rng(4)


def chainlink():
    n = 256
    y, x = np.mgrid[0:n, 0:n] + 0.5
    period = n / 2
    d1 = np.abs(((x + y) % period) - period / 2)
    d2 = np.abs(((x - y) % period) - period / 2)
    wire = np.minimum(np.abs(d1 - period / 2) , np.abs(d2 - period / 2))
    a = np.clip(1.6 - wire / 2.2, 0, 1)
    img = np.zeros((n, n, 4), np.uint8)
    shade = 150 + 60 * np.clip(1 - wire / 3, 0, 1)
    img[..., 0] = shade
    img[..., 1] = shade
    img[..., 2] = shade + 6
    img[..., 3] = (a * 255).astype(np.uint8)
    os.makedirs(os.path.join(ROOT, "assets", "tex_gen"), exist_ok=True)
    Image.fromarray(img, "RGBA").save(os.path.join(ROOT, "assets", "tex_gen", "chainlink.png"))


def cardboard():
    """Brown kraft board: soft mottling, fine paper fibres and a few scuffs. Tiles seamlessly."""
    n = 512
    r = np.random.default_rng(11)

    def smooth(scale):
        k = n // scale
        g = r.standard_normal((k, k))
        g = np.tile(g, (3, 3))
        img = Image.fromarray(((g - g.min()) / (g.max() - g.min()) * 255).astype(np.uint8))
        img = img.resize((n * 3, n * 3), Image.BICUBIC)
        return np.asarray(img, np.float32)[n:2 * n, n:2 * n] / 255.0 - 0.5

    mottle = 0.6 * smooth(8) + 0.4 * smooth(32)
    fib = r.standard_normal((n, n)).astype(np.float32)
    fib = np.asarray(Image.fromarray(((fib + 4) * 32).clip(0, 255).astype(np.uint8)).resize((n // 4, n)).resize((n, n), Image.BILINEAR), np.float32) / 255.0 - 0.5
    shade = 1.0 + 0.26 * mottle + 0.12 * fib
    base = np.array([0.56, 0.43, 0.29])
    img = np.clip(base[None, None, :] * shade[..., None], 0, 1)
    Image.fromarray((img * 255).astype(np.uint8), "RGB").save(os.path.join(ROOT, "assets", "tex_gen", "cardboard.png"))


def t(sec):
    return np.arange(int(SR * sec)) / SR


def env(sec, attack=0.002, decay=0.1):
    tt = t(sec)
    e = np.minimum(1, tt / max(attack, 1e-4)) * np.exp(-tt / decay)
    return e


def noise(sec):
    return rng.standard_normal(int(SR * sec))


def lp(x, hz, order=2):
    b, a = signal.butter(order, hz / (SR / 2), "low")
    return signal.lfilter(b, a, x)


def hp(x, hz, order=2):
    b, a = signal.butter(order, hz / (SR / 2), "high")
    return signal.lfilter(b, a, x)


def bp(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR / 2), hi / (SR / 2)], "band")
    return signal.lfilter(b, a, x)


def pad(x, sec):
    out = np.zeros(int(SR * sec))
    out[: min(len(x), len(out))] += x[: len(out)]
    return out


def echo(x, delay, gain, n=3, lowpass=2500):
    out = pad(x, len(x) / SR + delay * n + 0.1)
    for i in range(1, n + 1):
        d = int(delay * i * SR)
        e = lp(x, lowpass / i) * gain ** i
        out[d:d + len(e)] += e[: len(out) - d]
    return out


def save(name, x, peak=0.9):
    x = x / (np.abs(x).max() + 1e-9) * peak
    fade = min(len(x), int(0.01 * SR))
    x[-fade:] *= np.linspace(1, 0, fade)
    os.makedirs(os.path.join(ROOT, "assets", "sfx"), exist_ok=True)
    with wave.open(os.path.join(ROOT, "assets", "sfx", name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def sounds():
    # loud 9 mm shot: crack, body, low thump and an outdoor slap-back off the containers
    crack = hp(noise(0.012), 2500) * env(0.012, 0.0003, 0.003) * 1.0
    body = lp(noise(0.25), 3500) * env(0.25, 0.0005, 0.045)
    thump = np.sin(2 * np.pi * 70 * t(0.25) * (1 - t(0.25))) * env(0.25, 0.001, 0.07) * 0.8
    shot = pad(crack, 0.25) + body + thump
    tail = lp(noise(1.6), 900) * env(1.6, 0.02, 0.45) * 0.18
    save("shot", echo(pad(shot, 1.6) + tail, 0.21, 0.35, 3, 1800))
    # suppressed: a dull "thup" plus the slide cycling
    th = bp(noise(0.09), 400, 2200) * env(0.09, 0.0008, 0.018)
    click = hp(noise(0.01), 3000) * env(0.01, 0.0002, 0.0015) * 0.5
    sup = pad(th, 0.2)
    sup[int(0.03 * SR):int(0.03 * SR) + len(click)] += click
    save("shot_sup", sup, 0.7)
    # punches
    for name, f, dec, slap in [("punch", 95, 0.06, 0.6), ("punch_heavy", 70, 0.11, 0.9)]:
        low = np.sin(2 * np.pi * f * t(0.25) * (1 - 0.6 * t(0.25))) * env(0.25, 0.001, dec)
        sl = bp(noise(0.03), 900, 5000) * env(0.03, 0.0003, 0.006) * slap
        save(name, pad(low, 0.25) + pad(sl, 0.25))
    # whoosh
    w = noise(0.28)
    sweep = np.concatenate([bp(w[i:i + 441], 300 + i / len(w) * 1500, 900 + i / len(w) * 3000) for i in range(0, len(w), 441)])
    save("whoosh", sweep[: len(w)] * np.sin(np.pi * t(0.28) / 0.28) ** 2, 0.5)
    # wet footsteps on asphalt
    for i in range(1, 4):
        sc = lp(noise(0.09), 1200 + i * 300) * env(0.09, 0.004, 0.02)
        sp = hp(noise(0.06), 3000) * env(0.06, 0.002, 0.012) * 0.35
        save("step%d" % i, pad(sc, 0.12) + pad(sp, 0.12), 0.5)
    # reload: mag out, mag in, slide
    def clk(level=1.0, f=3000):
        return hp(noise(0.02), f) * env(0.02, 0.0002, 0.003) * level
    r = np.zeros(int(SR * 1.2))
    for at, lv in [(0.05, 0.7), (0.62, 1.0), (0.95, 0.8), (1.02, 0.9)]:
        c = clk(lv)
        r[int(at * SR):int(at * SR) + len(c)] += c
    r += pad(bp(noise(0.25), 800, 3000) * env(0.25, 0.05, 0.06) * 0.15, 1.2)
    save("reload", r, 0.6)
    save("empty", pad(clk(1.0, 4000), 0.1), 0.5)
    save("pickup", pad(clk(0.8, 2500), 0.08) + pad(np.zeros(1), 0.08), 0.4)
    # alert sting: two short low brass-like tones
    tt = t(0.5)
    tone = (np.sign(np.sin(2 * np.pi * 110 * tt)) * 0.3 + np.sin(2 * np.pi * 220 * tt)) * env(0.5, 0.01, 0.18)
    tone2 = (np.sign(np.sin(2 * np.pi * 104 * tt)) * 0.3 + np.sin(2 * np.pi * 208 * tt)) * env(0.5, 0.01, 0.25)
    save("alert", lp(pad(tone, 0.8) + np.concatenate([np.zeros(int(0.12 * SR)), pad(tone2, 0.68)]), 1800), 0.6)
    # takedown: low boom
    boom = np.sin(2 * np.pi * 48 * t(0.7) * (1 - 0.4 * t(0.7))) * env(0.7, 0.002, 0.22)
    save("takedown", boom + pad(lp(noise(0.3), 600) * env(0.3, 0.001, 0.05) * 0.4, 0.7))
    # body hitting wet ground
    thud = lp(noise(0.3), 400) * env(0.3, 0.002, 0.06) + np.sin(2 * np.pi * 60 * t(0.3)) * env(0.3, 0.002, 0.08) * 0.6
    save("body", thud, 0.8)
    save("hurt", lp(noise(0.2), 700) * env(0.2, 0.001, 0.04) + np.sin(2 * np.pi * 80 * t(0.2)) * env(0.2, 0.001, 0.05), 0.7)
    rc = np.sin(2 * np.pi * np.cumsum(np.linspace(3200, 900, int(0.35 * SR))) / SR) * env(0.35, 0.002, 0.12)
    save("ricochet", rc, 0.35)
    # thunder
    th2 = lp(noise(5.0), 160, 3) * (env(5.0, 0.3, 1.4) + 0.3 * env(5.0, 0.05, 0.3))
    save("thunder", th2, 0.8)
    # rain loop: hiss plus droplet ticks, crossfaded so it loops without a seam
    L = 6.0
    hiss = lp(hp(noise(L + 1), 400), 6000) * 0.25 + lp(noise(L + 1), 700) * 0.2
    ticks = np.zeros(len(hiss))
    for _ in range(int(L * 260)):
        p = rng.integers(0, len(hiss) - 200)
        ticks[p:p + 60] += hp(rng.standard_normal(60), 2500) * np.exp(-np.arange(60) / 9) * rng.uniform(0.05, 0.35)
    x = hiss + ticks
    n = int(L * SR)
    f = int(1.0 * SR)
    loop = x[:n].copy()
    loop[:f] = loop[:f] * np.linspace(0, 1, f) + x[n:n + f] * np.linspace(1, 0, f)
    x = loop / (np.abs(loop).max() + 1e-9) * 0.6
    with wave.open(os.path.join(ROOT, "assets", "sfx", "rain.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


if __name__ == "__main__":
    chainlink()
    cardboard()
    sounds()
    print("ok")
