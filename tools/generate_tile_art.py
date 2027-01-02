"""Create Nordgard's original, grid-aligned 32 px seasonal pixel-art atlases.

Requires Pillow. Generates the ground, construction and nature atlases; no existing maps or sprites
are edited. Atlas coordinate contract is shared with generate_tilemaps.gd.
"""
from pathlib import Path
import random
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "tiles"
SIZE = 32
COLS = 16
ROWS = 11
# N, E, S, W; diagonal bits NE, SE, SW, NW. Diagonals require both sides.
MASKS = [m for m in range(256) if all(
    not (m & diagonal) or (m & adjacent) == adjacent
    for diagonal, adjacent in [(16, 3), (32, 6), (64, 12), (128, 9)]
)]
assert len(MASKS) == 47
MASKS.append(255)  # second full-terrain tile, for variation

PALETTES = {
    "spring": dict(grass="#73894d", low="#657b45", high="#82975b", grass_dark="#47673d", grass_light="#a4b66b", flower="#e5d99b", path="#ab946e", edge="#877658", path_light="#c3ac85", soil="#805e43", soil_edge="#654c37", soil_light="#a07a52", shore="#b3a477", water="#477b87", shallow="#60969a", ripple="#86b5b0", rock="#939184", pine="#355942", pine_high="#60824d", snow=None),
    "summer": dict(grass="#688348", low="#5a743f", high="#779153", grass_dark="#416338", grass_light="#9bb366", flower="#e0c879", path="#b49a6f", edge="#8b7956", path_light="#c7ae80", soil="#805a3e", soil_edge="#654732", soil_light="#a07950", shore="#bead7f", water="#397484", shallow="#5b9096", ripple="#85b7b0", rock="#919383", pine="#31553a", pine_high="#557c46", snow=None),
    "autumn": dict(grass="#9a8d53", low="#87834b", high="#a89a61", grass_dark="#786940", grass_light="#c5aa65", flower="#d9a45f", path="#ae906a", edge="#8a7658", path_light="#c6a57d", soil="#795742", soil_edge="#624637", soil_light="#a17a53", shore="#b4a079", water="#527b82", shallow="#73989a", ripple="#a0b6aa", rock="#989084", pine="#3d5a42", pine_high="#73804d", snow=None),
    "winter": dict(grass="#c6d5d4", low="#b6c9c9", high="#d9e2de", grass_dark="#91a9aa", grass_light="#eef0e7", flower="#f3f3e9", path="#adb2ae", edge="#91a5a6", path_light="#c3c8c0", soil="#9b8b76", soil_edge="#7c7c72", soil_light="#b4a894", shore="#d7e1db", water="#9abdc7", shallow="#b4d0d1", ripple="#e1e9e3", rock="#93a5a6", pine="#52716a", pine_high="#819a8e", snow="#e2eae3"),
}


def shade(color, amount):
    c = tuple(int(color[i:i + 2], 16) for i in (1, 3, 5))
    return tuple(max(0, min(255, v + amount)) for v in c) + (255,)


def rng_for(index):
    return random.Random(7183 + index * 1009)


def ground(p, i):
    rng = rng_for(i)
    if i < 8:
        base, low, high = p["grass"], p["low"], p["high"]
    elif i < 12:
        base, low, high = p["soil"], p["soil_edge"], p["soil_light"]
    else:
        base, low, high = p["path"], p["edge"], p["path_light"]
    im = Image.new("RGBA", (32, 32), base)
    d = ImageDraw.Draw(im)
    for j in range(10):
        x, y = rng.randrange(2, 28), rng.randrange(2, 30)
        w, h = rng.randrange(2, 7), rng.randrange(1, 4)
        color = low if j % 3 == 0 else high
        d.line([(x, y + 1), (min(x + w, 30), y + 1)], fill=color)
        if w > 4:
            d.line([(x + 1, y), (min(x + w - 1, 30), y)], fill=color)
    if i < 8:
        for j in range(i % 4):
            x, y = rng.randrange(4, 28), rng.randrange(6, 28)
            if p["snow"]:
                d.line([(x - 2, y), (x + 2, y)], fill=p["high"])
                d.point((x + 2, y - 1), fill=p["grass_light"])
            else:
                d.line([(x - 2, y - 2), (x, y), (x, y - 4), (x + 2, y - 2)], fill=p["grass_dark"])
                d.point((x, y - 4), fill=p["grass_light"])
    elif i < 12:
        for y in range(4, 32, 8):
            d.line([(2, y), (29, y)], fill=low)
            d.line([(3, y - 1), (28, y - 1)], fill=high)
    else:
        for j in range(12):
            x, y = rng.randrange(2, 30), rng.randrange(2, 30)
            d.point((x, y), fill=low)
    return im


