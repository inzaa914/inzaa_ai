import os, re, subprocess, requests
from pathlib import Path

UA = {"User-Agent": "InzaaAI/1.0 (https://github.com/inzaa914/inzaa_ai)"}
OLD = re.compile(r"(18\d\d|19[0-8]\d|painting|engraving|drawing|museum|scan|sketch|vintage|statue)", re.I)
FX = ",eq=contrast=1.12:saturation=1.10,vignette=PI/5,noise=alls=5:allf=t"

def _fit_clip(src, dur, out_mp4):
    vf = "scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,fps=30" + FX
    subprocess.run([
        "ffmpeg", "-y", "-stream_loop", "-1", "-i", str(src),
        "-t", f"{dur:.2f}", "-vf", vf, "-an",
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
        str(out_mp4),
    ], check=True)

def _photo_clip(raw, dur, out_mp4):
    jpg = Path(out_mp4).with_suffix(".jpg")
    jpg.write_bytes(raw)
    fr = max(90, int(dur * 30))
    vf = f"scale=2160:-2,zoompan=z='min(zoom+0.0004,1.10)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d={fr}:s=1920x1080:fps=30" + FX
    subprocess.run([
        "ffmpeg", "-y", "-i", str(jpg), "-vf", vf, "-t", f"{dur:.2f}", "-an",
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
        str(out_mp4),
    ], check=True)
def fetch_wide(q, used, dur, out_mp4):
    ck = os.getenv("COVERR_KEY") or os.getenv("INZAA_COVERR_KEY") or ""
    if ck:
        try:
            r = requests.get("https://api.coverr.co/videos", headers=UA, params={"query": q, "api_key": ck}, timeout=20)
            for v in (r.json().get("hits", []) if r.status_code == 200 else []):
                cid = f"cvw:{v.get('id')}"
                u = (v.get("urls") or {}).get("mp4")
                if cid in used or not u:
                    continue
                if v.get("width", 0) > v.get("height", 0):
                    raw = Path(out_mp4).with_suffix(".raw.mp4")
                    raw.write_bytes(requests.get(u, timeout=45).content)
                    _fit_clip(raw, dur, out_mp4)
                    return cid
        except Exception:
            pass
    r = requests.get("https://commons.wikimedia.org/w/api.php", headers=UA, params={
        "action": "query", "generator": "search", "gsrnamespace": 6,
        "gsrsearch": f"{q} filetype:bitmap", "gsrlimit": 20,
        "prop": "imageinfo", "iiprop": "url|size|mime", "iiurlwidth": 1920, "format": "json",
    }, timeout=25)
    pages = (r.json().get("query") or {}).get("pages", {}) if r.status_code == 200 else {}
    for p in pages.values():
        if OLD.search(p.get("title", "")):
            continue
        ii = (p.get("imageinfo") or [{}])[0]
        w, h = ii.get("width", 0), ii.get("height", 0)
        u = ii.get("thumburl") or ii.get("url")
        cid = f"wmw:{p.get('pageid')}"
        if cid not in used and u and w >= 1280 and w > h and "jpeg" in ii.get("mime", ""):
            _photo_clip(requests.get(u, headers=UA, timeout=30).content, dur, out_mp4)
            return cid
    subprocess.run([
        "ffmpeg", "-y", "-f", "lavfi", "-i", "color=c=0x10141c:s=1920x1080:r=30",
        "-t", f"{dur:.2f}", "-c:v", "libx264", "-pix_fmt", "yuv420p", str(out_mp4),
    ], check=True)
    return ""
