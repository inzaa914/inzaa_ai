import json, os, re, subprocess, tempfile
from pathlib import Path
import requests
from PIL import Image, ImageDraw, ImageFont
from tts import synthesize
from yt_upload import upload_and_thumb

ROOT = Path(__file__).resolve().parent
CFG = json.loads((ROOT / "config.json").read_text())
HIST_PATH = ROOT / "history.json"
HIST = json.loads(HIST_PATH.read_text())

def sh(cmd):
    subprocess.run(cmd, check=True)

def probe_dur(path):
    out = subprocess.check_output([
        "ffprobe", "-v", "error", "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1", str(path)
    ]).decode().strip()
    return float(out)

def generate_script(bad_note=""):
    prompt = f"""Write 1 viral YouTube Short in language={CFG['language']} on niche="{CFG['niche']}".
Avoid these topics: {HIST['topics'][-30:]}.
Target ~{CFG['target_seconds']}s total. Write numbers as spoken words.
Split into 7-12 short clauses (each ~2.5-4.5s). Each scene query must be 2-3 concrete English visual words.
{bad_note}
Return ONLY valid JSON:
{{"topic":"short slug","title":"<=90 chars","description":"2 lines","tags":["t1","t2"],
"thumb_text":"2-4 punchy words","scenes":[{{"clause":"...","query":"..."}}]}}"""
    r = requests.post(
        "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent",
        params={"key": os.environ["LLM_API_KEY"]},
        json={"contents": [{"parts": [{"text": prompt}]}],
              "generationConfig": {"responseMimeType": "application/json"}},
        timeout=60,
    )
    r.raise_for_status()
    raw = r.json()["candidates"][0]["content"]["parts"][0]["text"]
    return json.loads(raw)

def analyze(data):
    topic = data["topic"].strip().lower()
    if topic in HIST["topics"]:
        return "topic already used"
    scenes = data.get("scenes", [])
    if not (6 <= len(scenes) <= 14):
        return "need 6-14 scenes"
    if len(scenes[0]["clause"].split()) > 14:
        return "hook too long"
    return None

def fetch_vertical_clip(query, used_ids, out_mp4):
    # 1. Pixabay primary (strict height > width, no 16:9 crop)
    r = requests.get("https://pixabay.com/api/videos/", params={
        "key": os.environ["PIXABAY_KEY"], "q": query, "per_page": 15
    }, timeout=30).json()
    for hit in r.get("hits", []):
        cid = f"px:{hit['id']}"
        if cid in used_ids:
            continue
        for v in hit.get("videos", {}).values():
            if v.get("height", 0) > v.get("width", 0) and v.get("url"):
                data = requests.get(v["url"], timeout=60).content
                Path(out_mp4).write_bytes(data)
                return cid

    # 2. Coverr backup (strict height > width)
    ckey = os.environ.get("INZAA_COVERR_KEY")
    if ckey:
        cr = requests.get("https://api.coverr.co/videos", params={
            "api_key": ckey, "query": query, "page_size": 15
        }, timeout=30).json()
        for hit in cr.get("hits", []):
            cid = f"cv:{hit.get('id')}"
            if cid in used_ids:
                continue
            dims = hit.get("dims") or {}
            if dims.get("height", 0) <= dims.get("width", 0):
                continue
            url = (hit.get("urls") or {}).get("mp4")
            if url:
                Path(out_mp4).write_bytes(requests.get(url, timeout=60).content)
                return cid

    raise RuntimeError(f"No vertical clip for: {query}")