def terrain_mask(mask, margin, radius):
    # Draw with padding so erosion at a connected side does not introduce
    # a grid seam. The mask is cropped back to a single tile afterwards.
    pad = 6
    im = Image.new("L", (SIZE + 2 * pad, SIZE + 2 * pad), 0)
    d = ImageDraw.Draw(im)
    lo, hi = pad + margin, pad + SIZE - 1 - margin
    a, b = pad, pad + SIZE - 1
    d.rounded_rectangle((lo, lo, hi, hi), radius=radius, fill=255)
    if mask & 1: d.rectangle((lo, 0, hi, pad + 16), fill=255)
    if mask & 2: d.rectangle((pad + 15, lo, b + pad, hi), fill=255)
    if mask & 4: d.rectangle((lo, pad + 15, hi, b + pad), fill=255)
    if mask & 8: d.rectangle((0, lo, pad + 16, hi), fill=255)
    if mask & 16: d.rectangle((pad + 15, 0, b + pad, pad + 16), fill=255)
    if mask & 32: d.rectangle((pad + 15, pad + 15, b + pad, b + pad), fill=255)
    if mask & 64: d.rectangle((0, pad + 15, pad + 16, b + pad), fill=255)
    if mask & 128: d.rectangle((0, 0, pad + 16, pad + 16), fill=255)
    crop = (pad, pad, pad + SIZE, pad + SIZE)
    return [im.crop(crop), im.filter(ImageFilter.MinFilter(3)).crop(crop),
            im.filter(ImageFilter.MinFilter(7)).crop(crop)]


def terrain(p, kind, index, mask):
    if kind == "water":
        outer, mid, inside = p["shore"], p["shallow"], p["water"]
        margin, radius = 2, 4
    elif kind == "soil":
        outer, mid, inside = p["soil_edge"], p["soil_light"], p["soil"]
        margin, radius = 2, 4
    else:
        outer, mid, inside = p["edge"], p["path_light"], p["path"]
        margin, radius = 5, 5
    masks = terrain_mask(mask, margin, radius)
    im = Image.new("RGBA", (32, 32))
    for color, alpha in zip((outer, mid, inside), masks):
        im.paste(Image.new("RGBA", (32, 32), color), (0, 0), alpha)
    rng = rng_for(index + {"path":100, "water":200, "soil":300}[kind])
    details = Image.new("RGBA", (32, 32))
    d = ImageDraw.Draw(details)
    if kind == "water":
        for j in range(4):
            x, y = rng.randrange(3, 25), rng.randrange(4, 28)
            w = rng.randrange(3, 9)
            d.line([(x, y), (min(x + w, 30), y)], fill=shade(p["ripple"], -19))
            if j % 2 == 0:
                d.line([(x + 1, y - 1), (min(x + w - 1, 30), y - 1)], fill=p["ripple"])
        if p["snow"]:
            d.line([(5, 26), (13, 22), (19, 23)], fill=p["shallow"])
    elif kind == "soil":
        for y in range(4, 32, 8):
            d.line([(0, y), (31, y)], fill=p["soil_edge"])
            d.line([(0, y - 1), (31, y - 1)], fill=p["soil_light"])
    else:
        for j in range(15):
            x, y = rng.randrange(2, 30), rng.randrange(2, 30)
            d.point((x, y), fill=shade(p["path"], -18 if j % 3 else 19))
            if j % 5 == 0: d.point((x + 1, y), fill=p["path_light"])
    # Clip texture details to terrain core, preserving transparent transitions.
    a = details.getchannel("A")
    from PIL import ImageChops
    details.putalpha(ImageChops.multiply(a, masks[2]))
    return Image.alpha_composite(im, details)


