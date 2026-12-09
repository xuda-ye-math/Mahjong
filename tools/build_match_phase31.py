"""Phase 3.7: unified tight chamfered portrait wells and integrated top shell."""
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

def panel(im,active):
    w,h=im.size; d=ImageDraw.Draw(im)
    box=(3,3,w-4,h-7); cut=10
    if active:
        m=Image.new('L',im.size); md=ImageDraw.Draw(m)
        p=octagon(box,cut); md.line(p+[p[0]],fill=230,width=3)
        glow=Image.new('RGBA',im.size,'#18e9df'); glow.putalpha(m.filter(ImageFilter.GaussianBlur(2)))
        im.alpha_composite(glow); d=ImageDraw.Draw(im)
    x,y,r,b=box
    fill(d,(x,y+3,r,b+3),cut,'#080c15')
    outline(d,(x,y+3,r,b+3),cut,'#735035')
    fill(d,box,cut,'#86fff3' if active else '#e3b776')
    fill(d,(x+1,y+1,r-1,b-1),cut-1,'#167c87' if active else '#795035')
    fill(d,(x+3,y+3,r-3,b-3),cut-2,'#e7bc7d')
    fill(d,(x+4,y+4,r-4,b-4),cut-3,'#2b3a50')
    fill(d,(x+6,y+6,r-6,b-6),cut-4,'#101a2c')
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
    return [(x+cut,y),(77,y),(85,y+step),(r-cut,y+step),
            (r,y+step+cut),(r,b-cut),(r-cut,b),(x+cut,b),(x,b-cut),(x,y+cut)]

def top_panel(im, active):
    box=(3,3,244,77); cut=10
    if active:
        m=Image.new('L', im.size); md=ImageDraw.Draw(m)
        p=top_shape(box,cut); md.line(p+[p[0]],fill=230,width=3)
        glow=Image.new('RGBA',im.size,'#18e9df'); glow.putalpha(m.filter(ImageFilter.GaussianBlur(2)))
        im.alpha_composite(glow)
    d=ImageDraw.Draw(im)
    p=top_shape((3,6,244,80),cut)
    d.polygon(p,fill='#080c15'); d.line(p+[p[0]],fill='#735035')
    for i,col in [(0,'#86fff3' if active else '#e3b776'),(1,'#167c87' if active else '#795035'),(3,'#e7bc7d'),(4,'#2b3a50'),(6,'#101a2c')]:
        d.polygon(top_shape((3+i,3+i,244-i,77-i),max(1,cut-i)),fill=col)
    d.line([(13,3),(77,3),(85,7),(234,7)],fill='#d5ffff' if active else '#fff1c8')
    d.line([(13,77),(234,77)],fill='#60f3e9' if active else '#ad754b')
    return d

# Foreground mask: the 60x60 avatar fills the transparent octagon, touching its inner frame.
# This is rendered above the whole AnimatedPortrait (including its animation/VFX children).
mask=Image.new('RGBA',(64,64),'#101a2c')
md=ImageDraw.Draw(mask)
well(md,(0,0,63,63),6)
md.polygon(octagon((2,2,61,61),4),fill=(0,0,0,0))
mask.save(OUT/'portrait_chamfer_overlay.png')

for active in (False,True):
    for kind in ('left','right','self','top'):
        im=Image.new('RGBA',(248,84) if kind=='top' else (100,132))
        d=top_panel(im,active) if kind=='top' else panel(im,active)
        if kind=='top':
            # Same 64px well and 60px cut-corner opening as the other seats.
            well(d,(14,9,77,72),6)
            d.line([(82,39),(235,39)],fill='#71563f')
            well(d,(116,48,200,68),4)
            diamond(d,106,58); diamond(d,210,58)
            d.line([(84,58),(99,58)],fill='#34485f')
            d.line([(217,58),(232,58)],fill='#34485f')
        else:
            well(d,(18,13,81,76),6)
            d.line([(12,82),(87,82)],fill='#77573e')
            d.line([(14,101),(85,101)],fill='#72563d')
            well(d,(13,104,86,121))
            diamond(d,11,91); diamond(d,88,91)
        im.save(OUT/f'seat_{kind}_{"active" if active else "normal"}.png')

# Phase 3.2: wind badge with a generous flat interior for 12px glyphs.
wind = Image.new('RGBA', (24, 24))
d = ImageDraw.Draw(wind)
fill(d, (1, 2, 22, 23), 4, '#080d16')
fill(d, (1, 1, 22, 22), 4, '#90613d')
fill(d, (1, 1, 22, 21), 4, '#e7bc7d')
fill(d, (2, 2, 21, 20), 3, '#fff0c8')
fill(d, (3, 3, 20, 20), 2, '#34485f')
fill(d, (4, 4, 19, 19), 1, '#101a2c')
wind.save(OUT / 'wind_badge.png')
