import os, random, subprocess
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

F = "/usr/share/fonts/truetype/noto/NotoSansDevanagari-Bold.ttf"

def _glow(w, h, xy, r, col):
    g = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(g).ellipse([xy[0]-r, xy[1]-r, xy[0]+r, xy[1]+r], fill=col)
    return g.filter(ImageFilter.GaussianBlur(r // 2))

def _rip(d, x0, y0, x1, y1, rng):
    pts = [(x, y0 + rng.randint(-9, 9)) for x in range(x0, x1, 18)]
    pts += [(x1 + rng.randint(-9, 9), y) for y in range(y0, y1, 18)]
    pts += [(x, y1 + rng.randint(-9, 9)) for x in range(x1, x0, -18)]
    pts += [(x0 + rng.randint(-9, 9), y) for y in range(y1, y0, -18)]
    d.polygon(pts, fill=(10, 10, 12, 242), outline=(235, 235, 235, 230))
def make_thumb(clip_path, text, out_jpg):
    png = str(out_jpg) + ".png"
    subprocess.run(["ffmpeg", "-y", "-ss", "0.5", "-i", clip_path, "-frames:v", "1", png], check=True)
    im = Image.open(png).convert("RGB").resize((1080, 1920))
    os.remove(png)
    im = ImageEnhance.Contrast(im).enhance(1.38)
    im = ImageEnhance.Color(im).enhance(1.22).convert("RGBA")
    ov = Image.new("RGBA", im.size, (0, 0, 0, 75))
    ov = Image.alpha_composite(ov, _glow(1080, 1920, (190, 980), 420, (255, 24, 24, 125)))
    ov = Image.alpha_composite(ov, _glow(1080, 1920, (910, 620), 440, (0, 185, 255, 125)))
    d, rng = ImageDraw.Draw(ov), random.Random(text)
    fq = ImageFont.truetype(F, 175)
    d.text((70, 590), "?", font=fq, fill=(235, 235, 235, 190))
    d.text((870, 670), "?", font=fq, fill=(235, 235, 235, 180))
    d.polygon([(925, 860), (820, 1055), (1030, 1055)], fill=(255, 22, 22, 220), outline=(255, 120, 120, 240))
    d.text((905, 895), "!", font=ImageFont.truetype(F, 125), fill=(15, 15, 15, 255))
    _rip(d, 55, 1230, 1025, 1485, rng)
    _rip(d, 45, 1495, 1035, 1765, rng)
    ws = (text or "असली सच").split()
    l1 = " ".join(ws[:-2]) if len(ws) > 2 else ws[0]
    rest = ws[-2:] if len(ws) > 2 else ws[1:]
    ft = ImageFont.truetype(F, 128)
    d.text((540, 1360), l1, font=ft, fill=(250, 250, 250, 255), anchor="mm")
    pre = (" ".join(rest[:-1]) + " ") if len(rest) > 1 else ""
    hot = rest[-1] if rest else ""
    w1, w2 = d.textlength(pre, font=ft), d.textlength(hot, font=ft)
    sx = 540 - (w1 + w2) / 2
    d.text((sx, 1625), pre, font=ft, fill=(250, 250, 250, 255), anchor="lm")
    d.text((sx + w1, 1625), hot, font=ft, fill=(255, 30, 30, 255), anchor="lm")
    d.line([(160, 1795), (560, 1765), (930, 1748)], fill=(255, 28, 28, 245), width=14)
    Image.alpha_composite(im, ov).convert("RGB").save(out_jpg, quality=90)
