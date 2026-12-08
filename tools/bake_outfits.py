"""Bake clothing onto the CC0 base characters' textures.

The Quaternius base bodies come in underwear. This rasterises each body mesh in UV space,
keeps the bind-pose 3D position and normal of every texel, and paints clothes by body region
(jacket, cargo pants, belt, boots, gloves) with seams, pockets, zips and fabric noise.
Run: python3 tools/bake_outfits.py (modern outfits) or python3 tools/bake_outfits.py --samurai
"""
import json
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(__file__), "..")
CH = os.path.join(ROOT, "assets", "chars")
OUT = os.path.join(CH, "outfits")
RES = 2048
RNG = np.random.default_rng(7)


def load_gltf(path):
    g = json.load(open(path))
    buf = open(os.path.join(os.path.dirname(path), g["buffers"][0]["uri"]), "rb").read()

    def acc(i):
        a = g["accessors"][i]
        bv = g["bufferViews"][a["bufferView"]]
        n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        dt = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}[a["componentType"]]
        off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        arr = np.frombuffer(buf, dtype=dt, count=a["count"] * n, offset=off)
        return arr.reshape(a["count"], n) if n > 1 else arr

    body = max(g["meshes"], key=lambda m: g["accessors"][m["primitives"][0]["attributes"]["POSITION"]]["count"])
    p = body["primitives"][0]
    pos = acc(p["attributes"]["POSITION"]).astype(np.float64)
    nrm = acc(p["attributes"]["NORMAL"]).astype(np.float64)
    uv = acc(p["attributes"]["TEXCOORD_0"]).astype(np.float64)
    idx = acc(p["indices"]).astype(np.int64).reshape(-1, 3)
    sk = g["skins"][0]
    ibm = acc(sk["inverseBindMatrices"]).reshape(-1, 4, 4)
    joints = {}
    for j, m in zip(sk["joints"], ibm):
        joints[g["nodes"][j]["name"]] = np.linalg.inv(m.T)[:3, 3]
    return pos, nrm, uv, idx, joints


def rasterise(pos, nrm, uv, idx):
    P = np.zeros((RES, RES, 3))
    N = np.zeros((RES, RES, 3))
    M = np.zeros((RES, RES), bool)
    px = uv * RES
    for t in idx:
        a, b, c = px[t]
        xmin = int(max(0, np.floor(min(a[0], b[0], c[0]))))
        xmax = int(min(RES - 1, np.ceil(max(a[0], b[0], c[0]))))
        ymin = int(max(0, np.floor(min(a[1], b[1], c[1]))))
        ymax = int(min(RES - 1, np.ceil(max(a[1], b[1], c[1]))))
        if xmax < xmin or ymax < ymin:
            continue
        xs, ys = np.meshgrid(np.arange(xmin, xmax + 1) + 0.5, np.arange(ymin, ymax + 1) + 0.5)
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-12:
            continue
        w0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / d
        w1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
        w2 = 1 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not inside.any():
            continue
        yy = (ys[inside] - 0.5).astype(int)
        xx = (xs[inside] - 0.5).astype(int)
        W = np.stack([w0[inside], w1[inside], w2[inside]], 1)
        P[yy, xx] = W @ pos[t]
        N[yy, xx] = W @ nrm[t]
        M[yy, xx] = True
    N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9)
    return P, N, M


