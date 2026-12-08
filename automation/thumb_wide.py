import io, os, random, subprocess, requests
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont
from media_wide import _wiki_page_img, _commons_img, UA

F = "/usr/share/fonts/truetype/noto/NotoSansDevanagari-Bold.ttf"

def _face_fit(im, w, h):
    s = max(w / im.width, h / im.height)
    im = im.resize((int(im.width * s), int(im.height * s)), Image.LANCZOS)
    x, y = (im.width - w) // 2, int((im.height - h) * 0.14)
    return im.crop((x, y, x + w, y + h))

def _rip(d, x0, y0, x1, y1, rng):
    pts = [(x, y0 + rng.randint(-6, 6)) for x in range(x0, x1, 16)]
    pts += [(x1 + rng.randint(-6, 6), y) for y in range(y0, y1, 16)]
    pts += [(x, y1 + rng.randint(-6, 6)) for x in range(x1, x0, -16)]
    pts += [(x0 + rng.randint(-6, 6), y) for y in range(y1, y0, -16)]
    d.polygon(pts, fill=(10, 10, 12, 238), outline=(240, 240, 240, 235))
def make_wide_thumb(clip_path, text, out_jpg, subject=""):
    im = None
    for fn in (_wiki_page_img, _commons_img):
        if subject and im is None:
            try:
                _, u = fn(subject, set(), 700)
                if u:
                    im = Image.open(io.BytesIO(requests.get(u, headers=UA, timeout=25).content)).convert("RGB")
            except Exception:
                im = None
    if im is None:
        png = str(out_jpg) + ".png"
        subprocess.run(["ffmpeg", "-y", "-ss", "1.0", "-i", str(clip_path), "-frames:v", "1", png], check=True)
        im = Image.open(png).convert("RGB")
        os.remove(png)
    sharp = ImageEnhance.Contrast(_face_fit(im, 1280, 720).filter(ImageFilter.UnsharpMask(2, 160, 3))).enhance(1.25)
    blur = ImageEnhance.Brightness(sharp.filter(ImageFilter.GaussianBlur(22)),).enhance(0.62)
    mask = Image.new("L", (1280, 720), 0)
    md = ImageDraw.Draw(mask)
    for x in range(480, 740):
        md.line([(x, 0), (x, 720)], fill=int(255 * (x - 480) / 260))
    md.rectangle([740, 0, 1280, 720], fill=255)
    base = Image.composite(blur, sharp, mask).convert("RGBA")
    ov = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    d, rng = ImageDraw.Draw(ov), random.Random(text)
    _rip(d, 610, 180, 1245, 345, rng)
    _rip(d, 595, 358, 1250, 525, rng)
    ws = (text or "असली सच").split()[:3]
    l1 = " ".join(ws[:-2]) if len(ws) > 2 else ws[0]
    rest = ws[-2:] if len(ws) > 2 else ws[1:]
    ft = ImageFont.truetype(F, 74)
    d.text((925, 262), l1, font=ft, fill=(250, 250, 250, 255), anchor="mm")
    pre = (" ".join(rest[:-1]) + " ") if len(rest) > 1 else ""
    hot = rest[-1] if rest else ""
    w1, w2 = d.textlength(pre, font=ft), d.textlength(hot, font=ft)
    sx = 922 - (w1 + w2) / 2
    d.text((sx, 442), pre, font=ft, fill=(250, 250, 250, 255), anchor="lm")
    d.text((sx + w1, 442), hot, font=ft, fill=(255, 30, 30, 255), anchor="lm")
    d.line([(635, 552), (945, 540), (1225, 532)], fill=(255, 28, 28, 245), width=10)
    Image.alpha_composite(base, ov).convert("RGB").save(str(out_jpg), quality=94)
