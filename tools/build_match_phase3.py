"""Phase 3 art: native-pixel perspective shells. No portraits or live text baked in."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
OUT=Path(__file__).resolve().parents[1]/'assets/ui/match'

def inset(points, amount):
    cx=sum(x for x,y in points)/len(points); cy=sum(y for x,y in points)/len(points)
    return [(round(x+(cx-x)*amount),round(y+(cy-y)*amount)) for x,y in points]

def outline(d,p,c,w=1): d.line(p+[p[0]],fill=c,width=w)
def face(d,p):
    d.polygon(p,fill='#142036')
    a,b,c,e=p[0],p[1],p[-2],p[-1]
    d.line([a,b],fill='#53657d',width=1)

def shell(im,p,active):
    d=ImageDraw.Draw(im)
    base=[(x,y+4) for x,y in p]
    d.polygon(base,fill='#080e19'); outline(d,base,'#503025',2)
    d.line(base[3:7],fill='#8a5130',width=2)
    if active:
        mask=Image.new('L',im.size); md=ImageDraw.Draw(mask); outline(md,p,255,3)
        halo=Image.new('RGBA',im.size,'#13f7ed'); halo.putalpha(mask.filter(ImageFilter.GaussianBlur(3)).point(lambda v:int(v*.65)))
        im.alpha_composite(halo); d=ImageDraw.Draw(im)
    d.polygon(p,fill='#75fff3' if active else '#dfa862')
    q=inset(p,.035); d.polygon(q,fill='#0c5965' if active else '#74472d')
    q=inset(p,.070); d.polygon(q,fill='#f4cc89')
    q=inset(p,.100); face(d,q)
    # specular light on top and dark bevel on the lower edge
    d.line(p[:3],fill='#d1ffff' if active else '#fff0b9',width=1)
    d.line(p[3:7],fill='#28e4dd' if active else '#a66a3c',width=1)
    return d

def well(d,b):
    x,y,r,t=b; p=[(x+4,y),(r-4,y),(r,y+4),(r,t-4),(r-4,t),(x+4,t),(x,t-4),(x,y+4)]
    d.polygon(p,fill='#95704d'); d.polygon(inset(p,.055),fill='#090f20')

def motif(d,x,y):
    for a,b in [(0,-3),(3,0),(0,3),(-3,0)]:
        d.polygon([(x+a,y+b-2),(x+a+2,y+b),(x+a,y+b+2),(x+a-2,y+b)],fill='#b88a54')

for active in (False,True):
    for kind in ('left','right','self','top'):
        if kind=='top':
            im=Image.new('RGBA',(280,74)); p=[(22,3),(79,3),(92,12),(248,12),(275,32),(275,62),(264,68),(12,68),(4,59),(4,23)]
            d=shell(im,p,active)
            well(d,(17,10,78,65)); well(d,(207,37,269,61))
            d.line([(91,34),(265,34)],fill='#745034'); d.line([(89,61),(199,61)],fill='#344861')
            for i in range(96,190,12): d.arc((i,50,i+12,62),180,360,fill='#2b4055')
            motif(d,199,58)
        else:
            im=Image.new('RGBA',(112,148)); p=[(30,4),(96,4),(108,16),(98,93),(90,128),(76,141),(9,141),(3,129),(20,16)]
            # The full shell is tilted: no side appendage. Main portrait remains upright.
            d=shell(im,p,active)
            portrait_well=[(30,12),(98,12),(100,16),(92,82),(88,86),(21,86),(19,82),(27,16)]
            d.polygon(portrait_well,fill='#95704d'); d.polygon(inset(portrait_well,.055),fill='#090f20')
            # A distinct low-angle lower face, widening the visual fold between portrait and data.
            d.polygon([(22,85),(95,85),(87,126),(76,134),(11,134)],fill='#10192b')
            d.line([(22,85),(95,85)],fill='#bc8d62',width=1)
            d.line([(15,114),(87,114)],fill='#614a38')
            well(d,(12,115,83,132))
            motif(d,15,101); motif(d,88,101)
            if kind=='right': im=im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        im.save(OUT/f'seat_{kind}_{"active" if active else "normal"}.png')

# Less crowded central bezel: broad gunmetal facets, 3-row display, independent LEDs.
im=Image.new('RGBA',(256,256)); d=ImageDraw.Draw(im)
def octp(b,c):
    x,y,r,t=b; return [(x+c,y),(r-c,y),(r,y+c),(r,t-c),(r-c,t),(x+c,t),(x,t-c),(x,y+c)]
def octfill(b,c,col): d.polygon(octp(b,c),fill=col)
octfill((1,1,254,254),29,'#092b36')
octfill((3,3,252,250),28,'#409da0')
octfill((6,6,249,247),27,'#101b2e')
octfill((9,9,246,244),25,'#b07a40')
octfill((12,12,243,241),23,'#23354c')
for x,y,sx,sy in [(15,15,1,1),(240,15,-1,1),(15,240,1,-1),(240,240,-1,-1)]:
    d.polygon([(x,y+sy*29),(x+sx*29,y),(x+sx*50,y),(x+sx*17,y+sy*17),(x,y+sy*50)],fill='#314963')
    d.line([(x,y+sy*29),(x+sx*29,y),(x+sx*42,y)],fill='#ffd394',width=2)
for b in [(56,18,199,52),(56,203,199,238),(18,56,52,199),(203,56,238,199)]:
    x,y,r,t=b; octfill(b,8,'#536b83'); octfill((x+2,y+2,r-2,t-2),6,'#080f1e')
octfill((53,53,202,202),19,'#ad744d'); octfill((55,55,200,200),18,'#f3c88a')
octfill((58,58,197,197),17,'#375572'); octfill((60,60,195,195),16,'#0a1426')
# subtle glass gradient, never a texture-baked label
for yy in range(61,195):
    for xx in range(61,195):
        if im.getpixel((xx,yy))[:3]==(10,20,38):
            v=int(9*(1-(yy-61)/134)); d.point((xx,yy),fill=(10+v,20+v,38+v*2))
d.line([(76,112),(180,112)],fill='#30465e'); d.line([(76,133),(180,133)],fill='#30465e')
d.line([(76,62),(179,62)],fill='#7592a9'); d.line([(76,193),(179,193)],fill='#19344c')
lights=Image.new('RGBA',im.size); ld=ImageDraw.Draw(lights)
for x,y,sx,sy in [(38,38,1,1),(217,38,-1,1),(38,217,1,-1),(217,217,-1,-1)]:
    ld.line([(x,y),(x+sx*9,y+sy*9)],fill='#1af7ec',width=5)
ld.line([(87,245),(169,245)],fill='#16edec',width=4)
im=Image.alpha_composite(im,lights.filter(ImageFilter.GaussianBlur(3))); im=Image.alpha_composite(im,lights); d=ImageDraw.Draw(im)
for x,y,sx,sy in [(38,38,1,1),(217,38,-1,1),(38,217,1,-1),(217,217,-1,-1)]: d.line([(x,y),(x+sx*9,y+sy*9)],fill='#c7ffff',width=2)
d.line([(94,245),(162,245)],fill='#baffff',width=1)
im.save(OUT/'compass_pixel.png')
