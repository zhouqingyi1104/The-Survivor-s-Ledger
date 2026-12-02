"""Author UV-following hair fibres, complexion masks and woven garment facings."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage, sparse
from scipy.sparse.csgraph import connected_components

from folk_mesh import Writer, read_glb, unpack

ROOT = Path(__file__).resolve().parents[2]
FOLK = ROOT / "assets/models/folk"
PEOPLE = ROOT / "assets/models/characters"
TAU = 2 * np.pi


def save(path, values):
    Image.fromarray(np.uint8(np.clip(values, 0, 255))).save(FOLK / path, optimize=True)


def hair(sex):
    # Each clump has its own curved UV island. Follow its edges instead of
    # projecting a straight comb texture through the animated head.
    model, data = read_glb(PEOPLE / f"{sex}_long.glb")
    node = next(node for node in model["nodes"] if node.get("name") == "Hair")
    surface = model["meshes"][node["mesh"]]["primitives"][0]
    uv = unpack(model, data, surface["attributes"]["TEXCOORD_0"])
    faces = unpack(model, data, surface["indices"]).reshape(-1, 3)
    coords, inverse = np.unique(np.round(uv, 5), axis=0, return_inverse=True)
    triangles = inverse[faces]
    edges = triangles[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
    graph = sparse.coo_matrix((np.ones(len(edges)), edges.T), shape=(len(coords), len(coords)))
    count, regions = connected_components(graph, directed=False)
    size = 1536
    pigment = np.zeros((size, size), np.float32)
    covered = np.zeros_like(pigment, bool)
    rng = np.random.default_rng(4722)
    for index in range(count):
        tris = triangles[regions[triangles[:, 0]] == index]
        if not len(tris):
            continue
        points = coords[tris] * (size - 1)
        left, top = np.floor(points.min(axis=(0, 1))).astype(int)
        right, bottom = np.ceil(points.max(axis=(0, 1))).astype(int)
        canvas = Image.new("1", (right - left + 1, bottom - top + 1))
        draw = ImageDraw.Draw(canvas)
        for tri in points - [left, top]:
            draw.polygon([tuple(vertex) for vertex in tri], fill=1)
        mask = np.asarray(canvas, bool)
        transpose = mask.shape[1] > 1.6 * mask.shape[0]
        working = mask.T if transpose else mask
        across = np.arange(working.shape[1])[None, :]
        low = np.argmax(working, axis=1)
        high = working.shape[1] - 1 - np.argmax(working[:, ::-1], axis=1)
        valid = working.any(axis=1)
        rows = np.arange(len(low))
        mid = ndimage.gaussian_filter1d(np.interp(rows, rows[valid], .5 * (low + high)[valid]), 2.8)
        # Narrow toward the tips without squeezing the pitch to an aliased line.
        width = ndimage.gaussian_filter1d(np.interp(rows, rows[valid], (high-low)[valid]), 2.8)
        x = (across - mid[:, None]) / (.60 + .40 * np.maximum(width, 2)[:, None] / max(width.max(), 2))
        y = rows[:, None]
        phase = rng.uniform(0, TAU)
        x += 1.15*np.sin(y*.031+phase) + .75*np.sin(y*.014 + x*.063)
        fine = np.sin(x*1.08 + .63*np.sin(x*.22+phase))
        lock = np.sin(x*.32 + .82*np.sin(x*.091+phase))
        sheen = np.maximum(0, np.cos(x*.58 + .4*np.sin(y*.024)))**4
        value = 132 + 23*lock + 13*fine + 18*sheen + 8*np.sin(y*.062+x*.033+phase)
        target = pigment[top:bottom+1, left:right+1]
        target[mask] = (value.T if transpose else value)[mask]
        covered[top:bottom+1, left:right+1] |= mask
    # Bleed colours beyond the island by nearest occupied texel for mipmapping.
    nearest = ndimage.distance_transform_edt(~covered, return_distances=False, return_indices=True)
    pigment = pigment[tuple(nearest)]
    save(f"street_{sex}_locks.png", pigment)


def complexion(sex):
    y, x = np.mgrid[:1024, :1024].astype(np.float32) / 1024
    eye_y = .178 if sex == "male" else .176
    center = .185
    broad = abs(x-center)
    def area(px, py, rx, ry):
        return np.exp(-.5*(((broad-px)/rx)**2 + ((y-py)/ry)**2))
    cheek = area(.098, eye_y+.055, .034, .021)
    eyelid = area(.051, eye_y+.022, .027, .009)
    nose = area(0, eye_y+.042, .023, .018)
    lips = area(0, .268 if sex == "male" else .265, .030, .009)
    temple = area(.125, eye_y-.020, .020, .037)
    pigment = np.ones((*x.shape, 3)) * 251
    for mask, rgb in [(cheek,[2,39,33]), (eyelid,[22,30,26]), (nose,[0,17,19]),
                      (lips,[3,38,32]), (temple,[13,13,6])]:
        pigment -= mask[:,:,None] * np.array(rgb) * .63
    # Sparse sun marks cross the cheekbones, away from the eyelids and mouth.
    rng = np.random.default_rng(356 if sex == "male" else 521)
    for side in [-1, 1]:
        for i in range(48):
            px = center+side*rng.uniform(.027,.124)
            py = eye_y+.035+.007*np.cos((px-center)*34)+rng.normal(0,.006)
            u, v = int(px*1024), int(py*1024)
            yy, xx = np.mgrid[-3:4,-3:4]
            speck = np.exp(-.5*((xx/rng.uniform(.45,.95))**2+(yy/rng.uniform(.4,.86))**2))
            pigment[v-3:v+4,u-3:u+4] -= speck[:,:,None]*[14,19,15]
    save(f"street_{sex}_complexion.png", pigment)
    save(f"street_{sex}_roughness.png", 210-38*nose-25*lips-10*cheek+8*temple)


def facings():
    y, x = np.mgrid[:256, :512].astype(np.float32)
    y /= 256
    x /= 512
    # Slender selvedge, with interrupted diagonal stitches between two cords.
    # The plain centre carries a broken herringbone woven from the same warp.
    edges = np.minimum(y, 1-y)
    cord = np.exp(-((edges-.108)/.032)**2)
    hole = np.exp(-((edges-.178)/.014)**2)
    stitch = np.maximum(0, np.cos(TAU*(x*16 + .75*y)))**1.5 * hole
    chevron = .5 + .5*np.cos(TAU*(x*12 + 1.60*abs(y-.5)))
    woven = np.cos(TAU*x*64)*np.cos(TAU*y*32)
    val = 144 + 48*cord + 56*stitch - 13*hole + 14*chevron + 9*woven
    save("street_tablet_braid.png", np.stack((val*1.09, val*1.02, val*.91), axis=-1))
    y, x = np.mgrid[:512, :512] / 512
    warp = TAU*(61*x + .13*np.sin(TAU*(2*y-x)) + .04*np.cos(TAU*9*y))
    weft = TAU*(54*y + .11*np.sin(TAU*(x+3*y)))
    # A short repeat of broken twill. Long slubs and bands of hand dye survive
    # the mip chain, tiny crossing threads disappear at normal play distance.
    twill = np.cos(TAU*(15*x+13*y)+.8*np.sin(TAU*4*x))
    nap = (np.cos(warp)*(.50+.32*twill) + np.cos(weft)*(.50-.32*twill))
    slub = (.5+.5*np.cos(TAU*19*x))**8 * (.5+.5*np.cos(TAU*(x+2*y)))**3
    dye = 4*np.sin(TAU*(2*x-y))+4*np.cos(TAU*(x+y))+3*np.sin(TAU*(7*x+y))
    save("street_handloom.png", 221+14*nap+13*slub+6*twill+dye)
    gx = (np.roll(nap, -1, axis=1)-np.roll(nap, 1, axis=1))*.39
    gy = (np.roll(nap, -1, axis=0)-np.roll(nap, 1, axis=0))*.39
    normal = np.stack((-gx, gy, np.ones_like(gx)), axis=-1)
    normal /= np.linalg.norm(normal, axis=-1)[:,:,None]
    save("street_handloom_normal.png", (normal*.5+.5)*255)


def facing_uv(path):
    # UV2 runs across the width of each shaped piece. Existing game variants
    # which do not use the facing map retain the same geometry and UV1.
    doc, buf = read_glb(path)
    shape = next(s for s in doc["meshes"][0]["primitives"]
                 if doc["materials"][s["material"]]["name"] == "Binding")
    attr = shape["attributes"]
    pos = unpack(doc, buf, attr["POSITION"]).astype(float)
    if "female" in path.stem:
        pos /= [.94, .947, .94]
    x, y, z = pos.T
    u, v = unpack(doc, buf, attr["TEXCOORD_0"]).T
    # Tubes, ties and soles retain solid coloured cord rather than embroidery.
    woven_uv = np.column_stack((u, np.full_like(v, .45)))
    cuff = (abs(x) > .652) & (y > 1.27)
    sash = (y >= 1.027) & (y < 1.103)
    neck = (y >= 1.537) & (z < .054)
    panel = (y > 1.088) & (abs(x) < .20) & (z > .045) & (u <= .151)
    for mask, along, cross in [
        (cuff, u*.85, (abs(x)-.658)/.062),
        (sash, u*1.2, (y-1.03)/.066),
        (neck, u*.79, (y-1.537)/.046),
        (panel, v*.47, u/.15)
    ]:
        woven_uv[mask] = np.column_stack((along[mask],np.clip(cross[mask], .004, .996)))
    w = Writer()
    w.doc = doc
    w.binary = bytearray(buf[:doc["buffers"][0]["byteLength"]])
    if "TEXCOORD_1" in attr:
        view = doc["bufferViews"][doc["accessors"][attr["TEXCOORD_1"]]["bufferView"]]
        start = view.get("byteOffset", 0)
        w.binary[start:start+view["byteLength"]] = woven_uv.astype("<f4").tobytes()
    else:
        attr["TEXCOORD_1"] = w.acc(woven_uv, "<f4", "VEC2")
    w.save(path)


if __name__ == "__main__":
    from sew_characters import make_garment
    facings()
    for gender in ["male", "female"]:
        hair(gender)
        complexion(gender)
        for length in ["long", "short"]:
            make_garment(f"{gender}_{length}", street=True)
            facing_uv(FOLK / f"street_cut_{gender}_{length}.glb")
