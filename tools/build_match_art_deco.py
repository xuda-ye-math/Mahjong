"""Build native-resolution Hi-Bit match UI art. Pillow is a development-only dependency.
All artwork is original, with no baked names, points, text, or character portraits.
"""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / 'assets/ui/match'
OUT.mkdir(parents=True, exist_ok=True)
C = dict(shadow='#080b13', deep='#101728', dark='#111b30', blue='#1b2940', blue2='#263951', gold_dark='#80502d', gold='#e9b76d', shine='#fff0b7', teal='#247e93', cyan='#40ffff', cyan_dark='#22545d')

def octagon(box, c):
    x,y,r,b=box
    return [(x+c,y),(r-c,y),(r,y+c),(r,b-c),(r-c,b),(x+c,b),(x,b-c),(x,y+c)]

def poly(d, box, cut, fill):
    d.polygon(octagon(box, cut),fill=fill)

def outline(d, box, cut, fill):
    p=octagon(box,cut); d.line(p+[p[0]], fill=fill,width=1)

def panel(d, box, cut=7, active=False):
    x,y,r,b=box
    poly(d,(x,y+2,r,b+2),cut,'#070b14')
    poly(d,box,cut,'#237580' if active else '#362533')
    poly(d,(x+1,y+1,r-1,b-1),max(2,cut-1),'#98ffff' if active else '#f9d390')
    poly(d,(x+2,y+2,r-2,b-2),max(2,cut-2),'#16bdc7' if active else '#a46b37')
    poly(d,(x+3,y+3,r-3,b-3),max(2,cut-3),'#f8d496')
    poly(d,(x+4,y+4,r-4,b-4),max(2,cut-4),'#3c536d')
    poly(d,(x+5,y+5,r-5,b-5),max(2,cut-4),'#101b30')
    outline(d,(x+6,y+6,r-6,b-6),max(2,cut-5),'#354b68')
    d.line([(x+cut,y+1),(r-cut,y+1)],fill='#eaffff' if active else '#fff0bd')
    d.line([(x+cut,b-1),(r-cut,b-1)],fill='#2ef9ed' if active else '#bf7846')
    # Specular corner facets; leave the live content area intact.
    for xx,yy,sx,sy in [(x+2,y+cut,1,-1),(r-2,y+cut,-1,-1),(x+2,b-cut,1,1),(r-2,b-cut,-1,1)]:
        d.line([(xx,yy),(xx+sx*(cut-2),yy+sy*(cut-2))],fill='#dcffff' if active else '#fff1c7',width=1)

def well(d,box,cut=3):
    poly(d,box,cut,'#47516a'); x,y,r,b=box
    poly(d,(x+1,y+1,r-1,b-1),max(1,cut-1),'#080f20')
    d.line([(x+cut,y+1),(r-cut,y+1)],fill='#604c38')

def diamond(d,x,y,sz=2):
    d.polygon([(x,y-sz),(x+sz,y),(x,y+sz),(x-sz,y)],fill=C['gold'])
    d.point((x,y-1),fill=C['shine'])

def bracket(d,x,y,sx=1,sy=1):
    points=[(x+sx*6,y),(x,y),(x,y+sy*6),(x+sx*2,y+sy*6),(x+sx*2,y+sy*2),(x+sx*6,y+sy*2)]
    d.line(points,fill=C['gold'],width=1)
    d.point((x+sx*3,y+sy*3),fill=C['shine'])

def seat(kind,active=False):
    if kind=='top':
        w,h=224,66
        im=Image.new('RGBA',(w,h)); d=ImageDraw.Draw(im)
        # Folded down flange behind the face; true angled edge, text face stays orthogonal.
        d.polygon([(6,48),(w-7,48),(w-2,61),(w-14,65),(14,65),(1,61)],fill='#482329')
        d.line([(1,61),(14,65),(w-14,65),(w-2,61)],fill='#e1a15d')
        d.line([(15,62),(w-16,62)],fill=C['gold_dark'])
        panel(d,(1,1,w-2,59),9,active)
        well(d,(8,5,66,55),5)
        well(d,(149,34,215,52),4)
        d.line([(75,31),(213,31)],fill='#4c3b30')
        for x in (79,141): diamond(d,x,43,2)
        bracket(d,211,7,-1,1); bracket(d,74,52,1,-1)
        for x in range(90,140,10):
            d.arc((x,47,x+9,55),180,360,fill='#28394b')
        return im
    if kind=='compact':
        w,h=84,88
        im=Image.new('RGBA',(w,h)); d=ImageDraw.Draw(im)
        panel(d,(1,1,82,84),7,active)
        well(d,(16,5,67,49),4); well(d,(10,66,73,79),3)
        bracket(d,7,7); bracket(d,76,7,-1,1)
        return im
    w,h=94,122
    im=Image.new('RGBA',(w,h)); d=ImageDraw.Draw(im)
    # Folded rail mount on inward side, rendered behind the front face.
    d.polygon([(75,12),(93,5),(93,108),(75,116)],fill='#321b24')
    d.polygon([(78,13),(90,10),(90,103),(78,110)],fill='#a35a32')
    d.line([(91,8),(91,104),(78,113)],fill=C['gold'])
    for yy in (17,98):
        d.line([(82,yy),(88,yy-3),(88,yy+6),(83,yy+9)],fill='#ffcd80')
    d.polygon([(78,13),(90,10),(90,29),(78,35)],fill='#e09b58')
    d.polygon([(78,92),(90,85),(90,103),(78,110)],fill='#53292a')
    d.line([(80,15),(90,11),(90,103),(80,109)],fill='#ffe2a0')
    d.line([(83,22),(87,20),(87,95),(83,98)],fill='#6b3928')
    # Keep portrait and text in a straight, non-skewed frontal plane.
    panel(d,(1,1,83,119),9,active)
    well(d,(8,7,76,77),6)
    well(d,(10,99,74,114),3)
    d.line([(11,96),(73,96)],fill='#765535')
    for x in (7,77): diamond(d,x,88,2)
    for x,sx in ((7,1),(77,-1)):
        bracket(d,x,8,sx,1); bracket(d,x,112,sx,-1)
    if kind=='right':
        im=im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    return im

