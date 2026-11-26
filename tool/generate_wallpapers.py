from PIL import Image, ImageDraw
from pathlib import Path
import math

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"
# Use the transparent GIF generated in the immediately preceding workflow step.
# This avoids relying on optional WebP decoder support in the runner's Pillow build.
character_source = Image.open(ASSETS / "sakura_mascot.gif")
character_source.seek(0)
character = character_source.convert("RGBA")
W, H, FRAMES = 360, 640, 10

SCENES = {
    "ringkasan": ((255, 225, 238), (255, 246, 250), "garden"),
    "produk": ((224, 242, 236), (249, 247, 237), "shelves"),
    "transaksi": ((255, 225, 234), (255, 242, 222), "petals"),
    "keuangan": ((235, 224, 248), (255, 231, 214), "sunset"),
}

def gradient(top, bottom):
    im = Image.new("RGB", (W, H))
    px = im.load()
    for y in range(H):
        t = y / (H - 1)
        color = tuple(round(top[i] * (1 - t) + bottom[i] * t) for i in range(3))
        for x in range(W):
            px[x, y] = color
    return im.convert("RGBA")

def draw_scene(draw, scene):
    if scene == "garden":
        draw.arc((-110, 55, 255, 355), 190, 335, fill=(142, 91, 119, 75), width=5)
        for x, y in [(40, 155), (88, 220), (135, 285), (25, 355), (175, 120)]:
            for n in range(5):
                a = n * math.tau / 5
                cx, cy = x + math.cos(a) * 12, y + math.sin(a) * 12
                draw.ellipse((cx-9, cy-7, cx+9, cy+7), fill=(255, 147, 190, 105))
            draw.ellipse((x-4, y-4, x+4, y+4), fill=(255, 211, 130, 150))
    elif scene == "shelves":
        for y in (150, 270, 390):
            draw.rounded_rectangle((16, y, 344, y+8), radius=4, fill=(111, 161, 146, 90))
            for x in (34, 112, 190, 268):
                draw.rounded_rectangle((x, y-42, x+48, y), radius=8,
                    fill=(255, 255, 255, 92), outline=(120, 163, 149, 90), width=2)
    elif scene == "petals":
        for k in range(5):
            y = 100 + k * 95
            draw.arc((-130, y-45, 430, y+65), 190, 345, fill=(232, 126, 160, 75), width=3)
    else:
        for x, y, r in ((50, 180, 26), (115, 300, 18), (280, 140, 22), (320, 360, 30)):
            draw.ellipse((x-r, y-r, x+r, y+r), outline=(255, 188, 105, 115), width=4)
            draw.ellipse((x-r+7, y-r+7, x+r-7, y+r-7), outline=(255, 255, 255, 100), width=2)
        for x, y in ((55, 90), (290, 230), (90, 400), (320, 480)):
            draw.line((x-8, y, x+8, y), fill=(255, 255, 255, 170), width=2)
            draw.line((x, y-8, x, y+8), fill=(255, 255, 255, 170), width=2)

for name, (top, bottom, scene) in SCENES.items():
    frames = []
    for frame in range(FRAMES):
        im = gradient(top, bottom)
        draw = ImageDraw.Draw(im, "RGBA")
        for k in range(7):
            x, y = (k*71+25) % W, (k*113+40) % H
            draw.ellipse((x-35, y-35, x+35, y+35), fill=(255, 255, 255, 28))
        draw_scene(draw, scene)
        for k in range(16):
            x = (k*83 + frame*(2+k%3)) % W
            y = (k*59 + frame*7) % H
            draw.ellipse((x-4, y-7, x+4, y+7), fill=(255, 119, 174, 145))
        # One identical Sakura character is reused on all four menu wallpapers.
        scale = min(245 / character.width, 300 / character.height)
        size = (round(character.width*scale), round(character.height*scale))
        mascot = character.resize(size, Image.Resampling.LANCZOS)
        bob = round(math.sin(frame * math.tau / FRAMES) * 4)
        im.alpha_composite(mascot, (W-mascot.width-12, H-mascot.height-10+bob))
        frames.append(im.convert("RGB").quantize(colors=128, method=Image.Quantize.MEDIANCUT))
    output = ASSETS / "wallpapers" / f"{name}.gif"
    output.parent.mkdir(parents=True, exist_ok=True)
    frames[0].save(output, save_all=True, append_images=frames[1:],
                   duration=130, loop=0, disposal=2, optimize=True)
    print(f"Generated {output} ({output.stat().st_size} bytes)")
