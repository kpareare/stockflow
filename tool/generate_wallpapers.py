from PIL import Image, ImageDraw
from pathlib import Path
import math

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "wallpapers"
W, H, FRAMES = 480, 854, 24

SCENES = {
    "ringkasan": ((255, 211, 231), (255, 244, 249), "garden"),
    "produk": ((207, 232, 226), (247, 244, 226), "shop"),
    "transaksi": ((255, 218, 229), (255, 240, 218), "sakura"),
    "keuangan": ((220, 207, 244), (255, 224, 202), "sunset"),
}

def gradient(top, bottom):
    im = Image.new("RGB", (W, H))
    px = im.load()
    for y in range(H):
        t = y / (H - 1)
        c = tuple(round(top[i] * (1-t) + bottom[i] * t) for i in range(3))
        for x in range(W):
            px[x, y] = c
    return im.convert("RGBA")

def blossom(d, x, y, s=1, fill=(255, 145, 190, 160)):
    for k in range(5):
        a = math.tau*k/5
        cx, cy = x+math.cos(a)*8*s, y+math.sin(a)*8*s
        d.ellipse((cx-7*s,cy-5*s,cx+7*s,cy+5*s), fill=fill)
    d.ellipse((x-3*s,y-3*s,x+3*s,y+3*s), fill=(255,220,130,220))

def draw_character(im, frame):
    d = ImageDraw.Draw(im, "RGBA")
    bob = math.sin(frame*math.tau/FRAMES)*8
    sway = math.sin(frame*math.tau/FRAMES)*4
    cx, cy = 354+sway, 570+bob
    # soft character shadow
    d.ellipse((cx-92,cy+190,cx+92,cy+215), fill=(120,80,110,35))
    # hair behind body
    d.ellipse((cx-77,cy-155,cx+77,cy+38), fill=(75,61,67,255))
    d.polygon([(cx-70,cy-65),(cx-92,cy+185),(cx-42,cy+165),(cx-25,cy-80)], fill=(83,70,76,255))
    d.polygon([(cx+70,cy-65),(cx+92,cy+185),(cx+42,cy+165),(cx+25,cy-80)], fill=(83,70,76,255))
    # dress and collar
    d.polygon([(cx-42,cy+35),(cx+42,cy+35),(cx+75,cy+195),(cx-75,cy+195)], fill=(247,222,231,255))
    d.polygon([(cx-35,cy+45),(cx+35,cy+45),(cx+22,cy+85),(cx-22,cy+85)], fill=(255,255,255,255))
    d.polygon([(cx-24,cy+84),(cx+24,cy+84),(cx+35,cy+103),(cx-35,cy+103)], fill=(185,77,130,255))
    # arms
    d.ellipse((cx-68,cy+72,cx-43,cy+132), fill=(255,220,204,255))
    d.ellipse((cx+43,cy+72,cx+68,cy+132), fill=(255,220,204,255))
    # face
    d.ellipse((cx-61,cy-139,cx+61,cy+16), fill=(255,226,211,255), outline=(75,61,67,255), width=3)
    # hair cap and bangs
    d.pieslice((cx-68,cy-166,cx+68,cy-10), 180, 360, fill=(77,63,70,255))
    d.polygon([(cx-62,cy-102),(cx-44,cy-147),(cx-18,cy-110),(cx+4,cy-151),(cx+28,cy-111),(cx+58,cy-145),(cx+62,cy-75)], fill=(77,63,70,255))
    # eyes, blush, smile
    for ex in (-27,27):
        d.ellipse((cx+ex-7,cy-67,cx+ex+7,cy-39), fill=(65,49,63,255))
        d.ellipse((cx+ex-3,cy-63,cx+ex+2,cy-54), fill=(255,255,255,255))
    d.ellipse((cx-48,cy-31,cx-25,cy-18), fill=(255,150,165,105))
    d.ellipse((cx+25,cy-31,cx+48,cy-18), fill=(255,150,165,105))
    d.arc((cx-19,cy-32,cx+19,cy-2), 10, 170, fill=(190,83,105,255), width=4)
    # sakura hair clip
    blossom(d,cx+42,cy-127,.8,(255,174,205,255))
    # small hair highlights
    d.arc((cx-53,cy-142,cx-10,cy-72),190,270,fill=(180,151,164,200),width=3)

def draw_scene(d, scene):
    if scene in ("garden","sakura"):
        d.ellipse((-170,410,350,1040), fill=(255,255,255,65))
        d.ellipse((210,450,720,1050), fill=(255,255,255,72))
        for x,y,r in [(-10,235,105),(65,180,90),(390,205,110),(470,280,95)]:
            d.ellipse((x-r,y-r,x+r,y+r), fill=(255,153,192,72))
        for x,y in [(40,300),(105,385),(360,340),(430,455),(210,235)]:
            blossom(d,x,y,1.2)
    elif scene=="shop":
        d.rectangle((0,480,W,H), fill=(255,255,255,48))
        for y in (300,440,580):
            d.rounded_rectangle((28,y,452,y+10),radius=5,fill=(92,143,128,125))
            for x in (48,145,242,339):
                d.rounded_rectangle((x,y-80,x+65,y),radius=12,fill=(255,255,255,105),outline=(92,143,128,110),width=3)
        for x in (75,285,410): blossom(d,x,200,.85)
    else:
        d.ellipse((280,90,470,280), fill=(255,224,157,115))
        d.ellipse((-110,450,610,1060), fill=(255,255,255,58))

OUT.mkdir(parents=True, exist_ok=True)
for name,(top,bottom,scene) in SCENES.items():
    frames=[]
    for i in range(FRAMES):
        im=gradient(top,bottom)
        d=ImageDraw.Draw(im,"RGBA")
        draw_scene(d,scene)
        for k in range(26):
            x=(k*97+i*(2+k%4))%W
            y=(k*67+i*(3+k%3))%H
            blossom(d,x,y,.35,(255,119,174,125))
        draw_character(im,i)
        frames.append(im.convert("RGB").quantize(colors=128,method=Image.Quantize.MEDIANCUT))
    path=OUT/f"{name}.gif"
    frames[0].save(path,save_all=True,append_images=frames[1:],duration=110,loop=0,disposal=2,optimize=True)
    print(f"Generated {path} ({path.stat().st_size} bytes)")
