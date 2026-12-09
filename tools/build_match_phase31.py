"""Phase 3.7+: unified chamfered portrait wells, name-only seat frames, Art Deco settings button, and HD compass bezel."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
OUT = Path(__file__).resolve().parents[1] / 'assets/ui/match'
OUT.mkdir(parents=True, exist_ok=True)

def octagon(box, cut):
    x,y,r,b=box
    return [(x+cut,y),(r-cut,y),(r,y+cut),(r,b-cut),(r-cut,b),(x+cut,b),(x,b-cut),(x,y+cut)]

def fill(d,box,cut,c):
    d.polygon(octagon(box,cut),fill=c)

def outline(d,box,cut,c):
    p=octagon(box,cut); d.line(p+[p[0]],fill=c)

def panel(im,active,box=None,cut=10):
    w,h=im.size; d=ImageDraw.Draw(im)
    if box is None:
        box=(3,3,w-4,h-7)
    if active:
        m=Image.new('L',im.size); md=ImageDraw.Draw(m)
        p=octagon(box,cut); md.line(p+[p[0]],fill=230,width=3)
        glow=Image.new('RGBA',im.size,'#18e9df'); glow.putalpha(m.filter(ImageFilter.GaussianBlur(2)))
        im.alpha_composite(glow); d=ImageDraw.Draw(im)
    x,y,r,b=box
    fill(d,(x,y+3,r,b+3),cut,'#080c15')
    outline(d,(x,y+3,r,b+3),cut,'#735035')
    fill(d,box,cut,'#86fff3' if active else '#e3b776')
    fill(d,(x+1,y+1,r-1,b-1),max(1,cut-1),'#167c87' if active else '#795035')
    fill(d,(x+3,y+3,r-3,b-3),max(1,cut-2),'#e7bc7d')
    fill(d,(x+4,y+4,r-4,b-4),max(1,cut-3),'#2b3a50')
    fill(d,(x+6,y+6,r-6,b-6),max(1,cut-4),'#101a2c')
    d.line([(x+cut,y),(r-cut,y)],fill='#d5ffff' if active else '#fff1c8')
    d.line([(x+cut,b),(r-cut,b)],fill='#60f3e9' if active else '#ad754b')
    return d

def well(d,box,cut=4):
    x,y,r,b=box
    fill(d,box,cut,'#8c6a4d')
    fill(d,(x+1,y+1,r-1,b-1),max(1,cut-1),'#34485f')
    fill(d,(x+2,y+2,r-2,b-2),max(1,cut-2),'#090f1e')

def diamond(d,x,y):
    d.polygon([(x,y-2),(x+2,y),(x,y+2),(x-2,y)],fill='#c49a62')
    d.point((x,y-1),fill='#fff0bd')

def top_shape(box, cut, step=4):
    x,y,r,b=box
    # One continuous shell: raised left portrait module, slightly lower information bay.
    return [(x+cut,y),(75,y),(83,y+step),(r-cut,y+step),
            (r,y+step+cut),(r,b-cut),(r-cut,b),(x+cut,b),(x,b-cut),(x,y+cut)]

def top_panel(im, active):
    box=(3,3,228,69); cut=10
    if active:
        m=Image.new('L', im.size); md=ImageDraw.Draw(m)
        p=top_shape(box,cut); md.line(p+[p[0]],fill=230,width=3)
        glow=Image.new('RGBA',im.size,'#18e9df'); glow.putalpha(m.filter(ImageFilter.GaussianBlur(2)))
        im.alpha_composite(glow)
    d=ImageDraw.Draw(im)
    p=top_shape((3,6,228,72),cut)
    d.polygon(p,fill='#080c15'); d.line(p+[p[0]],fill='#735035')
    for i,col in [(0,'#86fff3' if active else '#e3b776'),(1,'#167c87' if active else '#795035'),(3,'#e7bc7d'),(4,'#2b3a50'),(6,'#101a2c')]:
        d.polygon(top_shape((3+i,3+i,228-i,69-i),max(1,cut-i)),fill=col)
    d.line([(13,3),(75,3),(83,7),(218,7)],fill='#d5ffff' if active else '#fff1c8')
    d.line([(13,69),(218,69)],fill='#60f3e9' if active else '#ad754b')
    return d

def build_compass_hd():
    # Draw the Art Deco compass bezel at 4x (1024x1024) and downsample to 512x512 for smooth HD edges.
    S = 4
    sz = 256 * S
    im = Image.new('RGBA', (sz, sz))
    d = ImageDraw.Draw(im)
    def sc(box): return tuple(v * S for v in box)
    def octp(b, c): return octagon(b, c)
    def octfill(b, c, col): d.polygon(octp(b, c), fill=col)

    octfill(sc((1, 1, 254, 254)), 29 * S, '#092b36')
    octfill(sc((3, 3, 252, 250)), 28 * S, '#409da0')
    octfill(sc((6, 6, 249, 247)), 27 * S, '#101b2e')
    octfill(sc((9, 9, 246, 244)), 25 * S, '#b07a40')
    octfill(sc((12, 12, 243, 241)), 23 * S, '#23354c')

    for x, y, sx, sy in [(15, 15, 1, 1), (240, 15, -1, 1), (15, 240, 1, -1), (240, 240, -1, -1)]:
        pts = [(x * S, (y + sy * 29) * S), ((x + sx * 29) * S, y * S), ((x + sx * 50) * S, y * S),
               ((x + sx * 17) * S, (y + sy * 17) * S), (x * S, (y + sy * 50) * S)]
        d.polygon(pts, fill='#314963')
        d.line([(x * S, (y + sy * 29) * S), ((x + sx * 29) * S, y * S), ((x + sx * 42) * S, y * S)],
               fill='#ffd394', width=2 * S)

    for b in [(56, 18, 199, 52), (56, 203, 199, 238), (18, 56, 52, 199), (203, 56, 238, 199)]:
        x, y, r, t = b
        octfill(sc(b), 8 * S, '#536b83')
        octfill(sc((x + 2, y + 2, r - 2, t - 2)), 6 * S, '#080f1e')

    octfill(sc((53, 53, 202, 202)), 19 * S, '#ad744d')
    octfill(sc((55, 55, 200, 200)), 18 * S, '#f3c88a')
    octfill(sc((58, 58, 197, 197)), 17 * S, '#375572')
    octfill(sc((60, 60, 195, 195)), 16 * S, '#0a1426')

    # Smooth subtle glass gradient inside central display octagon
    y0, y1 = 61 * S, 195 * S
    for yy in range(y0, y1):
        v = int(9.0 * (1.0 - (yy - y0) / float(y1 - y0)))
        col = (10 + v, 20 + v, 38 + v * 2, 255)
        for xx in range(61 * S, 195 * S):
            if im.getpixel((xx, yy))[:3] == (10, 20, 38):
                im.putpixel((xx, yy), col)

    d.line([(76 * S, 112 * S), (180 * S, 112 * S)], fill='#30465e', width=S)
    d.line([(76 * S, 133 * S), (180 * S, 133 * S)], fill='#30465e', width=S)
    d.line([(76 * S, 62 * S), (179 * S, 62 * S)], fill='#7592a9', width=S)
    d.line([(76 * S, 193 * S), (179 * S, 193 * S)], fill='#19344c', width=S)

    lights = Image.new('RGBA', im.size)
    ld = ImageDraw.Draw(lights)
    for x, y, sx, sy in [(38, 38, 1, 1), (217, 38, -1, 1), (38, 217, 1, -1), (217, 217, -1, -1)]:
        ld.line([(x * S, y * S), ((x + sx * 9) * S, (y + sy * 9) * S)], fill='#1af7ec', width=5 * S)
    ld.line([(87 * S, 245 * S), (169 * S, 245 * S)], fill='#16edec', width=4 * S)
    im = Image.alpha_composite(im, lights.filter(ImageFilter.GaussianBlur(3 * S)))
    im = Image.alpha_composite(im, lights)
    d = ImageDraw.Draw(im)
    for x, y, sx, sy in [(38, 38, 1, 1), (217, 38, -1, 1), (38, 217, 1, -1), (217, 217, -1, -1)]:
        d.line([(x * S, y * S), ((x + sx * 9) * S, (y + sy * 9) * S)], fill='#c7ffff', width=2 * S)
    d.line([(94 * S, 245 * S), (162 * S, 245 * S)], fill='#baffff', width=S)
    im.resize((512, 512), Image.Resampling.LANCZOS).save(OUT / 'compass_hd.png')

def build_compass_pixel():
    # Chunky 128x128 Hi-Bit pixel art version of the Art Deco compass bezel (no blur, crisp pixel steps).
    sz = 128
    im = Image.new('RGBA', (sz, sz))
    d = ImageDraw.Draw(im)
    def octfill(b, c, col): d.polygon(octagon(b, c), fill=col)

    octfill((0, 0, 127, 127), 15, '#092b36')
    octfill((1, 1, 126, 125), 14, '#409da0')
    octfill((3, 3, 124, 123), 13, '#101b2e')
    octfill((4, 4, 123, 122), 12, '#b07a40')
    octfill((6, 6, 121, 120), 11, '#23354c')

    for x, y, sx, sy in [(7, 7, 1, 1), (120, 7, -1, 1), (7, 120, 1, -1), (120, 120, -1, -1)]:
        pts = [(x, y + sy * 15), (x + sx * 15, y), (x + sx * 25, y),
               (x + sx * 9, y + sy * 9), (x, y + sy * 25)]
        d.polygon(pts, fill='#314963')
        d.line([(x, y + sy * 15), (x + sx * 15, y), (x + sx * 21, y)], fill='#ffd394', width=1)

    for x, y, r, t in [(28, 9, 99, 26), (28, 101, 99, 118), (9, 28, 26, 99), (101, 28, 118, 99)]:
        octfill((x, y, r, t), 4, '#536b83')
        octfill((x + 1, y + 1, r - 1, t - 1), 3, '#080f1e')

    octfill((26, 26, 101, 101), 10, '#ad744d')
    octfill((27, 27, 100, 100), 9, '#f3c88a')
    octfill((29, 29, 98, 98), 9, '#375572')
    octfill((30, 30, 97, 97), 8, '#0a1426')

    # Pixel-dithered glass scanline shading inside central screen
    for yy in range(31, 97):
        for xx in range(31, 97):
            if im.getpixel((xx, yy))[:3] == (10, 20, 38):
                if yy < 62 and (((xx + yy) & 1) == 0 or (yy & 1) == 0):
                    im.putpixel((xx, yy), (13, 25, 47, 255))

    d.line([(38, 56), (89, 56)], fill='#30465e', width=1)
    d.line([(38, 66), (89, 66)], fill='#30465e', width=1)
    d.line([(38, 31), (89, 31)], fill='#7592a9', width=1)
    d.line([(38, 96), (89, 96)], fill='#19344c', width=1)

    # Stepped crisp pixel cyan LEDs (no Gaussian blur)
    for x, y, sx, sy in [(19, 19, 1, 1), (108, 19, -1, 1), (19, 108, 1, -1), (108, 108, -1, -1)]:
        d.line([(x, y), (x + sx * 5, y + sy * 5)], fill='#0e7a80', width=3)
        d.line([(x, y), (x + sx * 5, y + sy * 5)], fill='#1af7ec', width=2)
        d.line([(x + sx, y + sy), (x + sx * 4, y + sy * 4)], fill='#c7ffff', width=1)
    d.line([(43, 122), (84, 122)], fill='#0e7a80', width=3)
    d.line([(44, 122), (83, 122)], fill='#16edec', width=2)
    d.line([(47, 122), (80, 122)], fill='#baffff', width=1)
    im.save(OUT / 'compass_pixel.png')

# Foreground mask: the 56x56 avatar fills the transparent octagon, touching its 60x60 inner frame.
# This is rendered above the whole AnimatedPortrait (including its animation/VFX children).
mask=Image.new('RGBA',(60,60),'#101a2c')
md=ImageDraw.Draw(mask)
well(md,(0,0,59,59),6)
md.polygon(octagon((2,2,57,57),4),fill=(0,0,0,0))
mask.save(OUT/'portrait_chamfer_overlay.png')

# 19x19 brown chamfered octagon wind badge matching the portrait well style.
wind = Image.new('RGBA', (19, 19), (0, 0, 0, 0))
wd = ImageDraw.Draw(wind)
well(wd, (0, 0, 18, 18), 4)
wind.save(OUT / 'wind_badge.png')

for active in (False, True):
    for kind in ('left', 'right', 'self', 'top', 'compact'):
        im = Image.new('RGBA', (96, 100))
        d = panel(im, active, box=(3, 3, 92, 93), cut=10)
        well(d, (18, 11, 77, 70), 6)
        im.save(OUT / f'seat_{kind}_{"active" if active else "normal"}.png')

build_compass_pixel()
build_compass_hd()

