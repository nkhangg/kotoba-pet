"""Draws the pixel-art icons (food, moods, particles) into Resources/Icons.

Style follows the cat pack: one dark outline colour, 2–3 tones per colour, hard pixels.
Food and moods are 16×16, particles 12×12; the app shows them at 1.5 pt per pixel like the cats.
Run: python3 scripts/make-pixel-icons.py [--preview out.png]
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "Resources" / "Icons"
K = (18, 14, 20, 255)          # outline (same as the cats)
CLEAR = (0, 0, 0, 0)


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def outline(im):
    """Every clear pixel touching a filled one (4-neighbours) becomes the outline colour."""
    w, h = im.size
    src = im.copy()
    px, sp = im.load(), src.load()
    for y in range(h):
        for x in range(w):
            if sp[x, y][3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and sp[nx, ny][3] and sp[nx, ny] != K:
                    px[x, y] = K
                    break
    return im


def grid(rows, palette):
    """Hand-drawn pixels: one character per pixel, '.' is clear."""
    im = Image.new("RGBA", (len(rows[0]), len(rows)), CLEAR)
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c != ".":
                im.putpixel((x, y), palette[c])
    return im


def ball(im, cx, cy, r, dark, mid, light):
    """A shaded round piece: light top-left, dark bottom-right."""
    for y in range(im.height):
        for x in range(im.width):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            if d <= r:
                side = (x - cx) + (y - cy)
                c = light if side < -r * 0.6 else dark if side > r * 0.5 else mid
                im.putpixel((x, y), c)


# MARK: Food (16×16)

def kibble():
    """Three pellets, each with its own outline, stacked back to front."""
    d, m, l = rgb("82491e"), rgb("aa6928"), rgb("d1ab78")
    im = Image.new("RGBA", (16, 16), CLEAR)
    for cx, cy in ((8.0, 6.0), (5.0, 10.5), (11.0, 10.5)):
        piece = Image.new("RGBA", (16, 16), CLEAR)
        ball(piece, cx, cy, 2.8, d, m, l)
        piece.putpixel((int(cx), int(cy)), d)   # the little hole
        im.alpha_composite(outline(piece))
    return im


def water():
    """A water drop."""
    p = {"w": rgb("4aa8e8"), "W": rgb("a8e0ff"), "d": rgb("2a6aa8")}
    return outline(grid([
        "................",
        "................",
        ".......w........",
        ".......w........",
        "......www.......",
        "......www.......",
        ".....wwwww......",
        ".....Wwwww......",
        "....wWwwwww.....",
        "....wWwwwww.....",
        "....wwwwwwd.....",
        ".....wwwwd......",
        "......ddd.......",
        "................",
        "................",
        "................",
    ], p))


def fish():
    p = {"m": rgb("c8a06a"), "l": rgb("ecd3a2"), "d": rgb("8f6a3e"), "K": K, "e": rgb("f4f0e8")}
    return outline(grid([
        "................",
        "................",
        "................",
        "................",
        "............d...",
        "..lllllll..dd...",
        ".lllllllllddd...",
        "lleKllllmmmdd...",
        "llllmmmmmmmdd...",
        ".mmmmmmmmmddd...",
        "..mmmmmmm..dd...",
        "............d...",
        "................",
        "................",
        "................",
        "................",
    ], p))


def soup():
    p = {"b": rgb("4f7fbf"), "B": rgb("2f5590"), "h": rgb("8fb8e8"),
         "s": rgb("e89a3c"), "S": rgb("f6c46e"), "r": rgb("c84a3a")}
    im = outline(grid([
        "................",
        "................",
        "................",
        "................",
        "................",
        "................",
        "................",
        ".sSSsSSrsSSsSS..",
        ".hhhhhhhhhhhhhh.",
        ".bbbbbbbbbbbbbb.",
        "..bbbbbbbbbbbB..",
        "..bbbbbbbbbbBB..",
        "...bbbbbbbbBB...",
        "....BBBBBBBB....",
        "................",
        "................",
    ], p))
    steam = (220, 226, 234, 255)   # no outline: soft wisps
    for x, y in ((5, 1), (4, 2), (5, 3), (4, 4), (5, 5),
                 (9, 0), (10, 1), (9, 2), (10, 3), (9, 4), (10, 5)):
        im.putpixel((x, y), steam)
    return im


# MARK: Moods (16×16 cat faces)

FACE = [
    "................",
    "................",
    "..ff.......ff...",
    "..fpf.....fpf...",
    "..fffffffffff...",
    ".fffffffffffff..",
    ".fEEEfffffEEEf..",
    ".fffffffffffff..",
    ".ffcfffnfffcff..",
    ".fffffffffffff..",
    "..fffffffffff...",
    "...fffffffff....",
    "................",
    "................",
    "................",
    "................",
]


def face(eyes, mouth, blush, extra=None):
    p = {"f": rgb("e9c48a"), "p": rgb("f0a0a8"), "n": rgb("d0707a"), "c": blush,
         "E": CLEAR, "M": CLEAR, "K": K, "t": rgb("7cc4f0")}
    rows = [r.replace("E", "f").replace("M", "f") for r in FACE]
    im = grid(rows, p)
    for x, y in eyes + mouth:
        im.putpixel((x, y), K)
    if extra:
        for x, y, c in extra:
            im.putpixel((x, y), c)
    return outline(im)


def mood_happy():
    eyes = [(2, 6), (3, 5), (4, 6), (10, 6), (11, 5), (12, 6)]     # ^ ^
    mouth = [(6, 9), (7, 10), (8, 9)]                              # w-ish smile
    return face(eyes, mouth, rgb("f0909a"))


def mood_normal():
    eyes = [(3, 6), (11, 6)]
    mouth = [(6, 10), (7, 9), (8, 10)]
    return face(eyes, mouth, rgb("e9c48a"))


def mood_sluggish():
    eyes = [(2, 5), (3, 6), (4, 6), (10, 6), (11, 6), (12, 5)]     # droopy
    mouth = [(6, 10), (7, 10), (8, 10)]
    tear = [(13, 7, rgb("7cc4f0")), (13, 8, rgb("7cc4f0"))]
    return face(eyes, mouth, rgb("e9c48a"), tear)


# MARK: Particles (12×12)

def heart():
    p = {"r": rgb("e04a5a"), "l": rgb("f6a0a8"), "d": rgb("a82a3a")}
    return outline(grid([
        "............",
        "............",
        "..rr...rr...",
        ".rlrr.rrrr..",
        ".lrrrrrrrr..",
        ".rrrrrrrrd..",
        "..rrrrrrd...",
        "...rrrrd....",
        "....rrd.....",
        ".....d......",
        "............",
        "............",
    ], p))


def sparkle():
    p = {"y": rgb("f6d24a"), "w": rgb("fff6c0")}
    return outline(grid([
        "............",
        ".....y......",
        ".....y......",
        "....yyy.....",
        "..yyywyyy...",
        "....yyy.....",
        ".....y......",
        ".....y...y..",
        "........yyy.",
        ".........y..",
        "............",
        "............",
    ], p))


def question():
    p = {"o": rgb("f39a2a"), "l": rgb("ffc870")}
    return outline(grid([
        "............",
        "...llooo....",
        "..lo...oo...",
        "..o....oo...",
        ".......oo...",
        "......oo....",
        ".....oo.....",
        ".....oo.....",
        "............",
        ".....oo.....",
        ".....oo.....",
        "............",
    ], p))


def anger():
    p = {"r": rgb("e03a3a")}
    return grid([
        "............",
        "..rr....rr..",
        "..r......r..",
        "..rr....rr..",
        "...rr..rr...",
        "............",
        "............",
        "...rr..rr...",
        "..rr....rr..",
        "..r......r..",
        "..rr....rr..",
        "............",
    ], p)


def bowl():
    """Hungry bubble: an empty food bowl."""
    p = {"b": rgb("d06a4a"), "B": rgb("9a4430"), "h": rgb("f0a080"), "i": rgb("5a2a20")}
    return outline(grid([
        "............",
        "............",
        "............",
        "............",
        ".hhhhhhhhhh.",
        ".biiiiiiiib.",
        ".bbbbbbbbbB.",
        "..bbbbbbbB..",
        "...BBBBBB...",
        "............",
        "............",
        "............",
    ], p))


def note():
    p = {"n": rgb("8a7ae0")}
    return outline(grid([
        "............",
        "......nnn...",
        "......n.nn..",
        "......n..n..",
        "......n.....",
        "......n.....",
        "......n.....",
        "...nnnn.....",
        "..nnnnn.....",
        "...nnn......",
        "............",
        "............",
    ], p))


def zee():
    p = {"z": rgb("b8c8e8")}
    return outline(grid([
        "............",
        "............",
        "..zzzzzz....",
        "......zz....",
        ".....zz.....",
        "....zz......",
        "...zz.......",
        "..zzzzzz....",
        "............",
        "............",
        "............",
        "............",
    ], p))


def star():
    p = {"y": rgb("f6c43a"), "w": rgb("fff0a0"), "d": rgb("c8902a")}
    return outline(grid([
        "............",
        ".....y......",
        ".....y......",
        "....ywy.....",
        ".yyyywyyyy..",
        "..yyyyyyy...",
        "...yyyyy....",
        "...yy.yy....",
        "..yd...dy...",
        "..d.....d...",
        "............",
        "............",
    ], p))


def check():
    p = {"g": rgb("4cc46a"), "l": rgb("9ee8a8"), "d": rgb("2a8a44")}
    return outline(grid([
        "............",
        "............",
        ".........gd.",
        "........ggd.",
        ".......ggd..",
        ".lg...ggd...",
        ".lgg.ggd....",
        "..gggggd....",
        "...gggd.....",
        "....gd......",
        "............",
        "............",
    ], p))


def cross():
    p = {"r": rgb("e04a4a"), "l": rgb("f6a0a0"), "d": rgb("a82a2a")}
    return outline(grid([
        "............",
        "............",
        "..lr....rd..",
        "..rrr..rrd..",
        "...rrrrrd...",
        "....rrrd....",
        "....rrrd....",
        "...rrrrrd...",
        "..rrd..rrd..",
        "..rd....rd..",
        "............",
        "............",
    ], p))


def hourglass():
    p = {"f": rgb("c8a06a"), "g": rgb("d8e4ec"), "s": rgb("f0c860")}
    return outline(grid([
        "............",
        "..ffffffff..",
        "...gggggg...",
        "...gggggg...",
        "....gssg....",
        ".....sg.....",
        ".....gs.....",
        "....gssg....",
        "...gssssg...",
        "...ssssss...",
        "..ffffffff..",
        "............",
    ], p))


def clock():
    p = {"w": rgb("f4f0e8"), "s": rgb("c8c4bc"), "h": rgb("e04a4a")}
    im = outline(grid([
        "............",
        "....wwww....",
        "...wwwwww...",
        "..wwwwwwws..",
        "..wwwwwwws..",
        "..wwwwwwws..",
        "..wwwwwwws..",
        "..wwwwwwss..",
        "...wssss....",
        "....ssss....",
        "............",
        "............",
    ], p))
    for x, y in ((5, 3), (5, 4), (5, 5), (6, 5), (7, 5)):   # hands
        im.putpixel((x, y), K)
    return im


# MARK: Items (placed on screen)

def _row(s, w):
    return s.center(w, ".")


def item_bowl(full, water=False):
    """Food bowl (terracotta); `water` draws the blue water bowl, full of water."""
    p = {"h": rgb("f0a080"), "b": rgb("d06a4a"), "B": rgb("9a4430"), "i": rgb("5a2a20"),
         "k": rgb("aa6928"), "K": rgb("d1ab78"), "d": rgb("82491e"),
         "w": rgb("4aa8e8"), "W": rgb("a8e0ff")}
    if water:
        p.update({"h": rgb("a8c8e0"), "b": rgb("5a86b0"), "B": rgb("3a5a80")})
    w = 20
    top = [_row("", w), _row("", w), _row("", w)]
    if full and not water:
        top = [_row("kKk", w), _row("kKkKkk", w), _row("dkKkKkkKkKkd", w)]
    inner = "i" * 16
    if full:
        inner = "wwWWwwwwwwWWwwww" if water else "k" * 16
    rows = top + [
        _row("h" * 18, w),
        _row("b" + inner + "b", w),
        _row("b" * 17 + "B", w),
        _row("b" * 15 + "B", w),
        _row("b" * 13 + "B", w),
        _row("B" * 12, w),
        _row("", w),
    ]
    return outline(grid(rows, p))


def item_feeder(full):
    """Automatic feeder: a hopper with a window (food level) over a tray."""
    p = {"g": rgb("e8e4ee"), "G": rgb("b8b2c4"), "D": rgb("8a8296"), "c": rgb("5a86b0"),
         "w": rgb("c8e8f8"), "W": rgb("f0fbff"),
         "k": rgb("aa6928"), "K": rgb("d1ab78"), "d": rgb("82491e"), "t": rgb("d06a4a"), "T": rgb("9a4430"),
         "r": rgb("e04a4a"), "l": rgb("6ad06a")}
    level = ["wWwwwwww", "wwwwwwww", "kKkKkkKk", "kkKkkKkk", "dkkKkkKd", "kKkkKkkk"] if full else \
            ["wWwwwwww", "wwwwwwww", "wwwwwwww", "wwwwwwww", "wwwwwwww", "wwwwwwww"]
    rows = [
        "....................",
        "....GGGGGGGGGGGG....",
        "...GggggggggggggG...",
        "...GgggggggggggDG...",
        "...Ggg" + level[0] + "gDG...",
        "...Ggg" + level[1] + "gDG...",
        "...Ggg" + level[2] + "gDG...",
        "...Ggg" + level[3] + "gDG...",
        "...Ggg" + level[4] + "gDG...",
        "...Ggg" + level[5] + "gDG...",
        "...GgggggggggggDG...",
        "...Ggg" + ("l" if full else "r") + "ggcccgggDG...",
        "...GDDDDDDDDDDDDG...",
        "....GgggGGGGgggG....",
        ".....GggG..GggG.....",
        "..tttttttttttttttt..",
        ".t" + ("kKkkKkkKkkKkkKkk" if full else "TTTTTTTTTTTTTTTT") + "t.",
        ".tttttttttttttttttt.",
        "..TTTTTTTTTTTTTTTT..",
    ]
    return outline(grid(rows, p))


def item_fountain():
    """Water fountain: an upside-down jug over a basin, a stream running down into it."""
    p = {"g": rgb("e8e4ee"), "G": rgb("b8b2c4"), "D": rgb("8a8296"),
         "j": rgb("9ad4f4"), "J": rgb("5aa8e0"), "W": rgb("e8f8ff"), "w": rgb("4aa8e8"), "s": rgb("c8ecff")}
    rows = [
        "..................",
        "......jjjjjj......",
        ".....jWjjjjJj.....",
        "....jWjjjjjjJj....",
        "....jWjjjjjjJj....",
        "....jjjjjjjjJj....",
        "....jjjjjjjjJj....",
        "....jjjjjjjjJj....",
        ".....jjjjjjJj.....",
        "......JjjjJJ......",
        ".......JJJJ.......",
        "......GGGGGG......",
        ".....GgggggDG.....",
        ".....Ggg.sDDG.....",
        ".....Ggg.sgDG.....",
        ".GGGGGGGGsGGGGGGG.",
        ".GwwwwwwsSwwwwwwG.",
        ".GwwWWwwwwwwWWwwG.",
        "..GgggggggggggDG..",
        "...GDDDDDDDDDDG...",
    ]
    p["S"] = rgb("ffffff")
    return outline(grid(rows, p))


def item_cat_tree(pompom=True):
    """Cat tree: carpeted base, a sisal post, a side shelf with a dangling pom-pom, a top perch.
    32×60; the perch's top is row 3 and the shelf's row 30 (FlockController climbs to them)."""
    im = Image.new("RGBA", (32, 60), CLEAR)
    d = ImageDraw.Draw(im)
    light, mid, dark = rgb("efe4d0"), rgb("d2c2a4"), rgb("a8957a")
    rope, ropeDark = rgb("dcb878"), rgb("b08a48")
    # Post (behind the platforms), sisal stripes every other row.
    d.rectangle((13, 7, 18, 53), fill=rope)
    for y in range(8, 54, 2):
        d.line((13, y, 18, y), fill=ropeDark)
    d.line((18, 7, 18, 53), fill=ropeDark)                # shade on the right
    # Pom-pom on a string under the shelf (a yarn ball hung there by the user replaces it).
    if pompom:
        d.line((7, 34, 7, 41), fill=rgb("8a7060"))
        ball(im, 7, 43, 2.3, rgb("b8405a"), rgb("e0607a"), rgb("f6a0b0"))
    # Shelf (left side), top at row 30.
    d.rectangle((3, 30, 18, 33), fill=mid)
    d.line((3, 30, 18, 30), fill=light)
    d.line((3, 33, 18, 33), fill=dark)
    # Top perch, a shallow tray: top at row 3, lip at both ends.
    d.rectangle((2, 3, 29, 7), fill=mid)
    d.line((4, 3, 27, 3), fill=light)
    d.line((2, 2, 3, 2), fill=mid)
    d.line((28, 2, 29, 2), fill=mid)
    d.line((2, 7, 29, 7), fill=dark)
    # Base.
    d.rectangle((1, 54, 30, 58), fill=mid)
    d.line((1, 54, 30, 54), fill=light)
    d.line((1, 58, 30, 58), fill=dark)
    return outline(im)


def item_ball():
    im = Image.new("RGBA", (10, 10), CLEAR)
    ball(im, 4.5, 4.5, 3.8, rgb("b8405a"), rgb("e0607a"), rgb("f6a0b0"))
    for x, y in ((2, 4), (3, 3), (4, 2), (3, 6), (4, 5), (5, 4), (6, 3), (5, 7), (6, 6), (7, 5)):
        im.putpixel((x, y), rgb("b8405a"))       # yarn lines
    return outline(im)


def item_bed():
    im = Image.new("RGBA", (36, 12), CLEAR)
    d = ImageDraw.Draw(im)
    d.ellipse((1, 3, 34, 11), fill=rgb("5a3e8a"))     # base, in shadow
    d.ellipse((1, 1, 34, 9), fill=rgb("7a5ab0"))      # rim
    d.ellipse((5, 2, 30, 7), fill=rgb("c8a8f0"))      # cushion
    d.line((8, 3, 14, 3), fill=rgb("e8d8ff"))         # highlight
    return outline(im)


def item_box():
    im = Image.new("RGBA", (30, 22), CLEAR)
    d = ImageDraw.Draw(im)
    light, mid, dark, inside = rgb("e0b878"), rgb("c8995a"), rgb("9a6e3a"), rgb("4a3018")
    d.polygon([(2, 7), (6, 1), (12, 1), (9, 7)], fill=mid)      # back-left flap
    d.polygon([(20, 7), (23, 1), (28, 1), (27, 7)], fill=mid)   # back-right flap
    d.rectangle((2, 6, 27, 8), fill=inside)                     # opening
    d.rectangle((2, 8, 27, 20), fill=light)                     # front face
    d.rectangle((2, 18, 27, 20), fill=mid)                      # shade at the bottom
    d.rectangle((13, 8, 16, 20), fill=rgb("d8c8a0"))            # tape
    d.line((27, 8, 27, 20), fill=dark)
    return outline(im)


def item_wand_feather():
    """The teaser's tuft: a ring at the top for the string, then pink and yellow feathers."""
    p = {"r": rgb("8a8a96"), "p": rgb("f06aa0"), "P": rgb("b8406e"), "y": rgb("f6d04a"),
         "Y": rgb("c89a20"), "w": rgb("fff0f6")}
    rows = [
        "............",
        ".....rr.....",
        ".....rr.....",
        "....pyyp....",
        "...ppyypp...",
        "..pwpyypPp..",
        "..ppPyyPpp..",
        ".pwp.yy.pPp.",
        ".pp..yY..Pp.",
        ".p..yYYy..P.",
        "...yy..Yy...",
        "...y....Y...",
        "............",
    ]
    return outline(grid(rows, p))


