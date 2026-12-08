import os, re, subprocess
from pathlib import Path
import requests

UA = {"User-Agent": "InzaaAI/1.0 (https://github.com/inzaa914/inzaa_ai)"}
OLD_RE = re.compile(r"(18\d\d|19[0-8]\d|painting|engraving|drawing|museum|scan|sketch|vintage|statue)", re.I)

def _photo_to_clip(img_bytes: bytes, dur: float, out_mp4: str):
    jpg = Path(out_mp4).with_suffix(".jpg")
    jpg.write_bytes(img_bytes)
    frames = max(60, int(dur * 30))
    subprocess.run([
        "ffmpeg", "-y", "-i", str(jpg),
        "-vf", f"scale=1240:-2,zoompan=z='min(zoom+0.0008,1.12)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d={frames}:s=1080x1920:fps=30",
        "-t", f"{dur:.2f}", "-an", "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
        str(out_mp4),
    ], check=True)

def _pexels_video(pk: str, q: str, used: set, out_mp4: str):
    r = requests.get("https://api.pexels.com/videos/search", headers={**UA, "Authorization": pk},
        params={"query": q, "orientation": "portrait", "per_page": 15}, timeout=20)
    for v in (r.json().get("videos", []) if r.status_code == 200 else []):
        cid = f"pe:{v['id']}"
        if cid in used:
            continue
        files = [f for f in v.get("video_files", []) if f.get("height", 0) > f.get("width", 0) and f.get("height", 0) >= 1280]
        files.sort(key=lambda f: f.get("height", 0), reverse=True)
        if files:
            Path(out_mp4).write_bytes(requests.get(files[0]["link"], timeout=45).content)
            return cid
    return None

def _wikimedia_hd(q: str, used: set, dur: float, out_mp4: str):
    r = requests.get("https://commons.wikimedia.org/w/api.php", headers=UA, params={
        "action": "query", "generator": "search", "gsrnamespace": 6,
        "gsrsearch": f"{q} filetype:bitmap", "gsrlimit": 20,
        "prop": "imageinfo", "iiprop": "url|size|mime", "iiurlwidth": 1200, "format": "json",
    }, timeout=25)
    pages = (r.json().get("query") or {}).get("pages", {}) if r.status_code == 200 else {}
    for p in pages.values():
        cid = f"wm:{p.get('pageid')}"
        ii = (p.get("imageinfo") or [{}])[0]
        w, h, url = ii.get("width", 0), ii.get("height", 0), ii.get("thumburl") or ii.get("url")
        if cid in used or OLD_RE.search(p.get("title", "")) or h <= w or h < 1400 or w < 900 or not url:
            continue
        if ii.get("mime") not in ("image/jpeg", "image/png"):
            continue
        img = requests.get(url, headers=UA, timeout=30)
        if img.status_code == 200 and len(img.content) > 60000:
            _photo_to_clip(img.content, dur, out_mp4)
            return cid
    return None

def fetch_vertical_clip(query: str, used: set, dur: float, out_mp4: str) -> str:
    pk = os.environ.get("PEXELS_KEY", "")
    cv = os.environ.get("INZAA_COVERR_KEY") or os.environ.get("COVERR_KEY", "")
    prefer_photo = len(used) % 3 == 2
    for q in (query, query.split()[0], "neon city night", "modern architecture", "rain window", "mountains"):
        if not prefer_photo and pk:
            try:
                cid = _pexels_video(pk, q, used, out_mp4)
                if cid:
                    return cid
            except Exception:
                pass
        if not prefer_photo and cv:
            try:
                hits = requests.get("https://api.coverr.co/videos", headers=UA,
                    params={"api_key": cv, "query": q, "page_size": 15}, timeout=20).json().get("hits", [])
                for h in hits:
                    cid, d, u = f"cv:{h.get('id')}", h.get("dims") or {}, (h.get("urls") or {}).get("mp4")
                    if cid not in used and d.get("height", 0) > d.get("width", 0) and u:
                        Path(out_mp4).write_bytes(requests.get(u, timeout=45).content)
                        return cid
            except Exception:
                pass
        try:
            cid = _wikimedia_hd(q, used, dur, out_mp4)
            if cid:
                return cid
        except Exception:
            pass
    raise RuntimeError(f"No HD vertical visual for: {query}")
