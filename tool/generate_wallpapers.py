from PIL import Image, ImageDraw
from pathlib import Path
import math

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"

def load_mascot_frames():
    # The committed GIF can be truncated/corrupt. Decode every frame eagerly;
    # if decoding fails, fall back to the still character artwork and animate
    # it with a gentle floating motion in the generated wallpaper.
    gif_path = ASSETS / "sakura_mascot.gif"
    try:
        frames = []
        with Image.open(gif_path) as source:
            for index in range(getattr(source, "n_frames", 1)):
                source.seek(index)
                frames.append(source.convert("RGBA").copy())
        if frames:
            print(f"Loaded animated mascot GIF: {len(frames)} frames")
            return frames
    except (OSError, ValueError) as error:
        print(f"GIF decode failed ({error}); using still character fallback")

    fallback = ASSETS / "sakura_character.webp"
    try:
        with Image.open(fallback) as source:
            frame = source.convert("RGBA").copy()
        print(f"Loaded fallback character image: {fallback}")
        return [frame]
    except (OSError, ValueError) as error:
        raise SystemExit(f"Cannot decode mascot GIF or fallback WebP: {error}")

source_frames = load_mascot_frames()

W, H, FRAMES = 480, 854, 24
SCENES = {
    "ringkasan": ((255, 211, 231), (255, 244, 249), "garden"),
    "produk": ((207, 232, 226), (247, 244, 226), "shop"),
    "transaksi": ((255, 218, 229), (255, 240, 218), "sakura"),
    "keuangan": ((220, 207, 244), (255, 224, 202), "sunset"),
}

def gradient(top, bottom):
    im = Image.new("RGBA", (W, H))
    px = im.load()
    for y in range(H):
        t = y / (H - 1)
        color = tuple(round(top[i] * (1 - t) + bottom[i] * t) for i in range(3)) + (255,)
        for x in range(W):
            px[x, y] = color
    return im

def blossom(draw, x, y, scale=1.0, alpha=130):
    for n in range(5):
        a = n * math.tau / 5
        cx, cy = x + math.cos(a) * 10 * scale, y + math.sin(a) * 10 * scale
        r = 7 * scale
        draw.ellipse((cx-r, cy-r*0.7, cx+r, cy+r*0.7), fill=(255, 139, 183, alpha))
    r = 3 * scale
    draw.ellipse((x-r, y-r, x+r, y+r), fill=(255, 220, 144, alpha))

def draw_scene(draw, scene):
    if scene in ("garden", "sakura"):
        draw.ellipse((-170, 410, 350, 1040), fill=(255, 255, 255, 65))
        draw.ellipse((210, 450, 720, 1050), fill=(255, 255, 255, 72))
        draw.line((0, 565, 480, 565), fill=(153, 116, 143, 85), width=4)
        for x, y, r in [(-10, 235, 105), (65, 180, 90), (390, 205, 110), (470, 280, 95)]:
            draw.ellipse((x-r, y-r, x+r, y+r), fill=(255, 153, 192, 72))
        for x, y in [(40, 300), (105, 385), (360, 340), (430, 455), (210, 235)]:
            blossom(draw, x, y, 1.2, 120)
        draw.arc((-120, 470, 310, 800), 190, 345, fill=(132, 169, 148, 90), width=8)
        draw.arc((180, 440, 620, 800), 195, 350, fill=(132, 169, 148, 85), width=8)
    elif scene == "shop":
        draw.rectangle((0, 480, W, H), fill=(255, 255, 255, 48))
        for y in (300, 440, 580):
            draw.rounded_rectangle((28, y, 452, y+10), radius=5, fill=(92, 143, 128, 125))
            for x in (48, 145, 242, 339):
                draw.rounded_rectangle((x, y-80, x+65, y), radius=12,
                    fill=(255, 255, 255, 105), outline=(92, 143, 128, 110), width=3)
                draw.line((x+12, y-60, x+52, y-60), fill=(226, 160, 180, 120), width=4)
        for x in (75, 285, 410):
            blossom(draw, x, 180 + (x % 70), .85, 90)
    else:
        draw.ellipse((280, 90, 470, 280), fill=(255, 224, 157, 115))
        draw.ellipse((-110, 450, 610, 1060), fill=(255, 255, 255, 58))
        for x, y, r in ((55, 180, 24), (130, 330, 18), (390, 370, 28), (300, 520, 16)):
            draw.ellipse((x-r, y-r, x+r, y+r), outline=(255, 255, 255, 155), width=4)
        for x, y in ((55, 90), (290, 230), (90, 400), (420, 510)):
            draw.line((x-9, y, x+9, y), fill=(255, 255, 255, 190), width=3)
            draw.line((x, y-9, x, y+9), fill=(255, 255, 255, 190), width=3)

for name, (top, bottom, scene) in SCENES.items():
    frames = []
    for frame_index in range(FRAMES):
        im = gradient(top, bottom)
        draw = ImageDraw.Draw(im, "RGBA")
        draw_scene(draw, scene)
        for k in range(24):
            x = (k * 97 + frame_index * (2 + k % 4)) % W
            y = (k * 67 + frame_index * (3 + k % 3)) % H
            draw.ellipse((x-5, y-8, x+5, y+8), fill=(255, 119, 174, 150))
        mascot = source_frames[frame_index % len(source_frames)]
        scale = min(250 / mascot.width, 315 / mascot.height)
        size = (max(1, round(mascot.width * scale)), max(1, round(mascot.height * scale)))
        mascot = mascot.resize(size, Image.Resampling.LANCZOS)
        bob = round(math.sin(frame_index * math.tau / FRAMES) * 9)
        im.alpha_composite(mascot, (W - mascot.width - 18, H - mascot.height - 18 + bob))
        frames.append(im.convert("RGB").quantize(colors=128, method=Image.Quantize.MEDIANCUT))
    output = ASSETS / "wallpapers" / f"{name}.gif"
    output.parent.mkdir(parents=True, exist_ok=True)
    frames[0].save(output, save_all=True, append_images=frames[1:],
                   duration=110, loop=0, disposal=2, optimize=True)
    print(f"Generated {output} ({output.stat().st_size} bytes)")
