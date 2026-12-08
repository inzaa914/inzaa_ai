import os, re, subprocess, requests
from pathlib import Path
from cards import make_card

UA = {"User-Agent": "InzaaAI/1.0 (https://github.com/inzaa914/inzaa_ai)"}
OLD = re.compile(r"(18\d\d|19[0-8]\d|painting|engraving|drawing|museum|scan|sketch|vintage|statue|logo|icon|flag)", re.I)
FX = ",eq=contrast=1.08:saturation=1.08,unsharp=5:5:0.75:5:5:0.0,vignette=PI/6"

def _fit_clip(src, dur, out_mp4):
    vf = "scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080:(iw-ow)/2:(ih-oh)/6,fps=30" + FX
    subprocess.run([
        "ffmpeg", "-y", "-stream_loop", "-1", "-i", str(src),
        "-t", f"{dur:.2f}", "-vf", vf, "-an",
        "-c:v", "libx264", "-preset", "fast", "-crf", "18", "-pix_fmt", "yuv420p", str(out_mp4),
    ], check=True)

def _photo_clip(raw, dur, out_mp4, zoom_in=True):
    jpg = Path(out_mp4).with_suffix(".jpg")
    jpg.write_bytes(raw)
    fr = max(90, int(dur * 30))
    z = "min(zoom+0.0004,1.10)" if zoom_in else "if(eq(on,1),1.10,max(1.0,zoom-0.0004))"
    vf = f"scale=2160:1215:force_original_aspect_ratio=increase,crop=2160:1215:(iw-ow)/2:(ih-oh)/6,zoompan=z='{z}':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d={fr}:s=1920x1080:fps=30" + FX
    subprocess.run([
        "ffmpeg", "-y", "-i", str(jpg), "-vf", vf, "-t", f"{dur:.2f}", "-an",
        "-c:v", "libx264", "-preset", "fast", "-crf", "18", "-pix_fmt", "yuv420p", str(out_mp4),
    ], check=True)
def _pixabay_vid(q, used, dur, out_mp4):
    pk = os.getenv("PIXABAY_KEY", "").strip()
    if not pk:
        return None
    for ec in ("true", "false"):
        try:
            r = requests.get("https://pixabay.com/api/videos/", headers=UA, params={
                "key": pk, "q": q, "order": "popular", "editors_choice": ec, "per_page": 15,
            }, timeout=20)
            for h in (r.json().get("hits", []) if r.status_code == 200 else []):
                cid = f"pxv:{h.get('id')}"
                if cid in used:
                    continue
                vs = h.get("videos") or {}
                v = vs.get("large") or vs.get("medium") or {}
                u, w, ht = v.get("url"), v.get("width", 0), v.get("height", 0)
                if u and w >= 1280 and w > ht:
                    raw = Path(out_mp4).with_suffix(".raw.mp4")
                    raw.write_bytes(requests.get(u, timeout=45).content)
                    _fit_clip(raw, dur, out_mp4)
                    return cid
        except Exception:
            pass
    return None

def _pixabay_img(q, used):
    pk = os.getenv("PIXABAY_KEY", "").strip()
    if not pk:
        return None, None
    for ec in ("true", "false"):
        try:
            r = requests.get("https://pixabay.com/api/", headers=UA, params={
                "key": pk, "q": q, "image_type": "photo", "orientation": "horizontal",
                "order": "popular", "editors_choice": ec, "per_page": 15,
            }, timeout=20)
            for h in (r.json().get("hits", []) if r.status_code == 200 else []):
                cid = f"pxi:{h.get('id')}"
                u = h.get("largeImageURL")
                if cid not in used and u and h.get("imageWidth", 0) >= 1280:
                    return cid, u
        except Exception:
            pass
    return None, None
def _wiki_page_img(q, used, min_w=1100):
    r = requests.get("https://en.wikipedia.org/w/api.php", headers=UA, params={
        "action": "query", "generator": "search", "gsrsearch": q, "gsrlimit": 5,
        "prop": "pageimages", "piprop": "original|thumbnail", "pithumbsize": 1920, "format": "json",
    }, timeout=20)
    pages = (r.json().get("query") or {}).get("pages", {}) if r.status_code == 200 else {}
    for p in pages.values():
        cid = f"wp:{p.get('pageid')}"
        im = p.get("original") or p.get("thumbnail") or {}
        u, w, h = im.get("source"), im.get("width", 0), im.get("height", 0)
        if cid not in used and u and w >= min_w and w >= h * 0.7 and not u.lower().endswith(".svg"):
            return cid, u
    return None, None

def _commons_img(q, used, min_w=1100):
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
        if cid not in used and u and w >= min_w and w >= h * 0.9 and "jpeg" in ii.get("mime", ""):
            return cid, u
    return None, None
def _coverr_vid(q, used, dur, out_mp4):
    ck = os.getenv("COVERR_KEY") or os.getenv("INZAA_COVERR_KEY") or ""
    if not ck:
        return None
    try:
        r = requests.get("https://api.coverr.co/videos", headers=UA, params={"query": q, "api_key": ck}, timeout=20)
        for v in (r.json().get("hits", []) if r.status_code == 200 else []):
            cid = f"cvw:{v.get('id')}"
            u = (v.get("urls") or {}).get("mp4")
            if cid not in used and u and v.get("width", 0) > v.get("height", 0):
                raw = Path(out_mp4).with_suffix(".raw.mp4")
                raw.write_bytes(requests.get(u, timeout=45).content)
                _fit_clip(raw, dur, out_mp4)
                return cid
    except Exception:
        pass
    return None

def fetch_wide(q, used, dur, out_mp4, entity="", subject="", fallbacks=None, zoom_in=True, headline=""):
    qs = [x for x in [q] + list(fallbacks or []) if x]
    if entity:
        try:
            cid, u = _wiki_page_img(entity, used)
            if u:
                _photo_clip(requests.get(u, headers=UA, timeout=30).content, dur, out_mp4, zoom_in)
                return cid
        except Exception:
            pass
    for term in qs:
        for fn in (_pixabay_vid, _coverr_vid):
            cid = fn(term, used, dur, out_mp4)
            if cid:
                return cid
    for term in qs:
        try:
            cid, u = _pixabay_img(term, used)
            if u:
                _photo_clip(requests.get(u, headers=UA, timeout=30).content, dur, out_mp4, zoom_in)
                return cid
        except Exception:
            pass
    for term in [x for x in [entity] + qs + [subject] if x]:
        try:
            cid, u = _commons_img(term, used)
            if u:
                _photo_clip(requests.get(u, headers=UA, timeout=30).content, dur, out_mp4, zoom_in)
                return cid
        except Exception:
            pass
    make_card(subject or "मुख्य बिंदु", headline or q, dur, out_mp4)
    return ""
