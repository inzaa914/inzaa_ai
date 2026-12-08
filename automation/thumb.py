import os, random, subprocess
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

F = "/usr/share/fonts/truetype/noto/NotoSansDevanagari-Bold.ttf"

def _fit(im):
    s = max(1080 / im.width, 1920 / im.height)
    im = im.resize((int(im.width * s), int(im.height * s)), Image.LANCZOS)
    x, y = (im.width - 1080) // 2, (im.height - 1920) // 2
    return im.crop((x, y, x + 1080, y + 1920))

def _glow(xy, r, col):
    g = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0))
    ImageDraw.Draw(g).ellipse([xy[0]-r, xy[1]-r, xy[0]+r, xy[1]+r], fill=col)
    return g.filter(ImageFilter.GaussianBlur(r // 2))

def _rip(d, x0, y0, x1, y1, rng):
    pts = [(x, y0 + rng.randint(-9, 9)) for x in range(x0, x1, 18)]
    pts += [(x1 + rng.randint(-9, 9), y) for y in range(y0, y1, 18)]
    pts += [(x, y1 + rng.randint(-9, 9)) for x in range(x1, x0, -18)]
    pts += [(x0 + rng.randint(-9, 9), y) for y in range(y1, y0, -18)]
    d.polygon(pts, fill=(10, 10, 12, 244), outline=(240, 240, 240, 235))
def make_thumb(clip_path, text, out_jpg):
    png = str(out_jpg) + ".png"
    subprocess.run(["ffmpeg", "-y", "-ss", "1.0", "-i", str(clip_path), "-frames:v", "1", png], check=True)
    im = _fit(Image.open(png).convert("RGB")).filter(ImageFilter.UnsharpMask(2, 160, 3))
    os.remove(png)
    im = ImageEnhance.Color(ImageEnhance.Contrast(im).enhance(1.4)).enhance(1.22).convert("RGBA")
    ov = Image.new("RGBA", im.size, (0, 0, 0, 68))
    ov = Image.alpha_composite(ov, _glow((180, 960), 420, (255, 24, 24, 130)))
    ov = Image.alpha_composite(ov, _glow((910, 620), 440, (0, 185, 255, 130)))
    d, rng = ImageDraw.Draw(ov), random.Random(text)
    fq = ImageFont.truetype(F, 170)
    d.text((70, 560), "?", font=fq, fill=(240, 240, 240, 195))
    d.polygon([(925, 840), (825, 1030), (1025, 1030)], fill=(255, 22, 22, 225), outline=(255, 130, 130, 245))
    d.text((906, 872), "!", font=ImageFont.truetype(F, 122), fill=(15, 15, 15, 255))
    _rip(d, 55, 1230, 1025, 1485, rng)
    _rip(d, 45, 1495, 1035, 1765, rng)
    ws = (text or "असली सच").split()
    l1 = " ".join(ws[:-2]) if len(ws) > 2 else ws[0]
    rest = ws[-2:] if len(ws) > 2 else ws[1:]
    ft = ImageFont.truetype(F, 124)
    d.text((540, 1360), l1, font=ft, fill=(250, 250, 250, 255), anchor="mm")
    pre = (" ".join(rest[:-1]) + " ") if len(rest) > 1 else ""
    hot = rest[-1] if rest else ""
    w1, w2 = d.textlength(pre, font=ft), d.textlength(hot, font=ft)
    sx = 540 - (w1 + w2) / 2
    d.text((sx, 1625), pre, font=ft, fill=(250, 250, 250, 255), anchor="lm")
    d.text((sx + w1, 1625), hot, font=ft, fill=(255, 30, 30, 255), anchor="lm")
    d.line([(160, 1795), (560, 1765), (930, 1748)], fill=(255, 28, 28, 245), width=14)
    Image.alpha_composite(im, ov).convert("RGB").save(str(out_jpg), quality=94)
