# White art, tinted in game. Shadow and core are separate so shadows can sit on a lower layer.
# Run: uv run --no-project --with pillow --with numpy python make_art.py ./
from PIL import Image
import numpy as np, sys
D=sys.argv[1]; fall=[167,130,93,62,37,19]
def rows(on,period,W=64,H=20):
    yy,xx=np.mgrid[0:H,0:W*3]; core=(yy>=8)&(yy<12)&((xx%(period*2))<on*2); pts=np.argwhere(core)
    c=np.zeros((H,W,4),np.uint8); s=np.zeros((H,W,4),np.uint8); c[...,:3]=255; c[...,3]=core[:,W:2*W]*255
    for y in range(H):
        for x in range(W,2*W):
            d=np.sqrt(((pts[:,0]-y)**2+(pts[:,1]-x)**2).min()); s[y,x-W,3]=190 if d==0 else int(np.interp(d,range(1,8),fall+[0])) if d<7 else 0
    return c,s
sheet=np.zeros((128,64,4),np.uint8)
for i,(on,p) in enumerate(((16,16),(10,16),(3,8))):
    c,s=rows(on,p); sheet[i*21:i*21+20]=c; sheet[64+i*21:64+i*21+20]=s
Image.fromarray(sheet,"RGBA").save(D+"chain-lines.png")
n=128; yy,xx=np.mgrid[0:n,0:n]; t=(yy-24)/(n-44); tri=(t>=0)&(t<=1)&(abs(xx-63.5)<=(1-t)*44)
m=np.asarray(Image.fromarray((tri*255).astype("uint8")).resize((32,32),Image.LANCZOS)).astype(float); pts=np.argwhere(m>127)
c=np.full((32,32,4),255,np.uint8); c[...,3]=m; s=np.zeros((32,32,4),np.uint8)
for y in range(32):
    for x in range(32):
        d=np.sqrt(((pts[:,0]-y)**2+(pts[:,1]-x)**2).min()); s[y,x,3]=190 if d==0 else int(np.interp(d,range(1,8),fall+[0])) if d<7 else 0
Image.fromarray(np.vstack([c,s]),"RGBA").save(D+"chain-head.png")
# Highlight: 64x64, sliced at 24. The box edge is 16 in from the border. Fades out over 16 texels outside, 10 inside.
yy,xx=np.mgrid[0:64,0:64]+.5; q=np.maximum(np.abs(np.stack([xx,yy])-32)-16,0); out=np.sqrt((q**2).sum(0)); ins=np.minimum(16-np.abs(xx-32),16-np.abs(yy-32))
a=np.where(out>0,np.clip(1-out/16,0,1)**2.2,np.clip(1-ins/10,0,1)**1.6*.55); g=np.full((64,64,4),255,np.uint8); g[...,3]=(a*255).astype(int); Image.fromarray(g,"RGBA").save(D+"chain-glow.png")
# Four corners, "show everything". In the gold of Blizzard's common-icon-zoomin, with the same kind of shadow.
from PIL import ImageDraw, ImageFilter
k=8; big=Image.new("L",(64*k,64*k)); draw=ImageDraw.Draw(big); near,far,arm,wide=8*k,56*k-1,17*k,8*k
for x in (0,1):
    for y in (0,1):
        cx,cy=(far if x else near),(far if y else near); sx,sy=(-1 if x else 1),(-1 if y else 1)
        for w,h in ((arm,wide),(wide,arm)): draw.rounded_rectangle([min(cx,cx+sx*w),min(cy,cy+sy*h),max(cx,cx+sx*w),max(cy,cy+sy*h)],radius=1.5*k,fill=255)
m=big.resize((64,64),Image.LANCZOS); t=(np.mgrid[0:64,0:64][0]/63)[...,None]; gold=np.zeros((64,64,4),np.uint8); gold[...,:3]=np.array([255,217,0])*(1-t)+np.array([222,166,0])*t; gold[...,3]=np.asarray(m)
shadow=np.zeros((64,64,4),np.uint8); shadow[2:,2:,3]=np.asarray(m.filter(ImageFilter.GaussianBlur(1.5)))[:-2,:-2]*.8
Image.alpha_composite(Image.fromarray(shadow,"RGBA"),Image.fromarray(gold,"RGBA")).save(D+"chain-fit.png")
