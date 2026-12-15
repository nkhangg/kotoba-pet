"""Paint more cats from the white sheet: solid recolours and patterned coats.

Run from the repo root:  python3 scripts/make-cat-variants.py [preview.png]
Writes Resources/Pets/cat-<id>.png for every coat below.
The white sheet's fur uses three tones (base, shade, highlight); everything else
(outline, eyes, nose, inner ear) is left alone.
"""
import sys
from PIL import Image

F = 64
WHITE = ((189, 181, 200, 255), (147, 139, 158, 255), (225, 222, 231, 255))  # base, shade, hi
# Sprite rows whose cat faces left (same list as make-cow-cat.py): pattern offsets mirror there.
LEFT = {4, 11, 21, 25, 27, 39, 44, 48, 50, 52, 54, 58, 60, 63}


def tones(base, shade, hi):
    return {WHITE[0]: base + (255,), WHITE[1]: shade + (255,), WHITE[2]: hi + (255,)}


CREAM = tones((226, 200, 156), (190, 158, 112), (245, 230, 200))
CHOCO = tones((116, 78, 58), (82, 54, 40), (154, 112, 86))
SILVER = tones((156, 158, 166), (116, 118, 128), (198, 200, 206))
SNOW = tones((232, 230, 234), (182, 178, 188), (250, 249, 251))
GINGER = tones((196, 118, 48), (150, 82, 34), (226, 170, 110))
INK = tones((52, 46, 52), (32, 28, 34), (84, 76, 82))
SEAL = tones((92, 66, 56), (64, 44, 38), (124, 94, 80))
SIAM_BODY = tones((232, 218, 196), (198, 180, 156), (247, 240, 226))
BRITISH = tones((138, 143, 158), (104, 109, 126), (178, 183, 196))
TABBY = tones((160, 148, 130), (120, 108, 94), (200, 190, 170))
TABBY_STRIPE = tones((96, 84, 72), (72, 62, 54), (128, 114, 98))


def in_spots(dx, dy, spots):
    return any(((dx - ox) / rx) ** 2 + ((dy - oy) / ry) ** 2 <= 1 for ox, oy, rx, ry in spots)


# Each coat: (palette for a fur pixel) = f(dx toward the head, dy down, distance info).
def solid(pal):
    return lambda dx, dy, far: pal


def calico(dx, dy, far):
    if in_spots(dx, dy, [(6, -6, 6, 4), (-12, -2, 5, 4)]):
        return GINGER
    if in_spots(dx, dy, [(-4, -6, 4, 3), (12, -10, 3, 3)]):
        return INK
    return SNOW


def siamese(dx, dy, far):
    # Points: face and ears (head end, upper half), tail tip, paws.
    if (dx > 6 and dy < -3) or far > 0.8 or dy > 9:
        return SEAL
    return SIAM_BODY


def tabby(dx, dy, far):
    # Thin stripes over the back and flanks only; the belly stays plain.
    return TABBY_STRIPE if int(dx + 100) % 6 == 0 and dy < 3 else TABBY


COATS = {
    "cream": solid(CREAM),
    "chocolate": solid(CHOCO),
    "silver": solid(SILVER),
    "calico": calico,
    "siamese": siamese,
    "tabby": tabby,
    "british": solid(BRITISH),
}
# Coats with coloured eyes (the sheet's eyes are outline-dark): iris colour.
EYES = {"british": (214, 140, 52, 255)}
OUTLINE = (18, 14, 20, 255)
GLINT = (211, 223, 225, 255)


def colour_eyes(img, iris):
    """Each eye is a 2x2 block: the white glint and three dark pixels. Paint the dark ones."""
    px = img.load()
    W, H = img.size
    glints = [(x, y) for y in range(H) for x in range(W) if px[x, y] == GLINT]
    for gx, gy in glints:
        for ox in (-1, 0):
            for oy in (-1, 0):
                block = [(gx + ox + i, gy + oy + j) for i in (0, 1) for j in (0, 1)]
                if not all(0 <= x < W and 0 <= y < H for x, y in block):
                    continue
                dark = [(x, y) for x, y in block if (x, y) != (gx, gy) and px[x, y] == OUTLINE]
                if len(dark) == 3:
                    for x, y in dark:
                        px[x, y] = iris
                    break
            else:
                continue
            break



def paint(src, coat):
    px = src.load()
    out = src.copy()
    po = out.load()
    W, H = src.size
    for r in range(H // F):
        d = -1 if r in LEFT else 1
        for c in range(W // F):
            x0, y0 = c * F, r * F
            fur = [(x, y) for y in range(y0, y0 + F) for x in range(x0, x0 + F)
                   if px[x, y][3] and px[x, y] in WHITE]
            if not fur:
                continue
            cx = sum(p[0] for p in fur) / len(fur)
            cy = sum(p[1] for p in fur) / len(fur)
            reach = max(((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 for x, y in fur) or 1
            for x, y in fur:
                dx, dy = (x - cx) * d, y - cy
                far = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 / reach
                po[x, y] = coat(dx, dy, far)[px[x, y]]
    return out


def main():
    src = Image.open("Resources/Pets/cat-white.png").convert("RGBA")
    made = []
    only = sys.argv[2:]  # optional: coat names to (re)make
    for name, coat in COATS.items():
        if only and name not in only:
            continue
        img = paint(src, coat)
        if name in EYES:
            colour_eyes(img, EYES[name])
        img.save(f"Resources/Pets/cat-{name}.png")
        made.append(img)
    if len(sys.argv) > 1:  # preview: a few poses per coat, 3x
        rows = [(5, 0), (5, 2), (4, 0), (22, 0), (21, 0), (45, 0), (10, 2), (52, 1)]
        cw, ch = 56, 48
        pv = Image.new("RGBA", (len(rows) * cw * 3, len(made) * ch * 3), (36, 40, 48, 255))
        for ci, img in enumerate(made):
            for ri, (r, f) in enumerate(rows):
                cell = img.crop((f * 64 + 4, r * 64 + 48 - ch, f * 64 + 4 + cw, r * 64 + 48))
                pv.alpha_composite(cell.resize((cw * 3, ch * 3), Image.NEAREST), (ri * cw * 3, ci * ch * 3))
        pv.save(sys.argv[1])


main()
