import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

F = "/usr/share/fonts/truetype/noto/NotoSansDevanagari-Bold.ttf"

def make_card(stat, headline, dur, out_mp4):
    im = Image.new("RGB", (1920, 1080), (12, 15, 22))
    d = ImageDraw.Draw(im)
    d.rectangle([140, 210, 156, 870], fill=(255, 208, 0))
    fs = ImageFont.truetype(F, 132)
    fh = ImageFont.truetype(F, 68)
    s_txt = (stat or "असली डेटा")[:22]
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
    fr = max(60, int(dur * 30))
    vf = f"scale=2060:1159,zoompan=z='min(zoom+0.0004,1.06)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d={fr}:s=1920x1080:fps=30"
    subprocess.run([
        "ffmpeg", "-y", "-i", str(png), "-vf", vf, "-t", f"{dur:.2f}", "-an",
        "-c:v", "libx264", "-preset", "fast", "-crf", "18", "-pix_fmt", "yuv420p", str(out_mp4),
    ], check=True)