def decoration(p, i):
    im = Image.new("RGBA", (32, 32))
    d = ImageDraw.Draw(im)
    dark, light = p["grass_dark"], p["grass_light"]
    rng = rng_for(700 + i)
    if i in (0, 1, 2, 3, 4, 11):
        for j in range(3 if i in (1, 2, 3, 11) else 2):
            x = 8 + j * 7 + rng.randrange(-2, 2)
            y = 22 + rng.randrange(-3, 3)
            if p["snow"]:
                d.line([(x - 2, y), (x + 3, y)], fill=light, width=2)
                if i in (0, 4): d.line([(x, y), (x - 2, y - 4)], fill=p["rock"])
            else:
                d.line([(x - 3, y - 3), (x, y), (x, y - 7), (x + 4, y - 4)], fill=dark, width=1)
                d.point((x, y - 7), fill=light)
                if i in (2, 3, 11):
                    color = p["flower"] if i != 11 else "#c58763"
                    d.rectangle((x - 1, y - 8, x + 1, y - 7), fill=color)
    elif i in (5, 6, 14, 15):
        for j in range(3 if i == 15 else 1 + i % 2):
            x, y = 9 + j * 7, 20 + j % 2 * 4
            w, h = (7, 5) if i == 6 else (4, 3)
            d.polygon([(x-w,y),(x-w+1,y-h),(x+1,y-h-1),(x+w,y-1),(x+w-2,y+2),(x-2,y+2)], fill=shade(p["rock"], -30))
            d.polygon([(x-w+1,y-1),(x-w+2,y-h),(x+1,y-h-1),(x+w-1,y-2),(x+1,y)], fill=p["rock"])
            d.line([(x-w+2,y-h),(x+1,y-h-1)], fill=p["snow"] or shade(p["rock"], 28))
    elif i in (8, 9):
        for j in range(5):
            x, y = 7 + j * 4, 26 - j % 3
            h = 8 + (j * 5) % 7
            d.line([(x, y), (x-2+j%2, y-h)], fill=p["rock"] if p["snow"] else dark)
            d.line([(x-2+j%2,y-h),(x-2+j%2,y-h-3)], fill="#8a7452", width=2)
    elif i in (12, 13):
        d.ellipse((4, 24, 28, 30), fill=(31, 47, 37, 105))
        d.rectangle((14, 20, 17, 27), fill="#775a43")
        for j in range(3):
            y = 24 - j * 6
            w = 12 - j * 3
            d.polygon([(16,y-15),(16-w,y),(16+w,y)], fill=p["pine"])
            d.polygon([(16,y-15),(16-w,y),(15,y-2)], fill=p["pine_high"])
            if p["snow"]:
                d.line([(16,y-14),(16-w+2,y-1),(15,y-3)], fill=p["snow"], width=2)
    elif i == 7:
        for x, y, r in [(10,21,5),(18,19,7),(23,23,4),(13,15,4)]:
            d.ellipse((x-r,y-r,x+r,y+r), fill=p["pine"] if p["snow"] else dark)
            d.ellipse((x-r+1,y-r+1,x+r-2,y), fill=p["snow"] or p["grass_light"])
    elif i == 10:
        d.line([(7,23),(25,17)], fill="#644c38", width=3)
        d.line([(8,22),(24,16)], fill="#a38560")
        if p["snow"]: d.line([(11,21),(21,17)], fill=p["snow"])
    return im