def ass_time(sec):
    h = int(sec // 3600)
    m = int((sec % 3600) // 60)
    s = sec % 60
    return f"{h}:{m:02d}:{s:05.2f}"

def make_thumb(video_path, text, out_jpg):
    frame = Path(out_jpg).with_suffix(".frame.jpg")
    sh(["ffmpeg", "-y", "-ss", "1.0", "-i", str(video_path), "-frames:v", "1", str(frame)])
    img = Image.open(frame).convert("RGB").resize((1080, 1920))
    draw = ImageDraw.Draw(img)
    font_path = "/usr/share/fonts/truetype/noto/NotoSansDevanagari-Bold.ttf"
    font = ImageFont.truetype(font_path, 92) if Path(font_path).exists() else ImageFont.load_default()
    draw.rectangle([60, 780, 1020, 1140], fill=(15, 15, 15))
    draw.multiline_text((540, 960), text, fill=(255, 230, 80), font=font, anchor="mm", align="center")
    img.save(out_jpg, quality=92)

def main():
    if not CFG.get("enabled", True):
        print("Automation disabled in config.json")
        return

    data = generate_script()
    err = analyze(data)
    if err:
        data = generate_script(f"Fix previous issue: {err}")
        err = analyze(data)
        if err:
            raise RuntimeError(f"Analyzer rejected script: {err}")

    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        seg_files, aud_files, ass_lines = [], [], []
        t = 0.0
        used = set(HIST["clip_ids"])

        for i, sc in enumerate(data["scenes"]):
            clause = re.sub(r"\s+", " ", sc["clause"]).strip()
            mp3 = tmp / f"a_{i}.mp3"
            synthesize(clause, str(mp3))
            dur = max(2.2, min(4.8, probe_dur(mp3)))

            raw_clip = tmp / f"raw_{i}.mp4"
            cid = fetch_vertical_clip(sc["query"], used, raw_clip)
            used.add(cid)
            HIST["clip_ids"].append(cid)

            cut_clip = tmp / f"seg_{i}.mp4"
            sh([
                "ffmpeg", "-y", "-stream_loop", "-1", "-i", str(raw_clip),
                "-t", f"{dur:.2f}",
                "-vf", "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,fps=30",
                "-an", "-c:v", "libx264", "-preset", "veryfast", "-pix_fmt", "yuv420p",
                str(cut_clip),
            ])
            seg_files.append(cut_clip)
            aud_files.append(mp3)
            ass_lines.append(f"Dialogue: 0,{ass_time(t)},{ass_time(t+dur)},Default,,0,0,0,,{clause}")
            t += dur

        vlist = tmp / "v.txt"
        vlist.write_text("\n".join(f"file '{p}'" for p in seg_files))
        alist = tmp / "a.txt"
        alist.write_text("\n".join(f"file '{p}'" for p in aud_files))

        vcat, acat = tmp / "vcat.mp4", tmp / "acat.mp3"
        sh(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(vlist), "-c", "copy", str(vcat)])
        sh(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(alist), "-c", "copy", str(acat)])

        ass = tmp / "captions.ass"
        ass.write_text(
            "[Script Info]\nPlayResX: 1080\nPlayResY: 1920\n\n"
            "[V4+ Styles]\nFormat: Name,Fontname,Fontsize,PrimaryColour,OutlineColour,BorderStyle,Outline,Alignment,MarginV\n"
            "Style: Default,Noto Sans Devanagari,58,&H00FFFFFF,&H00000000,1,4,2,260\n\n"
            "[Events]\nFormat: Layer,Start,End,Style,Name,MarginL,MarginR,MarginV,Effect,Text\n"
            + "\n".join(ass_lines) + "\n"
        )

        final_mp4 = tmp / "final.mp4"
        bgm = ROOT / "assets" / "bgm.mp3"
        if bgm.exists():
            vol = CFG.get("bgm_volume", 0.14)
            sh([
                "ffmpeg", "-y", "-i", str(vcat), "-i", str(acat),
                "-stream_loop", "-1", "-i", str(bgm),
                "-filter_complex", f"[2:a]volume={vol}[bg];[1:a][bg]amix=inputs=2:duration=first[aout]",
                "-map", "0:v", "-map", "[aout]",
                "-vf", f"subtitles={ass}",
                "-c:v", "libx264", "-preset", "veryfast", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-b:a", "128k", "-shortest", str(final_mp4),
            ])
        else:
            sh([
                "ffmpeg", "-y", "-i", str(vcat), "-i", str(acat),
                "-vf", f"subtitles={ass}",
                "-c:v", "libx264", "-preset", "veryfast", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-b:a", "128k", "-shortest", str(final_mp4),
            ])

        thumb = tmp / "thumb.jpg"
        make_thumb(final_mp4, data["thumb_text"], thumb)
        vid = upload_and_thumb(str(final_mp4), str(thumb), data, privacy="private")

    HIST["topics"].append(data["topic"].strip().lower())
    HIST["clip_ids"] = HIST["clip_ids"][-200:]
    HIST_PATH.write_text(json.dumps(HIST, indent=2) + "\n")
    print("Uploaded video ID:", vid)

