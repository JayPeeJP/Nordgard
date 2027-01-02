"""Original modular 32px exterior atlas for Nordgard.
Only regenerates the PNG; edited TileMaps and game scenes are untouched.
"""
from pathlib import Path
from PIL import Image, ImageDraw
import random

ROOT = Path(__file__).resolve().parents[1]
SIZE = 32
OUT = ROOT / "assets/tiles/nordgard_buildings.png"
INK = "#362d25"
TRIM = "#b99a70"


def blank(w=32, h=32):
    return Image.new("RGBA", (w, h))


def shade(v):
    return (v, v, v, 255)


def roof_row(part, snow=False):
    """Eight modules per row: hip, edges, repeatable slopes and ridge."""
    im = blank(256, 32)
    d = ImageDraw.Draw(im)
    edge = [(5,0),(250,0),(250,31),(5,31)]
    if part == 0:
        edge = [(43,3),(212,3),(250,29),(250,31),(5,31),(5,29)]
    mask = Image.new("L", im.size)
    ImageDraw.Draw(mask).polygon(edge, fill=255)
    # Grayscale texture intentionally accepts the building's roof tint.
    d.rectangle((0,0,255,31),fill=shade(204))
    d.rectangle((128,0,255,31),fill=shade(170))
    rng=random.Random(42+part)
    for y in range(0,32,8):
        for x in range(-16+(y//8%2)*8,256,16):
            v = (205 if x<128 else 171)+rng.randint(-9,12)
            d.rectangle((x,y+1,x+15,y+7),fill=shade(v))
            d.line((x,y+7,x+15,y+7), fill=shade(v-43))
            d.line((x+1,y+1,x+14,y+1),fill=shade(min(v+31,255)))
            d.line((x,y+1,x,y+6),fill=shade(v-32))
    d.rectangle((123,0,132,31),fill=shade(102))
    d.rectangle((125,0,128,31),fill=shade(228))
    d.line((130,0,130,31),fill=shade(157),width=2)
    if part==2:
        d.rectangle((0,27,255,31),fill=shade(91))
        d.line((5,27,250,27),fill=shade(182))
    im.putalpha(mask)
    # Dark hip/side outlines follow the silhouette and align between rows.
    d = ImageDraw.Draw(im)
    if part == 0:
        d.line(edge[:4], fill=shade(76), width=2)
        d.line([edge[4],edge[5],edge[0]],fill=shade(76),width=2)
    else:
        d.line((5,0,5,31), fill=shade(75),width=2)
        d.line((250,0,250,31), fill=shade(75),width=2)
    if not snow:
        return im
    snow_im=blank(256,32)
    sd=ImageDraw.Draw(snow_im)
    sd.rectangle((0,0,127,31),fill="#dce8e5")
    sd.rectangle((128,0,255,31),fill="#b9cfd1")
    for x in range(12,248,15):
        y=(x*3+part*5)%26
        sd.line((x,y,min(248,x+7),y),fill="#edf3ed" if x<128 else "#d3e2e0")
    sd.rectangle((123,0,131,31),fill="#eff4ec")
    sd.line((131,0,131,31),fill="#9eb6bd",width=2)
    if part==2:
        for x in range(256):
            y=21+(x//7%3)*2+(x//19%2)
            sd.line((x,y,x,31),fill=(0,0,0,0))
    from PIL import ImageChops
    snow_im.putalpha(ImageChops.multiply(snow_im.getchannel("A"),mask))
    return snow_im


def wall(x, vertical=False):
    im=blank()
    d=ImageDraw.Draw(im)
    a,b=(16,31) if x==0 else ((0,15) if x==7 else (0,31))
    d.rectangle((a,0,b,31),fill=shade(213))
    rng=random.Random(228+x)
    if vertical:
        for px in range(a,b+1,8):
            d.rectangle((px,0,min(b,px+7),31),fill=shade(205+rng.randint(-19,19)))
            d.line((px,0,px,31),fill=shade(113))
            if px+1<=b:d.line((px+1,0,px+1,31),fill=shade(245))
            for yy in (8,24):d.point((min(b,px+4),yy),fill=shade(130))
    else:
        for y in range(0,32,8):
            v=215+rng.randint(-14,14)
            d.rectangle((a,y,b,y+7),fill=shade(v))
            d.line((a,y+1,b,y+1),fill=shade(min(v+25,255)))
            d.line((a,y+7,b,y+7),fill=shade(v-56))
            xx=rng.randrange(a,b-2)
            d.line((xx,y+4,min(b,xx+6),y+4),fill=shade(v-21))
    # Visible ends of overlapping logs act as corner posts.
    if x in (0,7):
        cx=17 if x==0 else 15
        d.line((cx,0,cx,31),fill=shade(80),width=3)
        for y in range(1,32,8):
            left,right=(a+2,a+7) if x==0 else (b-7,b-2)
            d.rectangle((left,y,right,y+5),fill=shade(190))
            d.line((left,y+1,right,y+1),fill=shade(255))
    return im


def trim(x):
    im=blank()
    d=ImageDraw.Draw(im)
    if x<3:
        a,b=(16,31) if x==0 else ((0,15) if x==2 else (0,31))
        d.rectangle((a,24,b,31),fill="#6e6a5d")
        for q in range(a,b+1,9):
            d.line((q,25,q+1,31),fill="#49483f")
            d.line((q+1,25,min(b,q+6),25),fill="#a5a08c")
    elif x<6:
        a,b=(4,31) if x==3 else ((0,27) if x==5 else (0,31))
        d.rectangle((a,0,b,10),fill=INK)
        d.rectangle((a+1,1,b-1,6),fill="#906d48")
        d.line((a+1,2,b-1,2),fill="#c4a477")
        d.line((a,9,b,9),fill="#211c18")
    elif x==6: # cap and upper half of chimney
        d.rectangle((9,12,29,31),fill="#44433c")
        d.rectangle((12,13,26,31),fill="#868277")
        d.rectangle((7,10,31,15),fill="#3e423e")
        d.line((8,10,30,10),fill="#a5a49b")
        d.line((12,23,26,23),fill="#5e5b51")
    else:
        d.rectangle((9,0,29,19),fill="#494940")
        d.rectangle((12,0,26,16),fill="#898478")
        for y in (0,8,16):
            d.line((12,y,26,y),fill="#5e5b51")
        d.line((17,1,17,7),fill="#5e5b51")
        d.line((22,9,22,16),fill="#5e5b51")
    return im


def window(lit=False):
    im=blank(64,64)
    d=ImageDraw.Draw(im)
    if not lit:
        d.rectangle((12,18,51,48),fill=INK)
        d.rectangle((15,20,48,45),fill=TRIM)
    glass="#f2cb78" if lit else "#7f9c9c"
    d.rectangle((17,22,29,31),fill=glass)
    d.rectangle((33,22,46,31),fill=glass)
    d.rectangle((17,35,29,43),fill="#deb15d" if lit else "#607e82")
    d.rectangle((33,35,46,43),fill="#deb15d" if lit else "#607e82")
    if not lit:
        d.line((18,23,27,23),fill="#b8cbca")
        d.line((34,23,44,23),fill="#b8cbca")
        d.rectangle((9,47,54,50),fill="#b89665")
        d.line((10,48,53,48),fill="#d3b98b")
    return im


def door():
    im=blank(64,64)
    d=ImageDraw.Draw(im)
    d.rectangle((10,11,53,60),fill=INK)
    d.rectangle((13,12,50,59),fill="#b58b5c")
    d.rectangle((16,15,47,57),fill="#89613a")
    for x in (17,25,33,41):
        d.line((x,15,x,57),fill="#5e412b")
        d.line((x+1,16,x+1,56),fill="#a77d4d")
    for y in (20,50):
        d.rectangle((16,y,47,y+3),fill="#503a29")
        d.line((17,y,46,y),fill="#b58b5c")
    d.rectangle((40,37,44,41),fill="#d7b46e")
    d.point((41,37),fill="#f5da9e")
    d.rectangle((7,60,56,63),fill="#777163")
    d.line((9,60,54,60),fill="#b4a78c")
    return im


def optional_fixture(i):
    im=blank()
    d=ImageDraw.Draw(im)
    if i==0 or i==1: # shutter pair
        a,b=(7,20) if i==0 else (11,24)
        d.rectangle((a,4,b,27),fill="#554331")
        d.rectangle((a+2,6,b-2,25),fill="#8f794e")
        for x in range(a+3,b-1,4):d.line((x,7,x,24),fill="#645239")
    elif i==2: # small attic vent
        d.rectangle((8,8,23,23),fill=INK)
        d.rectangle((10,10,21,21),fill="#655d4b")
        for y in (12,16,20):d.line((10,y,21,y),fill="#c2ad88")
    else: # flower box
        d.rectangle((3,19,28,28),fill="#5e422c")
        d.line((4,20,27,20),fill="#b18a5b")
        for x in (7,13,19,24):
            d.line((x,19,x,12),fill="#45613b",width=2)
            d.rectangle((x-1,10,x+1,12),fill="#d5b36b")
    return im


def put(atlas,tile,x,y):
    atlas.paste(tile,(x*SIZE,y*SIZE))


def generate():
    atlas=blank(256,352) # 8 columns x 11 rows, 88 independent modules
    for snow in (False,True):
        for part in range(3):
            strip=roof_row(part,snow)
            for x in range(8):
                put(atlas,strip.crop((x*32,0,(x+1)*32,32)),x,part+(3 if snow else 0))
    for x in range(8):
        put(atlas,wall(x),x,6)
        put(atlas,wall(x,True),x,7)
        put(atlas,trim(x),x,8)
    for idx in range(4):
        x,y=idx%2,idx//2
        r=(x*32,y*32,(x+1)*32,(y+1)*32)
        put(atlas,window().crop(r),idx,9)
        put(atlas,window(True).crop(r),idx+4,9)
        put(atlas,door().crop(r),idx,10)
        put(atlas,optional_fixture(idx),idx+4,10)
    OUT.parent.mkdir(parents=True,exist_ok=True)
    atlas.save(OUT,optimize=True)
    print(OUT.relative_to(ROOT), atlas.size, OUT.stat().st_size)

if __name__=="__main__":
    generate()