def surface(p, kind, index, mask):
    """Paintable cobblestones and horizontal planks. Same masks in each season."""
    masks = terrain_mask(mask, 3, 4)
    snow = p["snow"]
    base = p["rock"] if kind == "cobble" else "#8e6c49" if not snow else "#a39e88"
    im = Image.new("RGBA", (32, 32))
    for color, alpha in zip((shade(base, -36), shade(base, 20), base), masks):
        im.paste(Image.new("RGBA", (32, 32), color), (0, 0), alpha)
    detail = Image.new("RGBA", (32, 32))
    d = ImageDraw.Draw(detail)
    rng = rng_for(index + (1200 if kind == "cobble" else 1400))
    if kind == "cobble":
        d.rectangle((0, 0, 31, 31), fill=shade(base, -28))
        for row in range(-1, 5):
            y = row * 8
            for col in range(-1, 5):
                x = col * 9 + (4 if row % 2 else 0)
                stone = shade(base, rng.randrange(-12, 15))
                d.polygon([(x+1,y),(x+7,y),(x+8,y+2),(x+7,y+6),(x+1,y+7),(x,y+4)], fill=stone)
                d.line([(x+1,y+1),(x+6,y+1)], fill=shade(base, 32))
                if snow and rng.random() < .3:
                    d.line([(x+2,y+3),(x+5,y+3)], fill=snow)
    else:
        for row in range(4):
            y = row * 8
            d.rectangle((0,y,31,y+7), fill=shade(base, rng.randrange(-10, 10)))
            d.line((0,y,31,y), fill=shade(base, -40))
            d.line((0,y+1,31,y+1), fill=shade(base, 28))
            joint = 7 if row % 2 else 23
            d.line((joint,y+1,joint,y+7), fill=shade(base,-29))
            for _ in range(3):
                x = rng.randrange(1, 24)
                d.line((x,y+4,x+5,y+4), fill=shade(base,-10))
            for x in (2, 29):
                d.point((x,y+3), fill=shade(base,-45))
            if snow and row % 2 == 0:
                d.line((4,y+2,10,y+2), fill=snow)
    from PIL import ImageChops
    detail.putalpha(ImageChops.multiply(detail.getchannel("A"), masks[2]))
    return Image.alpha_composite(im, detail)


def boundary(p, kind, mask):
    """A 4-way joining drystone wall or split-rail wooden fence."""
    im = Image.new("RGBA", (32, 32))
    d = ImageDraw.Draw(im)
    snow = p["snow"]
    # Rectangles meet on exact tile boundaries. Collision uses the same
    # central footprint and extension directions, not the decorative top.
    runs = [(16, 0), (31, 16), (16, 31), (0, 16)]
    if kind == "wall":
        base = p["rock"]
        for i, (x, y) in enumerate(runs):
            if mask & (1 << i):
                d.line((16,16,x,y), fill=shade(base,-37), width=12)
                d.line((16,14,x,y-2), fill=shade(base,-11), width=9)
                d.line((16,12,x,y-4), fill=snow or shade(base,28), width=4)
                for n in range(6, 16, 7):
                    dx = (x-16) // 15
                    dy = (y-16) // 15
                    cx = 16+dx*n
                    cy = 16+dy*n
                    d.line((cx-dy*4,cy-dx*4,cx+dy*4,cy+dx*4), fill=shade(base,-29))
        d.rounded_rectangle((10,9,21,21), radius=2, fill=shade(base,-24))
        d.rounded_rectangle((11,8,20,16), radius=2, fill=snow or shade(base,18))
        d.line((12,17,20,17), fill=shade(base,-37))
    else:
        wood = "#86623e" if not snow else "#958772"
        for i, (x,y) in enumerate(runs):
            if mask & (1 << i):
                d.line((16,19,x,y+3), fill=shade(wood,-35), width=4)
                d.line((16,11,x,y-5), fill=shade(wood,-25), width=4)
                d.line((16,10,x,y-6), fill=snow or shade(wood,28), width=2)
                d.line((16,18,x,y+2), fill=shade(wood,18), width=2)
        d.rectangle((13,6,19,23), fill=shade(wood,-23))
        d.rectangle((14,6,17,21), fill=wood)
        d.rectangle((14,5,18,7), fill=snow or shade(wood,37))
    return im


