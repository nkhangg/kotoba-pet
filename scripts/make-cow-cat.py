import sys
from PIL import Image
src=Image.open(sys.argv[1]).convert('RGBA'); out_path=sys.argv[2]; prev_path=sys.argv[3]
W,H=src.size; F=64
base,shade,hi=(189,181,200,255),(147,139,158,255),(225,222,231,255)
white={base:(232,230,234,255), shade:(182,178,188,255), hi:(250,249,251,255)}
black={base:(52,46,52,255), shade:(32,28,34,255), hi:(84,76,82,255)}
LEFT={4,11,21,25,27,39,44,48,50,52,54,58,60,63}
# spots in normalised body box (u: 0 = back/tail side .. 1 = head side, v: 0 top .. 1 bottom)
# spots as pixel offsets from the fur centroid (dx toward the head), radii in pixels
spots=[(-3,-3,7,4.5),(-13,1,4,3.5),(7,3,3,2.5),(13,-9,3,2.5)]
px=src.load(); out=src.copy(); po=out.load()
for r in range(H//F):
    for c in range(W//F):
        x0,y0=c*F,r*F
        pts=[(x,y) for y in range(y0,y0+F) for x in range(x0,x0+F) if px[x,y][3]]
        if not pts: continue
        fur=[(x,y) for x,y in pts if px[x,y] in white]
        if not fur: continue
        cx=sum(p[0] for p in fur)/len(fur); cy=sum(p[1] for p in fur)/len(fur)
        d=-1 if r in LEFT else 1
        for x,y in fur:
            col=px[x,y]
            dx=(x-cx)*d; dy=y-cy
            spot=any(((dx-ox)/rx)**2+((dy-oy)/ry)**2<=1 for ox,oy,rx,ry in spots)
            po[x,y]=(black if spot else white)[col]
out.save(out_path)
# preview
cats=[Image.open(f'Resources/Cats/cat-{n}.png').convert('RGBA') for n in ('white','black')]+[out]
rows=[(5,0),(5,2),(4,0),(22,0),(21,0),(45,0),(10,2),(64,3)]
cw,ch=56,48
pv=Image.new('RGBA',(len(rows)*cw*3,len(cats)*ch*3),(36,40,48,255))
for ci,cimg in enumerate(cats):
    for ri,(r,f) in enumerate(rows):
        cell=cimg.crop((f*64+4,r*64+48-ch,f*64+4+cw,r*64+48)).resize((cw*3,ch*3),Image.NEAREST)
        pv.alpha_composite(cell,(ri*cw*3,ci*ch*3))
pv.save(prev_path)
