"""Finish the playable Moon model's existing skin, hair cards and garment UVs.

Run after finish_costumes.py when rebuilding from the supplied 413games textures.
The original vertex positions, hair-card masks and lace cutouts stay intact.
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/third_party/413games"
OUT = ROOT / "assets/models/folk"
TAU = 2 * np.pi


def uv(image):
    h, w = image.height, image.width
    y, x = np.mgrid[:h, :w]
    return (x + 0.5) / w, (y + 0.5) / h


def smooth(edge0, edge1, value):
    t = np.clip((value - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)


def oval(x, y, cx, cy, rx, ry):
    return np.exp(-((x - cx) / rx)**2 - ((y - cy) / ry)**2)


def pigment(rgb, color, weight):
    return rgb + (np.array(color) - rgb) * weight[..., None]


def save_color(rgb, original, name):
    result = Image.fromarray(np.round(rgb).clip(0, 255).astype("uint8")).convert("RGBA")
    result.putalpha(original.getchannel("A"))
    result.save(OUT / (name + ".png"), optimize=True)


def save_normal(height, relief, name):
    dv, du = np.gradient(height)
    n = np.stack((-du * relief, dv * relief, np.ones_like(height)), axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(np.round((n + 1) * 127.5).astype("uint8")).save(OUT / (name + ".png"), optimize=True)


def skin():
    im = Image.open(SOURCE / "moon-motion-v7_Face_Tex.png").convert("RGBA")
    x, y = uv(im)
    # The face island has a centred nose at (.5,.66) and the lip seam at v=.756.
    # Paired zones follow the cheekbone toward the temples on the artist's UV.
    lateral = np.abs(x - .5)
    cheek = oval(lateral, y, .213, .629 - .18 * (lateral - .213), .115, .071)
    socket = oval(lateral, y, .141, .557, .106, .031)
    jaw = oval(lateral, y, .337, .686, .088, .153)
    under_nose = oval(lateral, y, .032, .685, .027, .016)
    nose = oval(x, y, .5, .659, .038, .029)
    crest = oval(x, y, .5, .628, .021, .053)
    philtrum = oval(lateral, y, .014, .715, .012, .025)
    width = np.clip(1 - (lateral / .067)**2, 0, 1)
    arch = .753 - .0065 * np.exp(-((lateral - .020) / .014)**2)
    upper_lip = np.exp(-((y - arch) / (.002 + .009 * width))**2) * width
    lower_lip = np.exp(-((y - (.758 + .009 * width)) / (.002 + .008 * width))**2) * width
    rgb = np.asarray(im, dtype=float)[..., :3]
    rgb = pigment(rgb, [199, 158, 159], .22 * jaw + .23 * socket)
    rgb = pigment(rgb, [223, 139, 133], .43 * cheek + .39 * nose)
    rgb = pigment(rgb, [135, 89, 97], .30 * under_nose + .11 * philtrum)
    rgb = pigment(rgb, [255, 232, 207], .23 * crest)
    rgb = pigment(rgb, [152, 72, 82], .67 * upper_lip)
    rgb = pigment(rgb, [196, 111, 120], .60 * lower_lip)
    save_color(rgb, im, "moon_visage")
    rough = .78 - .25 * nose - .19 * crest - .27 * lower_lip - .08 * cheek
    Image.fromarray(np.round(255 * rough).clip(0,255).astype("uint8")).save(OUT / "moon_visage_rough.png", optimize=True)


def hair(index):
    im = Image.open(SOURCE / f"moon-motion-v7_Hair{index}_Tex.png").convert("RGBA")
    x, y = uv(im)
    # Hair2 is reused around the fringe and wraps beyond u=1. Make both ends periodic.
    if index == 1:
        u = (x - .5) * (1 + .48 * (y - .47)**2) + .5
        u += .018 * np.sin(TAU * y * .72)
    else:
        u = x + .023 * np.sin(TAU * (x + y * .58)) + .019 * np.sin(TAU * y * .77)
    locks = np.sin(TAU * (u * 9 + .12 * np.sin(TAU * (u * 3 + y * .16))))
    ridges = np.cos(TAU * (u * 27 + .22 * np.sin(TAU * (u * 5 - y * .22))))
    grain = np.cos(TAU * (u * 77 + .25 * np.sin(TAU * u * 14 + y * 4)))
    root = 1 - smooth(.06, .45, y)
    taper = smooth(.06, .24, y) * (1 - .4 * smooth(.77, .99, y))
    trough = ((1 - locks) * .5)**3
    light = smooth(.18, .92, locks)
    rgb = np.asarray(im, dtype=float)[..., :3]
    value = .94 - .165 * trough - .132 * root + .105 * light
    value += taper * (.039 * ridges + .019 * grain)
    rgb = rgb * value[..., None]
    rgb = pigment(rgb, [193, 145, 159], .085 * light * taper)
    save_color(rgb, im, f"moon_locks_{index}")
    save_normal(taper * (.74 * locks + .16 * ridges + .035 * grain), 1.8, f"moon_locks_{index}_normal")


def garment():
    im = Image.open(OUT / "moon_tailoring.png").convert("RGBA")
    x, y = uv(im)
    rgb = np.asarray(im, dtype=float)[..., :3]
    light_fabric = smooth(110, 215, rgb.mean(axis=-1))
    # Skirt from the gathered waist to the scalloped hem. Asymmetric soft pleats
    # fan from the waistband rather than crossing the edging on the sleeve islands.
    drop = smooth(.53, .739, y)
    skirt = smooth(.537, .563, y) * (1 - smooth(.872, .904, y))
    axis = .5 + (x - .5) / (.79 + .30 * drop)
    axis += .008 * np.sin(TAU * (x * 3.0 + 1.15 * y))
    waves = TAU * (axis * 11 + .23 * np.sin(TAU * axis * 3) + .09 * np.cos(TAU * (axis + y * 1.4)))
    ridge = np.cos(waves)
    trough = np.exp(-((np.sin(waves * .5) - .20) / .29)**2)
    drape = skirt * (.28 + .72 * drop) * (.64 * ridge - .46 * trough)
    sleeves = (1 - smooth(.23, .27, np.minimum(x, 1 - x))) * smooth(.09,.13,y) * (1 - smooth(.235,.263,y))
    sleeve_axis = np.minimum(x, 1 - x) - .124
    cuff = (.84 * np.cos(TAU * (sleeve_axis * (16 + 19 * (y - .11)) + y * 1.4)) +
           .16 * np.sin(TAU * (sleeve_axis * 36 - y * 1.8))) * sleeves
    warp = np.sin(TAU * (x * 175 + .12 * np.sin(30 * y)))
    weft = np.cos(TAU * y * 189)
    value = 1 + (.136 + .036 * light_fabric) * drape + .095 * cuff + .009 * warp * weft
    rgb *= value[..., None]
    rgb = pigment(rgb, [144, 117, 112], .12 * light_fabric * skirt * np.maximum(0, -drape))
    save_color(rgb, im, "moon_gathered_dress")
    save_normal(1.45 * drape + .79 * cuff + .023 * warp * weft, 2.0, "moon_gathered_dress_normal")
    rough = .63 + .20 * light_fabric - .075 * drape - .031 * cuff + .017 * warp * weft
    Image.fromarray(np.round(rough * 255).clip(0,255).astype("uint8")).save(OUT / "moon_gathered_dress_rough.png", optimize=True)


if __name__ == "__main__":
    skin()
    hair(1)
    hair(2)
    garment()
