"""Rebuild Ginkgo backs, keeping relief inside the original green face."""
from pathlib import Path
from PIL import Image
P = Path(__file__).resolve().parents[1] / 'assets/tiles'
master = Image.open(P/'hd/jade_ginkgo_master.png').convert('RGBA')
GREEN = {(30,163,119),(23,143,104),(15,105,77),(56,212,156),(12,82,60),(30,155,113),(19,110,82),(28,140,104)}
for sub in ('hd','hand','table'):
    path = P/sub
    original = Image.open(path/'back.png').convert('RGBA')
    im = original.copy()
    w,h = im.size
    # The 3D back face has its own texture. Leave clearance for its bevel.
    # The 2D sprites include the ivory cap, so inset below it.
    x0,y0,x1,y1 = {'hd':(48,63,w-48,h-63), 'hand':(4,8,w-4,h-4), 'table':(3,6,w-3,h-3)}[sub]
    bw,bh = x1-x0,y1-y0
    scale = min(bw/master.width,bh/master.height)
    nw,nh = round(master.width*scale),round(master.height*scale)
    inset = master.resize((nw,nh),Image.Resampling.NEAREST if sub=='hd' else Image.Resampling.LANCZOS)
    ox,oy = x0+(bw-nw)//2,y0+(bh-nh)//2
    for y in range(nh):
        for x in range(nw):
            pos=(ox+x,oy+y)
            if original.getpixel(pos)[:3] in GREEN and original.getpixel(pos)[3]==255:
                im.putpixel(pos,inset.getpixel((x,y)))
    # Assert that ivory, outlines and transparency have not changed.
    assert all(a==b for a,b in zip(original.getdata(),im.getdata()) if a[:3] not in GREEN or a[3]!=255)
    im.save(path/'back_jade_ginkgo.png')