# if __name__ == "__main__":
    main()

from notify import alert as _alert
_orig_main = main
def _guarded():
    step = "Pipeline"
    try:
        _orig_main()
    except Exception as e:
        s = str(e)
        if "generativelanguage" in s or "Analyzer" in s: step = "Gemini LLM"
        elif "vertical clip" in s or "pixabay" in s.lower(): step = "Clips"
        elif "YT " in s or "youtube" in s.lower(): step = "YouTube"
        _alert(step, s)
        raise

# if __name__ == "__main__":
# _guarded()

import time as _t
def _gen_retry(bad_note=""):
    last = None
    for m in ("gemini-3.5-flash-lite", "gemini-3.6-flash", "gemini-3.8-flash"):
        for _ in range(2):
            r = requests.post(
                f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent",
                params={"key": os.environ["LLM_API_KEY"]},
                json={"contents": [{"parts": [{"text": f"Write 1 viral YouTube Short in {CFG['language']} on {CFG['niche']}. Avoid {HIST['topics'][-30:]}. ~{CFG['target_seconds']}s, numbers as words, 7-12 clauses (2.5-4.5s), 2-3 English visual words per query. {bad_note} JSON: {{\"topic\":\"\",\"title\":\"\",\"description\":\"\",\"tags\":[\"\"],\"thumb_text\":\"\",\"scenes\":[{{\"clause\":\"\",\"query\":\"\"}}]}}"}]}],
                      "generationConfig": {"responseMimeType": "application/json"}},
                timeout=60,
            )
            if r.status_code == 200:
                return json.loads(r.json()["candidates"][0]["content"]["parts"][0]["text"])
            last = f"{m} {r.status_code}: {r.text[:150]}"
            _t.sleep(4)
    raise RuntimeError(f"generativelanguage failed: {last}")
generate_script = _gen_retry

def _safe_vert(query, used_ids, out_mp4):
    for q in (query, "dark night", "city rain", "abstract"):
        try:
            res = requests.get("https://pixabay.com/api/videos/", params={"key": os.environ["PIXABAY_KEY"], "q": q, "per_page": 20}, timeout=30)
            hits = res.json().get("hits", []) if res.status_code == 200 else []
        except Exception:
            hits = []
        for hit in hits:
            cid = f"px:{hit['id']}"
            if cid in used_ids:
                continue
            for v in hit.get("videos", {}).values():
                if v.get("height", 0) > v.get("width", 0) and v.get("url"):
                    Path(out_mp4).write_bytes(requests.get(v["url"], timeout=60).content)
                    return cid
        ckey = os.environ.get("INZAA_COVERR_KEY")
        if ckey:
            try:
                cr = requests.get("https://api.coverr.co/videos", params={"api_key": ckey, "query": q, "page_size": 20}, timeout=30)
                chits = cr.json().get("hits", []) if cr.status_code == 200 else []
            except Exception:
                chits = []
            for hit in chits:
                cid = f"cv:{hit.get('id')}"
                dims = hit.get("dims") or {}
                url = (hit.get("urls") or {}).get("mp4")
                if cid not in used_ids and dims.get("height", 0) > dims.get("width", 0) and url:
                    Path(out_mp4).write_bytes(requests.get(url, timeout=60).content)
                    return cid
    raise RuntimeError(f"No vertical clip: {query}")

fetch_vertical_clip = _safe_vert

def _vert_or_synth(query, used_ids, out_mp4):
    try:
        return _safe_vert(query, used_ids, out_mp4)
    except Exception:
        sh([
            "ffmpeg", "-y", "-f", "lavfi",
            "-i", "gradients=s=1080x1920:d=5:c0=0x0b1021:c1=0x1b2a4a:speed=0.08",
            "-vf", "noise=alls=8:allf=t,fps=30",
            "-t", "5", "-c:v", "libx264", "-preset", "veryfast", "-pix_fmt", "yuv420p",
            str(out_mp4),
        ])
        return f"synth:{abs(hash(query)) % 10000}"

fetch_vertical_clip = _vert_or_synth
_guarded()
