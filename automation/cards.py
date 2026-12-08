import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

FD = "/usr/share/fonts/truetype/noto/NotoSansDevanagari-Bold.ttf"
FL = "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf"

def make_card(stat, headline, dur, out_mp4):
    im = Image.new("RGB", (1920, 1080), (12, 15, 22))
    d = ImageDraw.Draw(im)
    d.rectangle([140, 210, 156, 870], fill=(255, 208, 0))
    s_txt = (stat or "मुख्य आँकड़ा")[:22]
    fs = ImageFont.truetype(FL if s_txt.isascii() else FD, 126)
    fh = ImageFont.truetype(FD, 66)
    tw = d.textlength(s_txt, font=fs)
    d.rounded_rectangle([200, 255, min(1780, 250 + tw), 445], radius=16, fill=(255, 208, 0))
    d.text((225, 275), s_txt, font=fs, fill=(12, 14, 18))
    words, lines, cur = (headline or "").split(), [], ""
    for w in words:
        cand = f"{cur} {w}".strip()
        if d.textlength(cand, font=fh) <= 1520:
            cur = cand
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    for idx, ln in enumerate(lines[:3]):
        d.text((210, 515 + idx * 105), ln, font=fh, fill=(242, 244, 248))
    png = Path(out_mp4).with_suffix(".png")
    im.save(str(png))
    vf = f"scale=2048:1152,crop=1920:1080:x='min(128,t*128/{max(1.0,dur):.2f})':y=36,fps=30"
    subprocess.run([
        "ffmpeg", "-y", "-loop", "1", "-i", str(png), "-vf", vf, "-t", f"{dur:.2f}", "-an",
        "-c:v", "libx264", "-preset", "fast", "-crf", "18", "-pix_fmt", "yuv420p", str(out_mp4),
    ], check=True)