def noise(scale_px, amp=1.0):
    small = RNG.standard_normal((max(2, RES // scale_px), max(2, RES // scale_px)))
    big = np.array(Image.fromarray(small.astype(np.float32), mode="F").resize((RES, RES), Image.BICUBIC))
    return big / (np.abs(big).max() + 1e-9) * amp


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float) / 255.0


def srgb_to_lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def lin_to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def bake(body, outfits):
    gl = os.path.join(CH, f"Superhero_{body}_FullBody.gltf")
    pos, nrm, uv, idx, J = load_gltf(gl)
    P, N, M = rasterise(pos, nrm, uv, idx)
    # fill empty texels with their nearest painted neighbour so seams never show black
    _, (iy, ix) = ndimage.distance_transform_edt(~M, return_indices=True)
    P = P[iy, ix]
    N = N[iy, ix]
    x, y, z = P[..., 0], P[..., 1], P[..., 2]
    ax = np.abs(x)
    nx, ny, nz = N[..., 0], N[..., 1], N[..., 2]

    hand_x = J["hand_l"][0]
    sh_x = J["upperarm_l"][0]
    neck_y = J["neck_01"][1]
    waist_y = J["pelvis"][1] + 0.07
    thigh_x = J["thigh_l"][0]
    knee_y = J["calf_l"][1]
    ankle_y = J["foot_l"][1] + 0.075
    arm_y = J["upperarm_l"][1]

    is_arm = (ax > sh_x - 0.03) & (y > arm_y - 0.16)
    is_hand = is_arm & (ax > hand_x - 0.025)
    is_sleeve = is_arm & ~is_hand
    collar = neck_y - 0.03 + np.clip(-z, 0, 0.1) * 0.5  # higher at the back
    is_head = (~is_arm) & (y > collar)
    is_torso = (~is_arm) & (~is_head) & (y >= waist_y)
    is_leg = (y < waist_y) & ~is_arm
    is_boot = is_leg & (y < ankle_y)
    is_pants = is_leg & ~is_boot
    is_belt = is_pants & (y > waist_y - 0.045)
    front = nz > 0.35

    # original skin, its baked shading and the original normal / roughness
    skin = np.asarray(Image.open(os.path.join(CH, "T_Superhero_Male_Dark.png" if body == "Male"
                                              else "T_Superhero_Female_Dark_BaseColor.png")).convert("RGB")) / 255.0
    nmap = np.asarray(Image.open(os.path.join(CH, f"T_Superhero_{body}_Normal.png")).convert("RGB")) / 255.0
    rmap = np.asarray(Image.open(os.path.join(CH, f"T_Superhero_{body}_Roughness.png")).convert("L")) / 255.0
    lum = skin.mean(2)
    lum_b = ndimage.gaussian_filter(lum, 10)
    ao = np.clip(lum_b / np.median(lum_b[M]), 0.72, 1.12) ** 0.7

    weave = noise(2, 1.0) * 0.5 + noise(1, 1.0) * 0.5
    mottle = noise(96, 1.0)
    grain = noise(24, 1.0)

    os.makedirs(OUT, exist_ok=True)

    # cloth normal map: soften the muscle relief under clothes, add a fine weave
    cloth = is_sleeve | is_torso | is_pants
    nm = nmap.copy()
    flat = np.array([0.5, 0.5, 1.0])
    k = np.where(cloth, 0.82, np.where(is_boot | is_hand, 0.45, 0.0))[..., None]
    nm = nm * (1 - k) + flat * k
    nm[..., 0] += np.where(cloth, weave * 0.035 + grain * 0.03, 0)
    nm[..., 1] += np.where(cloth, noise(2, 1.0) * 0.035, 0)
    Image.fromarray((np.clip(nm, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, f"{body}_normal.png"))

    for name, o in outfits.items():
        col = srgb_to_lin(skin.copy())
        rough = rmap.copy()
        if o.get("kimono"):
            kimono(name, o, col, rough, dict(locals(), OUT=OUT))
            continue

        def paint(mask, hexcol, r, tex_amp=0.06, mottle_amp=0.05):
            c = srgb_to_lin(hexc(hexcol))
            v = 1 + weave * tex_amp + mottle * mottle_amp + grain * 0.03
            col[mask] = (c[None, :] * (ao[mask] * v[mask])[:, None])
            rough[mask] = np.clip(r + grain[mask] * 0.05, 0, 1)

        def line(mask, hexcol, r=None):
            c = srgb_to_lin(hexc(hexcol))
            col[mask] = c[None, :] * ao[mask][:, None]
            if r is not None:
                rough[mask] = r

        paint(is_torso | is_sleeve, o["jacket"], 0.86)
        paint(is_pants, o["pants"], 0.9)
        paint(is_boot, o["boots"], 0.55, 0.02, 0.08)
        if o.get("gloves"):
            paint(is_hand, o["gloves"], 0.5, 0.02, 0.06)
            knuckle = is_hand & (ax > hand_x + 0.04) & (ax < hand_x + 0.075) & (ny > 0.4)
            line(knuckle, o["gloves_pad"], 0.7)
            cuffg = is_hand & (ax < hand_x + 0.005)
            line(cuffg, o["gloves_pad"], 0.75)
        # jacket details
        cuff = is_sleeve & (ax > hand_x - 0.08)
        paint(cuff, o["trim"], 0.9, 0.1, 0.03)
        col_band = is_torso & (y > collar - 0.035)
        paint(col_band, o["trim"], 0.9, 0.1, 0.03)
        hem = is_torso & (y < waist_y + 0.035)
        paint(hem, o["trim"], 0.9, 0.1, 0.03)
        sh_seam = (is_torso | is_sleeve) & (np.abs(ax - (sh_x + 0.01)) < 0.0035) & (y > arm_y - 0.1)
        line(sh_seam, o["seam"])
        tor_ang = np.arctan2(z, ax)  # 0 at the side of the torso
        side_seam = is_torso & (np.abs(tor_ang) * np.hypot(ax, z) < 0.003)
        line(side_seam, o["seam"])
        if o.get("zip"):
            plk = is_torso & front & (ax < 0.014) & (z > 0)
            paint(plk, o["trim"], 0.8, 0.05, 0.02)
            teeth = is_torso & front & (ax < 0.004) & (z > 0)
            line(teeth, "#55585c", 0.35)
        for (py0, py1, px0, px1) in o.get("chest_pockets", []):
            pk = is_torso & front & (y > py0) & (y < py1) & (ax > px0) & (ax < px1)
            edge = pk & ~((y > py0 + 0.006) & (y < py1 - 0.006) & (ax > px0 + 0.006) & (ax < px1 - 0.006))
            flap = pk & (y > py1 - 0.03)
            paint(flap, o["trim"], 0.85, 0.06, 0.03)
            line(edge, o["seam"])
        if o.get("patch"):  # shoulder patch on the left sleeve
            pt = is_sleeve & (x > 0) & (np.abs(ax - (sh_x + 0.07)) < 0.03) & (ny > 0.55)
            paint(pt, o["patch"], 0.8, 0.02, 0.02)
        # trousers details
        lx = ax - thigh_x
        lz = z - J["thigh_l"][2]
        leg_r = np.hypot(lx, lz)
        leg_ang = np.arctan2(lz, lx)  # 0 = outer side, pi = inner side
        outer = is_pants & (np.abs(leg_ang) * leg_r < 0.0028) & (y < waist_y - 0.06)
        line(outer, o["seam"])
        inseam = is_pants & ((np.pi - np.abs(leg_ang)) * leg_r < 0.0028) & (y < knee_y + 0.3)
        line(inseam, o["seam"])
        arc = leg_ang * leg_r
        cargo = is_pants & (np.abs(arc - 0.01) < 0.05) & (y > knee_y + 0.08) & (y < knee_y + 0.26)
        cargo_edge = cargo & ~((y > knee_y + 0.087) & (y < knee_y + 0.253) & (np.abs(arc - 0.01) < 0.044))
        cflap = cargo & (y > knee_y + 0.225)
        paint(cflap, o["pants_trim"], 0.9, 0.06, 0.03)
        line(cargo_edge, o["seam"])
        if o.get("kneepads"):
            kp = is_pants & front & (np.abs(y - (knee_y + 0.02)) < 0.065)
            paint(kp, o["kneepads"], 0.6, 0.01, 0.04)
            kpe = kp & (np.abs(y - (knee_y + 0.02)) > 0.058)
            line(kpe, "#111214")
        hem_p = is_pants & (y < ankle_y + 0.03)
        paint(hem_p, o["pants_trim"], 0.9, 0.06, 0.02)
        # belt and buckle
        paint(is_belt, o["belt"], 0.45, 0.01, 0.05)
        belt_edge = is_belt & ((y < waist_y - 0.042) | (y > waist_y - 0.004))
        line(belt_edge, "#0c0c0d")
        loops = is_belt & (np.abs(np.mod(np.arctan2(x, z) * 180 / np.pi + 360, 45) - 22) < 1.4)
        line(loops, o["pants_trim"])
        buckle = is_belt & front & (ax < 0.028) & (z > 0)
        line(buckle, "#3d3f42", 0.3)
        buckle_in = buckle & (ax < 0.018) & (y > waist_y - 0.036) & (y < waist_y - 0.01)
        line(buckle_in, o["belt"], 0.45)
        # boots: rubber sole, toe cap and laces
        sole = is_boot & (y < J["ball_l"][1] + 0.022)
        line(sole, "#141414", 0.8)
        cap = is_boot & front & (z > J["ball_l"][2] - 0.02) & ~sole
        paint(cap, o["boots_cap"], 0.45, 0.02, 0.05)
        lace_zone = is_boot & front & (ny > -0.2) & (np.abs(ax - thigh_x) < 0.018) & (y > 0.05) & (z < J["ball_l"][2] - 0.02)
        lace = lace_zone & (np.abs(np.mod((y - 0.05) * 90 + (ax - thigh_x) * 90, 2.0) - 1.0) < 0.3)
        line(lace, "#0b0b0b", 0.7)
        collar_b = is_boot & (y > ankle_y - 0.018)
        paint(collar_b, o["boots_cap"], 0.6, 0.02, 0.02)

        out = (lin_to_srgb(col) * 255).astype(np.uint8)
        Image.fromarray(out).save(os.path.join(OUT, f"{name}_albedo.png"))
        Image.fromarray((np.clip(rough, 0, 1) * 255).astype(np.uint8)).resize((1024, 1024), Image.BILINEAR).save(
            os.path.join(OUT, f"{name}_rough.png"))
        print("baked", name)


def kimono(name, o, col, rough, L):
    """Samurai dress: a crossed kimono with an under-collar V, an obi, hakama, tabi socks and
    straw sandals, and optional armoured sleeves (kote) and shin wraps (kyahan)."""
    x, y, z, ax = L["x"], L["y"], L["z"], L["ax"]
    nz = L["nz"]
    ao, weave, mottle, grain = L["ao"], L["weave"], L["mottle"], L["grain"]
    is_torso, is_sleeve, is_hand, is_pants, is_boot = L["is_torso"], L["is_sleeve"], L["is_hand"], L["is_pants"], L["is_boot"]
    J, neck_y, waist_y, knee_y, hand_x = L["J"], L["neck_y"], L["waist_y"], L["knee_y"], L["hand_x"]
    front = nz > 0.2

    def paint(mask, hexcol, r, tex_amp=0.06, mottle_amp=0.05):
        c = srgb_to_lin(hexc(hexcol))
        v = 1 + weave * tex_amp + mottle * mottle_amp + grain * 0.03
        col[mask] = (c[None, :] * (ao[mask] * v[mask])[:, None])
        rough[mask] = np.clip(r + grain[mask] * 0.05, 0, 1)

    paint(is_torso | is_sleeve, o["kimono"], 0.9, 0.08, 0.06)
    # the crossed front: an open V showing the under-kimono, edged by the collar band
    y_v = neck_y - 0.21
    d = ax - (y - y_v) * 0.42
    torso_hi = is_torso & (y > y_v - 0.01)
    paint(torso_hi & front & (d < 0), o["juban"], 0.85, 0.05, 0.03)
    paint(torso_hi & front & (d >= 0) & (d < 0.03), o["collar"], 0.85, 0.05, 0.03)
    paint(is_torso & (z < 0) & (y > neck_y - 0.07), o["collar"], 0.85, 0.05, 0.03)
    # the obi, wide and wrapped twice
    obi = (is_torso | is_pants) & (y > waist_y - 0.035) & (y < waist_y + 0.075)
    paint(obi, o["obi"], 0.8, 0.04, 0.04)
    seam = obi & (np.abs(y - (waist_y + 0.02)) < 0.003)
    col[seam] *= 0.6
    # hakama with pleat lines down the front
    hak = is_pants & ~obi
    paint(hak, o["hakama"], 0.92, 0.07, 0.06)
    lx = ax - J["thigh_l"][0]
    ang = np.arctan2(z - J["thigh_l"][2], lx)
    pleat = hak & front & (np.abs(np.mod(ang * 7.0, 1.0) - 0.5) < 0.05)
    col[pleat] *= 0.55
    if o.get("kyahan"):  # shin wraps under a short hakama
        sh = is_pants & (y < knee_y - 0.02)
        paint(sh, o["kyahan"], 0.9, 0.05, 0.04)
        bands = sh & (np.abs(np.mod((y - 0.1) * 30, 1.0) - 0.5) < 0.06)
        col[bands] *= 0.7
    # tabi and straw sandals
    paint(is_boot, o.get("tabi", "#d6d0c3"), 0.85, 0.03, 0.03)
    sole = is_boot & (y < J["ball_l"][1] + 0.02)
    paint(sole, "#8a7550", 0.95, 0.12, 0.1)
    strap = is_boot & front & (np.abs(y - (J["ball_l"][1] + 0.045)) < 0.008)
    paint(strap, "#5a4a32", 0.9, 0.05, 0.05)
    if o.get("kote"):  # armoured sleeves on the forearms: dark cloth over small plates
        fore = is_sleeve & (ax > J["lowerarm_l"][0] + 0.02)
        paint(fore, o["kote"], 0.6, 0.02, 0.05)
        mail = fore & ((np.abs(np.mod(ax * 55, 1.0) - 0.5) < 0.1) | (np.abs(np.mod(y * 55, 1.0) - 0.5) < 0.1))
        col[mail] *= 0.6
        paint(is_hand & (ax < hand_x + 0.06), o["kote"], 0.55, 0.02, 0.04)

    out = (lin_to_srgb(col) * 255).astype(np.uint8)
    Image.fromarray(out).save(os.path.join(L["OUT"], f"{name}_albedo.png"))
    Image.fromarray((np.clip(rough, 0, 1) * 255).astype(np.uint8)).resize((1024, 1024), Image.BILINEAR).save(
        os.path.join(L["OUT"], f"{name}_rough.png"))
    print("baked", name)


RONIN = dict(kimono="#1f2a3d", juban="#d3ccbc", collar="#141a26", obi="#3a2e25", hakama="#2a2a2e")
SWORDSMAN = dict(kimono="#4a3a2c", juban="#bdb39e", collar="#2a1f18", obi="#5c1f1a", hakama="#3b3026",
                 kote="#1a1919", kyahan="#2b2621")
SPEARMAN = dict(kimono="#4d4433", juban="#bdb39e", collar="#2c271c", obi="#7a5a1e", hakama="#3a3328",
                kote="#1a1919", kyahan="#2e2a22")
ARCHER = dict(kimono="#4a5246", juban="#c4bfb0", collar="#2a2f27", obi="#2e3329", hakama="#353a33", kote="#1c1d1b")
SAMURAI = dict(kimono="#141212", juban="#8f8a80", collar="#5a1a18", obi="#3d1412", hakama="#1c1515",
               kote="#0f0e0e", kyahan="#1a1414", tabi="#2a2624")
OPERATOR = dict(jacket="#23262b", trim="#191b1f", seam="#121315", pants="#3b3d37", pants_trim="#33352f",
                boots="#2b231d", boots_cap="#221b16", belt="#151515", gloves="#141414", gloves_pad="#0b0b0b",
                zip=True, chest_pockets=[(1.32, 1.43, 0.045, 0.135)])
GUARD = dict(jacket="#26324a", trim="#1d273a", seam="#151c2a", pants="#202227", pants_trim="#1b1d21",
             boots="#121212", boots_cap="#0e0e0e", belt="#111111", zip=False,
             chest_pockets=[(1.33, 1.42, 0.05, 0.13)], patch="#8a8f96")
CONTRACTOR = dict(jacket="#4a4e45", trim="#3d4039", seam="#2c2e29", pants="#1f2023", pants_trim="#1a1b1e",
                  boots="#5c4a36", boots_cap="#4a3b2b", belt="#18130f", gloves="#2a2a2a", gloves_pad="#1a1a1a",
                  zip=True, chest_pockets=[(1.33, 1.43, 0.05, 0.135)], kneepads="#1c1d1f")

if __name__ == "__main__":
    import sys
    if "--samurai" in sys.argv:
        bake("Male", {"ronin": RONIN, "swordsman": SWORDSMAN, "spearman": SPEARMAN, "archer": ARCHER,
                      "samurai": SAMURAI})
        sys.exit(0)
    bake("Male", {"operator": OPERATOR, "guard_m": GUARD, "contractor": CONTRACTOR})
    gf = dict(GUARD, chest_pockets=[])
    bake("Female", {"guard_f": gf})
