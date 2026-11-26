from PIL import Image, ImageDraw
import math
from pathlib import Path

S = 3
W = H = 192
frames = []
for frame in range(8):
    im = Image.new("RGBA", (W*S, H*S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    bob = round(math.sin(frame * math.pi / 4) * 3 * S)
    blink = frame in (3, 7)

    def ellipse(box, fill, outline=None, width=1):
        box = tuple(round(v*S) for v in box)
        d.ellipse(box, fill=fill, outline=outline, width=width*S if outline else 1)
    def poly(points, fill, outline=None):
        pts = [(round(x*S), round(y*S)) for x,y in points]
        d.polygon(pts, fill=fill)
        if outline: d.line(pts+[pts[0]], fill=outline, width=2*S, joint="curve")

    # Floating sakura petals
    for k in range(3):
        x = 22 + k*72 + math.sin(frame*0.8+k)*5
        y = 30 + ((frame*5+k*31) % 110)
        ellipse((x,y,x+8,y+5), (255,155,195,210))
    # Hair back and long side locks
    ellipse((51,25+bob,141,121+bob), (177,75,126,255))
    poly([(59,70+bob),(48,142+bob),(65,157+bob),(82,92+bob)], (196,91,143,255))
    poly([(126,70+bob),(144,143+bob),(128,158+bob),(111,91+bob)], (196,91,143,255))
    # Kimono body
    poly([(66,119+bob),(126,119+bob),(148,184+bob),(44,184+bob)], (255,190,215,255))
    poly([(88,122+bob),(105,122+bob),(121,184+bob),(71,184+bob)], (255,244,248,255))
    poly([(79,139+bob),(113,139+bob),(119,151+bob),(73,151+bob)], (190,76,128,255))
    # Face
    ellipse((65,38+bob,127,111+bob), (255,224,211,255))
    # Fringe
    poly([(62,70+bob),(60,45+bob),(77,27+bob),(110,28+bob),(132,49+bob),(126,75+bob),(111,57+bob),(98,69+bob),(87,53+bob),(73,74+bob)], (191,76,131,255))
    # Ears
    ellipse((59,72+bob,70,88+bob),(255,213,204,255))
    ellipse((122,72+bob,133,88+bob),(255,213,204,255))
    # Eyes / blink
    for ex in (82,109):
        if blink:
            d.arc((round((ex-5)*S),round((76+bob)*S),round((ex+5)*S),round((85+bob)*S)),180,350,fill=(74,43,66,255),width=2*S)
        else:
            ellipse((ex-4,75+bob,ex+4,87+bob),(75,48,75,255))
            ellipse((ex-2,77+bob,ex,81+bob),(255,255,255,255))
    # Blush and smile
    ellipse((70,91+bob,81,96+bob),(248,147,165,150))
    ellipse((111,91+bob,122,96+bob),(248,147,165,150))
    d.arc((round(91*S),round((91+bob)*S),round(101*S),round((101+bob)*S)),15,165,fill=(168,79,103,255),width=2*S)
    # Sakura hair ornament
    cx, cy = 119*S, 43*S+bob*S
    for a in range(5):
        ang = a*2*math.pi/5
        px,py = cx+math.cos(ang)*7*S,cy+math.sin(ang)*7*S
        d.ellipse((px-4*S,py-4*S,px+4*S,py+4*S),fill=(255,226,239,255))
    d.ellipse((cx-3*S,cy-3*S,cx+3*S,cy+3*S),fill=(255,190,80,255))
    # hands
    ellipse((47,146+bob,64,163+bob),(255,224,211,255))
    ellipse((128,146+bob,145,163+bob),(255,224,211,255))
    im = im.resize((W,H), Image.Resampling.LANCZOS)
    frames.append(im)

Path("assets").mkdir(exist_ok=True)
frames[0].save("assets/sakura_mascot.gif", save_all=True, append_images=frames[1:],
               duration=130, loop=0, disposal=2, transparency=0, optimize=False)
print("Generated transparent 8-frame Sakura mascot GIF", Path("assets/sakura_mascot.gif").stat().st_size, "bytes")
