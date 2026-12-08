import os, re, subprocess
from pathlib import Path
import requests

UA = {"User-Agent": "InzaaAI/1.0 (https://github.com/inzaa914/inzaa_ai)"}

def _photo_to_clip(img_bytes: bytes, dur: float, out_mp4: str):
    jpg = Path(out_mp4).with_suffix(".jpg")
    jpg.write_bytes(img_bytes)
    frames = max(60, int(dur * 30))
    subprocess.run([
        "ffmpeg", "-y", "-i", str(jpg),
        "-vf", f"scale=1200:-2,zoompan=z='min(zoom+0.0008,1.12)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d={frames}:s=1080x1920:fps=30",
        "-t", f"{dur:.2f}", "-an", "-c:v", "libx264", "-preset", "veryfast", "-pix_fmt", "yuv420p",
        str(out_mp4),
    ], check=True)

def _wikimedia_vertical(query: str, used: set, dur: float, out_mp4: str):
    r = requests.get("https://commons.wikimedia.org/w/api.php", headers=UA, params={
        "action": "query", "generator": "search", "gsrnamespace": 6,
        "gsrsearch": f"{query} filetype:bitmap", "gsrlimit": 15,
        "prop": "imageinfo", "iiprop": "url|size|mime", "iiurlwidth": 1080, "format": "json",
    }, timeout=25)
    pages = (r.json().get("query") or {}).get("pages", {}) if r.status_code == 200 else {}
    for p in pages.values():
        cid = f"wm:{p.get('pageid')}"
        ii = (p.get("imageinfo") or [{}])[0]
        w, h = ii.get("width", 0), ii.get("height", 0)
        mime = ii.get("mime", "")
        url = ii.get("thumburl") or ii.get("url")
        if cid in used or h <= w or mime not in ("image/jpeg", "image/png") or not url:
            continue
        img = requests.get(url, headers=UA, timeout=30)
        if img.status_code == 200 and len(img.content) > 15000:
            _photo_to_clip(img.content, dur, out_mp4)
            return cid
    return None

def fetch_vertical_clip(query: str, used: set, dur: float, out_mp4: str) -> str:
    terms = [query, query.split()[0], "night street", "city lights", "portrait", "mountain"]
    px = os.environ.get("PIXABAY_KEY", "")
    cv = os.environ.get("INZAA_COVERR_KEY") or os.environ.get("COVERR_KEY", "")
    for q in terms:
        if px:
            try:
                hits = requests.get("https://pixabay.com/api/videos/", headers=UA,
                    params={"key": px, "q": q, "per_page": 15}, timeout=20).json().get("hits", [])
            except Exception:
                hits = []
            for h in hits:
                cid = f"pxv:{h['id']}"
                if cid in used:
                    continue
                for v in h.get("videos", {}).values():
                    if v.get("height", 0) > v.get("width", 0) and v.get("url"):
                        Path(out_mp4).write_bytes(requests.get(v["url"], timeout=45).content)
                        return cid
        if cv:
            try:
                hits = requests.get("https://api.coverr.co/videos", headers=UA,
                    params={"api_key": cv, "query": q, "page_size": 15}, timeout=20).json().get("hits", [])
            except Exception:
                hits = []
            for h in hits:
                cid = f"cv:{h.get('id')}"
                d = h.get("dims") or {}
                u = (h.get("urls") or {}).get("mp4")
                if cid not in used and d.get("height", 0) > d.get("width", 0) and u:
                    Path(out_mp4).write_bytes(requests.get(u, timeout=45).content)
                    return cid
        try:
            cid = _wikimedia_vertical(q, used, dur, out_mp4)
            if cid:
                return cid
        except Exception:
            pass
    raise RuntimeError(f"No vertical visual for: {query}")
