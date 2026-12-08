import io, os, random, subprocess, urllib.parse, requests
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

F = "/usr/share/fonts/truetype/noto/NotoSansDevanagari-Bold.ttf"

def _ai_bg(text):
    q = urllib.parse.quote(f"dramatic dark psychology poster, {text}, moody lighting, no text")
    pk = os.getenv("POLLINATIONS_KEY", "").strip()
    tries = [(f"https://image.pollinations.ai/prompt/{q}?width=1080&height=1920&nologo=true", {})]
    if pk:
        tries.insert(0, (f"https://gen.pollinations.ai/image/{q}?width=1080&height=1920", {"Authorization": f"Bearer {pk}"}))
    for u, h in tries:
        try:
            r = requests.get(u, headers=h, timeout=30)
            if r.status_code == 200 and r.headers.get("content-type", "").startswith("image/"):
                return Image.open(io.BytesIO(r.content)).convert("RGB")
        except Exception:
            pass
    return None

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
    d.polygon(pts, fill=(10, 10, 12, 242), outline=(235, 235, 235, 230))

def make_thumb(clip_path, text, out_jpg):
    im = _ai_bg(text)
    if im is None:
        png = str(out_jpg) + ".png"
        subprocess.run(["ffmpeg", "-y", "-ss", "0.5", "-i", str(clip_path), "-frames:v", "1", png], check=True)
        im = Image.open(png).convert("RGB")
        os.remove(png)
    im = ImageEnhance.Color(ImageEnhance.Contrast(_fit(im)).enhance(1.35)).enhance(1.2).convert("RGBA")
    ov = Image.new("RGBA", im.size, (0, 0, 0, 72))
    ov = Image.alpha_composite(ov, _glow((190, 980), 420, (255, 24, 24, 125)))
    ov = Image.alpha_composite(ov, _glow((910, 620), 440, (0, 185, 255, 125)))
    d, rng = ImageDraw.Draw(ov), random.Random(text)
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
    Image.alpha_composite(im, ov).convert("RGB").save(str(out_jpg), quality=92)