def item_box_front():
    return item_box().crop((0, 7, 30, 22))      # from the dark rim down


ICONS = {
    "food-kibble": kibble, "food-water": water, "food-fish": fish, "food-soup": soup,
    "mood-happy": mood_happy, "mood-normal": mood_normal, "mood-sluggish": mood_sluggish,
    "fx-heart": heart, "fx-sparkle": sparkle, "fx-question": question, "fx-anger": anger,
    "fx-bowl": bowl, "fx-note": note, "fx-z": zee, "fx-star": star,
    "fx-check": check, "fx-cross": cross, "fx-hourglass": hourglass, "fx-clock": clock,
    "item-bowl-empty": lambda: item_bowl(False), "item-bowl-full": lambda: item_bowl(True),
    "item-bowl-water": lambda: item_bowl(True, water=True),
    "item-fountain": item_fountain, "item-catTree": item_cat_tree, "item-catTree-bare": lambda: item_cat_tree(False),
    "item-feeder-full": lambda: item_feeder(True), "item-feeder-empty": lambda: item_feeder(False),
    "item-ball": item_ball, "item-bed": item_bed, "item-box": item_box, "item-box-front": item_box_front, "item-wand-feather": item_wand_feather,
}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    images = {}
    for name, draw in ICONS.items():
        im = draw()
        im.save(OUT / f"icon-{name}.png")
        images[name] = im
    if "--preview" in sys.argv:
        scale = 8
        cell = max(max(im.size) for im in images.values()) + 2
        sheet = Image.new("RGBA", (cell * scale * len(images), cell * scale), (60, 60, 70, 255))
        for i, im in enumerate(images.values()):
            big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
            sheet.alpha_composite(big, (i * cell * scale + (cell * scale - big.width) // 2,
                                        (cell * scale - big.height) // 2))
        sheet.save(sys.argv[sys.argv.index("--preview") + 1])
    print(f"Wrote {len(images)} icons to {OUT}")


if __name__ == "__main__":
    main()
