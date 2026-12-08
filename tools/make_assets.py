"""Generate the chain-link texture and every sound effect (no outside audio assets).
The sword sounds are short strikes, rings and scrapes; nothing hums.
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


def sword_sounds():
    r = np.random.default_rng(11)

    def nz(sec):
        return r.standard_normal(int(SR * sec))

    def ring(sec, parts):
        # steel rings as a few unrelated partials, each dying at its own rate, each doubled a
        # hair off pitch so it shimmers
        tt = t(sec)
        x = np.zeros(len(tt))
        for f, d, a in parts:
            for k in (1.0, 1.013):
                x += a * np.sin(2 * np.pi * f * k * tt + r.uniform(0, 6.28)) * np.exp(-tt / d)
        return x

    def sweep(sec, lo0, lo1, width):
        # noise through a band that slides from lo0 to lo1
        w = nz(sec)
        step = 441
        out = np.concatenate([bp(w[i:i + step], lo0 + (lo1 - lo0) * i / len(w), lo0 + (lo1 - lo0) * i / len(w) + width)
                              for i in range(0, len(w), step)])
        return out[: len(w)]

    def at(x, sec, total):
        out = np.zeros(int(SR * total))
        i = int(sec * SR)
        out[i:i + len(x)] += x[: len(out) - i]
        return out

    hit = hp(nz(0.015), 2500) * env(0.015, 0.0002, 0.003)
    # blades meet: a hard tick, a ring and a little weight under it
    clash = (pad(hit, 0.6) * 1.2 + ring(0.6, [(1180, 0.16, 0.5), (2470, 0.11, 0.7), (3320, 0.08, 0.5),
                                              (4610, 0.05, 0.35), (5900, 0.035, 0.2)])
             + np.sin(2 * np.pi * 140 * t(0.6)) * env(0.6, 0.001, 0.03) * 0.5)
    save("clash", clash, 0.85)
    # a parry: brighter, a short scrape along the edge, and a longer ring
    scrape = bp(nz(0.09), 2000, 7000) * env(0.09, 0.002, 0.03)
    parry = (pad(hit, 0.8) * 1.3 + pad(scrape, 0.8) * 0.8
             + ring(0.8, [(1650, 0.32, 0.6), (2890, 0.18, 0.6), (4210, 0.11, 0.4), (6100, 0.06, 0.25)]))
    save("parry", parry, 0.9)
    # a cut landing: a quick tearing swish and a soft thump, kept small
    cut = bp(nz(0.25), 600, 3000) * env(0.25, 0.003, 0.03) + np.sin(2 * np.pi * 90 * t(0.25)) * env(0.25, 0.002, 0.05) * 0.6
    save("cut", cut, 0.6)
    # the draw: steel sliding out of the scabbard, rising, a faint ring as it clears
    slide = hp(sweep(0.32, 2500, 4500, 3000), 2000) * np.linspace(0.2, 1.0, int(0.32 * SR)) ** 1.5
    slide[-int(0.03 * SR):] *= np.linspace(1, 0, int(0.03 * SR))
    draw = pad(slide, 0.7) + at(ring(0.4, [(2830, 0.12, 0.25), (4180, 0.08, 0.18)]), 0.31, 0.7)
    save("draw", draw, 0.55)
    # the sheathe: a falling slide, then the guard knocks home on the mouth
    sl2 = hp(sweep(0.3, 4500, 2500, 2500), 1800) * np.linspace(1.0, 0.4, int(0.3 * SR))
    sl2[-int(0.03 * SR):] *= np.linspace(1, 0, int(0.03 * SR))
    tok = bp(nz(0.08), 300, 1200) * env(0.08, 0.001, 0.015) + np.sin(2 * np.pi * 220 * t(0.08)) * env(0.08, 0.001, 0.02)
    save("sheathe", pad(sl2, 0.6) * 0.6 + at(tok, 0.32, 0.6), 0.55)
    # a knife leaves the hand: a short rising whoosh
    kt = sweep(0.16, 700, 2600, 1500) * np.sin(np.pi * t(0.16) / 0.16) ** 2
    save("knife_throw", kt, 0.45)
    # a knife into the ground or wood: a solid thunk and a tick
    tt = t(0.3)
    thunk = (np.sin(2 * np.pi * 160 * tt * (1 - 0.8 * tt)) * env(0.3, 0.0008, 0.045)
             + bp(nz(0.3), 400, 2500) * env(0.3, 0.0005, 0.012) * 0.7 + pad(hit, 0.3) * 0.5)
    save("knife_thud", thunk, 0.9)
    # the bow: a plucked string, low, and the knock of the wood
    n = int(SR * 0.5)
    per = int(SR / 98)
    buf = r.uniform(-1, 1, per)
    tw = np.zeros(n)
    for i in range(n):
        j = i % per
        tw[i] = buf[j]
        buf[j] = 0.994 * 0.5 * (buf[j] + buf[(j + 1) % per])
    knock = lp(nz(0.5), 500) * env(0.5, 0.001, 0.02)
    save("bow", tw * env(0.5, 0.001, 0.14) + knock * 0.8, 0.8)
    # an arrow passing: a thin whoosh that falls as it goes by
    ar = sweep(0.35, 2600, 900, 900) * np.sin(np.pi * t(0.35) / 0.35) ** 3
    save("arrow", ar, 0.45)
    # a blade lock: edges grinding, rough and uneven, with small catches that ring
    g = bp(nz(1.2), 1500, 5000)
    rough = np.abs(lp(nz(1.2), 35)) * 4.0 + 0.2
    grind = g * rough * np.minimum(1, t(1.2) / 0.05) * np.exp(-t(1.2) / 0.9)
    for c in r.uniform(0.05, 1.0, 5):
        grind += at(ring(0.2, [(r.uniform(2500, 4500), 0.04, 0.4)]), c, 1.2)
    save("grind", grind, 0.6)
    # armour taking a blow: a dull clack of lacquered plates and cord
    tt = t(0.35)
    armour = (bp(nz(0.35), 800, 3000) * env(0.35, 0.0005, 0.012)
              + ring(0.35, [(520, 0.05, 0.5), (780, 0.04, 0.4), (1170, 0.03, 0.3)])
              + np.sin(2 * np.pi * 180 * tt) * env(0.35, 0.001, 0.03) * 0.6)
    save("armour", armour, 0.8)


if __name__ == "__main__":
    chainlink()
    cardboard()
    sounds()
    sword_sounds()
    print("ok")
