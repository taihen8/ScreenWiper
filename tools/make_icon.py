import sys
from PIL import Image, ImageDraw, ImageFilter
import math
S=1024
def lerp(a,b,t): return tuple(int(a[i]+(b[i]-a[i])*t) for i in range(3))
# background gradient (top-left mint -> bottom-right teal)
c1=(76,224,182); c2=(22,150,146)
grad=Image.new('RGB',(S,S))
px=grad.load()
for y in range(S):
    for x in range(S):
        t=(x+y)/(2*S)
        px[x,y]=lerp(c1,c2,t)
# squircle mask (macOS: 824 body in 1024 canvas)
pad=100; body=S-2*pad
mask=Image.new('L',(S*2,S*2),0)
d=ImageDraw.Draw(mask)
d.rounded_rectangle([pad*2,pad*2,(S-pad)*2,(S-pad)*2],radius=int(body*0.225*2),fill=255)
mask=mask.resize((S,S),Image.LANCZOS)
out=Image.new('RGBA',(S,S),(0,0,0,0))
# shadow
sh=Image.new('RGBA',(S,S),(0,0,0,0))
shm=mask.copy().filter(ImageFilter.GaussianBlur(18))
sh.putalpha(shm.point(lambda v:int(v*0.30)))
out.alpha_composite(sh,(0,12))
g=grad.convert('RGBA'); g.putalpha(mask)
out.alpha_composite(g)
# soft top highlight
hl=Image.new('RGBA',(S,S),(255,255,255,0))
hd=ImageDraw.Draw(hl)
hd.ellipse([pad-200,pad-520,S-pad+200,S*0.52],fill=(255,255,255,34))
hl=hl.filter(ImageFilter.GaussianBlur(40))
hl.putalpha(Image.composite(hl.getchannel('A'),Image.new('L',(S,S),0),mask))
out.alpha_composite(hl)
# draw at 2x for AA
L=Image.new('RGBA',(S*2,S*2),(0,0,0,0))
ld=ImageDraw.Draw(L)
k=2
# screen
x0,y0,x1,y1=262,300,762,640
ld.rounded_rectangle([x0*k,y0*k,x1*k,y1*k],radius=56*k,fill=(255,255,255,46),outline=(255,255,255,255),width=30*k)
# stand
ld.rounded_rectangle([452*k,652*k,572*k,692*k],radius=16*k,fill=(255,255,255,235))
ld.rounded_rectangle([392*k,698*k,632*k,728*k],radius=15*k,fill=(255,255,255,235))
# wipe arc, clipped to the screen interior
A=Image.new('RGBA',(S*2,S*2),(0,0,0,0))
ad=ImageDraw.Draw(A)
cx,cy,r=512,820,400
ad.arc([(cx-r)*k,(cy-r)*k,(cx+r)*k,(cy+r)*k],start=200,end=340,fill=(255,255,255,255),width=34*k)
for i,a in enumerate([140,80]):
    rr=r-52*(i+1)
    ad.arc([(cx-rr)*k,(cy-rr)*k,(cx+rr)*k,(cy+rr)*k],start=205+i*8,end=335-i*8,fill=(255,255,255,a),width=(18-5*i)*k)
clip=Image.new('L',(S*2,S*2),0)
ImageDraw.Draw(clip).rounded_rectangle([(x0+15)*k,(y0+15)*k,(x1-15)*k,(y1-15)*k],radius=42*k,fill=255)
A.putalpha(Image.composite(A.getchannel('A'),Image.new('L',(S*2,S*2),0),clip))
L.alpha_composite(A)
# sparkle (4-point star)
def star(cx,cy,R,rr,fill):
    pts=[]
    for i in range(8):
        ang=math.pi/2*i/2 - math.pi/2
        rad=R if i%2==0 else rr
        pts.append(((cx+rad*math.cos(ang))*k,(cy+rad*math.sin(ang))*k))
    ld.polygon(pts,fill=fill)
star(690,268,74,18,(255,255,255,255))
star(770,360,30,8,(255,255,255,220))
L=L.resize((S,S),Image.LANCZOS)
out.alpha_composite(L)
out.save(sys.argv[1])
sizes=[16,32,64,128,256,512,1024]
out.save(sys.argv[2],sizes=[(s,s) for s in sizes])