for kind in ('left','right','top','compact'):
    for active in (False,True):
        im=seat(kind,active)
        if active:
            from PIL import ImageFilter
            mask=Image.new('L', im.size); mp=mask.load()
            for yy in range(im.height):
                for xx in range(im.width):
                    r,g,b,a=im.getpixel((xx,yy))
                    if a and g>150 and b>150 and g>r*1.3: mp[xx,yy]=220
            glow=Image.new('RGBA', im.size, (20,255,245,0)); glow.putalpha(mask.filter(ImageFilter.GaussianBlur(2)))
            im=Image.alpha_composite(glow,im)
        im.save(OUT/f'seat_{kind}_{"active" if active else "normal"}.png')

# Dora panel: title and live tile area are left empty.
im=Image.new('RGBA',(174,76)); d=ImageDraw.Draw(im)
panel(d,(1,1,172,72),10,True)
well(d,(6,23,167,66),5)
for x,sx in ((8,1),(165,-1)): bracket(d,x,7,sx,1); diamond(d,x+sx*11,15,2)
d.line([(28,20),(145,20)],fill='#59452f')
d.line([(10,70),(164,70)],fill=C['teal'])
im.save(OUT/'dora_frame.png')

# Compass: 256px native pixel art aligned to the live 512px viewport.
im=Image.new('RGBA',(256,256)); d=ImageDraw.Draw(im)
poly(d,(1,1,254,254),29,'#07131e')
poly(d,(3,3,252,250),28,'#175661')
poly(d,(5,5,250,247),26,'#93f7ec')
poly(d,(7,7,248,245),25,'#a46c39')
poly(d,(9,9,246,243),24,'#ffe2a1')
poly(d,(12,12,243,240),22,'#465e77')
poly(d,(15,15,240,237),20,'#111d32')
# facet plates, fine luminous edge and warm gold corners
for x,y,sx,sy in [(18,18,1,1),(237,18,-1,1),(18,237,1,-1),(237,237,-1,-1)]:
    d.polygon([(x,y+sy*25),(x+sx*25,y),(x+sx*45,y),(x+sx*32,y+sy*11),(x+sx*11,y+sy*32),(x,y+sy*45)],fill='#243d57')
    d.line([(x,y+sy*25),(x+sx*25,y),(x+sx*44,y)],fill='#ffd082',width=3)
    d.line([(x+sx*8,y+sy*31),(x+sx*31,y+sy*8)],fill='#91ffef',width=2)
for box in ((56,18,199,54),(56,202,199,238),(18,56,54,199),(202,56,238,199)):
    x,y,r,b=box
    poly(d,box,9,'#425d78'); poly(d,(x+3,y+3,r-3,b-3),7,'#060e1d'); outline(d,(x+5,y+5,r-5,b-5),6,'#22354e')
# screen enlarged within same octagonal mesh
poly(d,(53,53,202,202),22,'#6f4433')
poly(d,(55,55,200,200),21,'#ffdc99')
poly(d,(59,59,196,196),19,'#a86d48')
poly(d,(62,62,193,193),17,'#54799d')
poly(d,(65,65,190,190),15,'#080f20')
for y in range(67,189):
    for x in range(67,189):
        if im.getpixel((x,y))[:3]==(8,15,32):
            v=int(10*(1-(y-67)/122)); d.point((x,y),fill=(8+v,15+v,32+2*v))
d.line([(83,68),(171,68),(184,81)],fill='#728aa6',width=2)
d.line([(79,188),(177,188)],fill='#162d46',width=2)
d.line([(78,112),(177,112)],fill='#273b52')
d.line([(79,132),(176,132)],fill='#263b54')
# Four high energy light modules and soft pixel halos.
from PIL import ImageFilter
lights=Image.new('RGBA',im.size); ld=ImageDraw.Draw(lights)
for x,y,sx,sy in [(38,38,1,1),(217,38,-1,1),(38,217,1,-1),(217,217,-1,-1)]:
    ld.line([(x,y),(x+sx*10,y+sy*10)],fill='#0cfff3',width=6)
ld.line([(87,246),(169,246)],fill='#0cfff3',width=5)
im=Image.alpha_composite(im,lights.filter(ImageFilter.GaussianBlur(5)))
im=Image.alpha_composite(im,lights); d=ImageDraw.Draw(im)
for x,y,sx,sy in [(38,38,1,1),(217,38,-1,1),(38,217,1,-1),(217,217,-1,-1)]:
    d.line([(x,y),(x+sx*10,y+sy*10)],fill='#d1ffff',width=2)
d.line([(94,246),(162,246)],fill='#caffff',width=2)
im.save(OUT/'compass_pixel.png')

# Button states and wind badge.
for name,active in [('normal',False),('hover',True),('pressed',True)]:
    im=Image.new('RGBA',(36,36)); d=ImageDraw.Draw(im); panel(d,(1,1,34,33),6,active)
    if name=='pressed': poly(d,(6,6,29,28),4,'#234453')
    im.save(OUT/f'settings_{name}.png')
im=Image.new('RGBA',(22,18)); d=ImageDraw.Draw(im); panel(d,(0,0,21,15),4); im.save(OUT/'wind_badge.png')