def built_atlas(p):
    atlas = Image.new("RGBA", (512, 256))
    for kind, first in [("cobble", 0), ("planks", 3)]:
        for i, mask in enumerate(MASKS):
            atlas.paste(surface(p, kind, i, mask), (i % 16 * SIZE, (first + i // 16) * SIZE))
    for kind, row in [("wall", 6), ("fence", 7)]:
        for mask in range(16):
            atlas.paste(boundary(p, kind, mask), (mask * SIZE, row * SIZE))
    return atlas



def stream_tile(p, index, mask):
    """Opaque river/bank cell; the exact 32x32 cell is a physics barrier."""
    im = Image.new("RGBA", (32, 32), p["shore"])
    # Grass-colored disconnected corners soften the river's silhouette while
    # the visible bank is part of the deliberately nonwalkable tile.
    im.alpha_composite(terrain(p, "water", index, mask))
    return im


def bridge_tile(p, direction, part):
    """Three pieces along each crossing axis; place in the river layer.
    Two side-by-side rows of these tiles make a 64px clear passage.
    """
    # N/S flowing river: west edge, interior, east edge.
    masks = (1 | 2 | 4 | 16 | 32, 255, 1 | 4 | 8 | 64 | 128)
    im = stream_tile(p, 900 + part, masks[part])
    d = ImageDraw.Draw(im)
    wood = "#997752" if not p["snow"] else "#b2ae9b"
    # Each tile uses the entire deck width (two cells placed in parallel);
    # the deck itself is not a collision obstacle.
    for x in range(0, 32, 8):
        d.rectangle((x, 0, x+7, 31), fill=shade(wood, ((x//8)%3-1)*9))
        d.line((x,0,x,31), fill=shade(wood,-35))
        d.line((x+1,0,x+1,31), fill=shade(wood,25))
        d.line((x+4,5,x+4,23), fill=shade(wood,-12))
        for y in (3, 28):
            d.point((x+3,y), fill=shade(wood,-45))
    if part == 0:
        d.line((0,0,0,31), fill=shade(wood,-32), width=2)
    elif part == 2:
        d.line((31,0,31,31), fill=shade(wood,-32), width=2)
    if p["snow"]:
        for x,y in [(3,5),(19,20),(26,8)]:
            d.line((x,y,x,y+5),fill=p["snow"],width=2)
    return im if direction == "horizontal" else im.transpose(Image.Transpose.ROTATE_90)


def forest_tree(p, i):
    """32x64 tree sprites. Trunk lands near the bottom of the anchor cell."""
    im = Image.new("RGBA", (32, 64))
    d = ImageDraw.Draw(im)
    rng = rng_for(1700+i)
    snow = p["snow"]
    d.ellipse((5,52,27,61), fill=(27,43,31,100))
    trunk = "#776047" if i < 5 else "#c6c1ac"
    d.rectangle((13,36,18,57),fill=shade(trunk,-25))
    d.rectangle((14,37,16,56),fill=trunk)
    for x,y in [(14,43),(15,50),(16,55)]:
        d.point((x,y),fill=shade(trunk,-45))
    if i < 3:
        # Norwegian spruce, asymmetrical layers and snowy boughs.
        for j in range(5):
            top = 2+j*8+(i%2)*3
            width = 5+j*2
            y = top+17
            points=[(16,top),(max(1,16-width),y-2),(10,y-1),(16,y-4),(23,y),(min(30,16+width),y-2)]
            d.polygon(points,fill=shade(p["pine"],-9+j*2))
            d.polygon([(16,top),(max(1,16-width),y-2),(15,y-5)],fill=p["pine_high"])
            if snow:
                d.line((16,top+1,max(2,16-width)+2,y-4,14,y-7),fill=snow,width=2)
    elif i < 5:
        # Scots pine, long trunk under an irregular umbrella crown.
        for x,y,rx,ry in [(8,23,7,10),(19,15,11,12),(24,25,7,10),(14,32,12,8)]:
            d.ellipse((x-rx,y-ry,x+rx,y+ry), fill=p["pine"])
            d.ellipse((x-rx+1,y-ry+1,x+rx-2,y+ry-4), fill=p["pine_high"])
            if snow:
                d.line((max(1,x-rx+3),y-ry+2,min(30,x+rx-4),y-ry+2),fill=snow,width=2)
    else:
        # Birch loses its leaves in winter. Springs and autumn tint its crown.
        for end in [(5,19),(26,21),(9,8),(23,9),(16,5)]:
            d.line([(15,47),(16,29),end],fill=shade(trunk,-15),width=2)
        if not snow:
            for x,y,rx,ry in [(8,23,7,11),(25,23,6,10),(15,12,8,12),(16,32,12,9),(21,16,9,10)]:
                d.ellipse((x-rx,y-ry,x+rx,y+ry),fill=p["grass_dark"])
                d.ellipse((x-rx+1,y-ry+1,x+rx-2,y+ry-4),fill=p["grass_light"])
                for _ in range(4):
                    d.point((rng.randrange(max(0,x-rx+2),min(31,x+rx-1)),rng.randrange(max(0,y-ry+2),y+ry-3)), fill=p["high"])
        else:
            d.line((15,28,8,16),fill=snow)
            d.line((19,22,25,18),fill=snow)
    return im


def nature_atlas(p):
    atlas = Image.new("RGBA", (512, 224))
    for i, mask in enumerate(MASKS):
        atlas.paste(stream_tile(p,i,mask),(i%16*SIZE,i//16*SIZE))
    for i in range(6):
        atlas.paste(bridge_tile(p,"horizontal" if i<3 else "vertical",i%3),(i*SIZE,3*SIZE))
    for i in range(8):
        atlas.paste(forest_tree(p,i),(i*SIZE,4*SIZE))
    # Small brush, rocks and reeds (decorative, non-blocking).
    for i,j in enumerate([7,5,6,8,9,10,14,15]):
        atlas.paste(decoration(p,j),(i*SIZE,6*SIZE))
    return atlas


def generate():
    OUT.mkdir(exist_ok=True, parents=True)
    for season, p in PALETTES.items():
        atlas = Image.new("RGBA", (SIZE * COLS, SIZE * ROWS))
        for i in range(COLS):
            atlas.paste(ground(p, i), (i * SIZE, 0))
        for k, first in [("path", 1), ("water", 4), ("soil", 7)]:
            for i, mask in enumerate(MASKS):
                tile = terrain(p, k, i, mask)
                atlas.paste(tile, (i % 16 * SIZE, (first + i // 16) * SIZE))
        for i in range(COLS):
            atlas.paste(decoration(p, i), (i * SIZE, 10 * SIZE))
        fn = OUT / f"nordgard_{season}.png"
        atlas.save(fn, optimize=True)
        print(fn.relative_to(ROOT), atlas.size, fn.stat().st_size)
        # Source 0 coordinates and pixels are unchanged.
        built = built_atlas(p)
        fn = OUT / f"nordgard_{season}_built.png"
        built.save(fn, optimize=True)
        print(fn.relative_to(ROOT), built.size, fn.stat().st_size)
        nature = nature_atlas(p)
        fn = OUT / f"nordgard_{season}_nature.png"
        nature.save(fn, optimize=True)
        print(fn.relative_to(ROOT), nature.size, fn.stat().st_size)


if __name__ == "__main__":
    generate()
