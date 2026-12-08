import json, os, re, subprocess, tempfile, time
from pathlib import Path
import requests
from PIL import Image, ImageDraw, ImageFont
from media import fetch_vertical_clip
from notify import alert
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
        "-of", "default=noprint_wrappers=1:nokey=1", str(path),
    ]).decode().strip()
    return float(out)

def generate_script(bad_note=""):
    last = None
    prompt = (
        f"Write 1 viral YouTube Short in {CFG['language']} on {CFG['niche']}. "
        f"Avoid {HIST['topics'][-30:]}. ~{CFG['target_seconds']}s, numbers as spoken words, "
        f"7-11 clauses (2.5-4.5s each), 2 concrete English visual words per query. {bad_note} "
        'Return ONLY JSON: {"topic":"","title":"","description":"","tags":["","",""],'
        '"thumb_text":"2-4 Hindi words","scenes":[{"clause":"","query":""}]}'
    )
    for m in ("gemini-3.5-flash-lite", "gemini-3.6-flash", "gemini-3.8-flash"):
        for _ in range(2):
            r = requests.post(
                f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent",
                params={"key": os.environ["LLM_API_KEY"]},
                json={"contents": [{"parts": [{"text": prompt}]}],
                      "generationConfig": {"responseMimeType": "application/json"}},
                timeout=60,
            )
            if r.status_code == 200:
                return json.loads(r.json()["candidates"][0]["content"]["parts"][0]["text"])
            last = f"{m} {r.status_code}"
            time.sleep(4)
    raise RuntimeError(f"Gemini LLM failed: {last}")

def analyze(data):
    if data["topic"].strip().lower() in HIST["topics"]:
        return "topic already used"
    scenes = data.get("scenes", [])
    if not (6 <= len(scenes) <= 13):
        return "need 6-13 scenes"
    if len(scenes[0]["clause"].split()) > 14:
        return "hook too long"
    return None

def ass_time(sec):
    return f"{int(sec//3600)}:{int((sec%3600)//60):02d}:{sec%60:05.2f}"

def make_thumb(clip_path, text, out_jpg):
    frame = Path(out_jpg).with_suffix(".frame.jpg")
    sh(["ffmpeg", "-y", "-ss", "0.5", "-i", str(clip_path), "-frames:v", "1", str(frame)])
    img = Image.open(frame).convert("RGB").resize((1080, 1920))
    draw = ImageDraw.Draw(img)
    fp = "/usr/share/fonts/truetype/noto/NotoSansDevanagari-Bold.ttf"
    font = ImageFont.truetype(fp, 92) if Path(fp).exists() else ImageFont.load_default()
    draw.rectangle([50, 790, 1030, 1130], fill=(12, 12, 16))
    draw.multiline_text((540, 960), text, fill=(255, 230, 70), font=font, anchor="mm", align="center")
    img.save(out_jpg, quality=92)

def run():
    if not CFG.get("enabled", True):
        return
    data = generate_script()
    err = analyze(data)
    if err:
        data = generate_script(f"Fix: {err}")
        if analyze(data):
            raise RuntimeError(f"Analyzer rejected: {err}")
    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td)
        segs, auds, lines = [], [], []
        t, used = 0.0, set(HIST["clip_ids"])
        for i, sc in enumerate(data["scenes"]):
            clause = re.sub(r"\s+", " ", sc["clause"]).strip()
            mp3 = tmp / f"a_{i}.mp3"
            synthesize(clause, str(mp3))
            dur = max(2.4, min(4.6, probe_dur(mp3)))
            raw = tmp / f"raw_{i}.mp4"
            cid = fetch_vertical_clip(sc["query"], used, dur, str(raw))
            used.add(cid)
            HIST["clip_ids"].append(cid)
            cut = tmp / f"seg_{i}.mp4"
            sh([
                "ffmpeg", "-y", "-stream_loop", "-1", "-i", str(raw), "-t", f"{dur:.2f}",
                "-vf", "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,fps=30",
                "-an", "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p", str(cut),
            ])
            segs.append(cut)
            auds.append(mp3)
            lines.append(f"Dialogue: 0,{ass_time(t)},{ass_time(t+dur)},Default,,0,0,0,,{clause}")
            t += dur
        (tmp / "v.txt").write_text("\n".join(f"file '{p}'" for p in segs))
        (tmp / "a.txt").write_text("\n".join(f"file '{p}'" for p in auds))
        vcat, acat = tmp / "vcat.mp4", tmp / "acat.mp3"
        sh(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(tmp / "v.txt"), "-c", "copy", str(vcat)])
        sh(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(tmp / "a.txt"), "-c", "copy", str(acat)])
        ass = tmp / "cap.ass"
        ass.write_text(
            "[Script Info]\nPlayResX: 1080\nPlayResY: 1920\n\n[V4+ Styles]\n"
            "Format: Name,Fontname,Fontsize,Bold,PrimaryColour,OutlineColour,BorderStyle,Outline,Alignment,MarginL,MarginR,MarginV\n"
            "Style: Default,Noto Sans Devanagari,48,-1,&H00FFFFFF,&H00000000,1,5,2,90,90,560\n\n[Events]\n"
            "Format: Layer,Start,End,Style,Name,MarginL,MarginR,MarginV,Effect,Text\n" + "\n".join(lines) + "\n"
        )
        final_mp4 = tmp / "final.mp4"
        bgm = ROOT / "assets" / "bgm.mp3"
        if bgm.exists():
            sh([
                "ffmpeg", "-y", "-i", str(vcat), "-i", str(acat), "-stream_loop", "-1", "-i", str(bgm),
                "-filter_complex", f"[2:a]volume={CFG.get('bgm_volume', 0.14)}[bg];[1:a][bg]amix=inputs=2:duration=first[aout]",
                "-map", "0:v", "-map", "[aout]", "-vf", f"subtitles={ass}",
                "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-b:a", "128k", "-shortest", str(final_mp4),
            ])
        else:
            sh([
                "ffmpeg", "-y", "-i", str(vcat), "-i", str(acat), "-vf", f"subtitles={ass}",
                "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-b:a", "128k", "-shortest", str(final_mp4),
            ])
        thumb = tmp / "thumb.jpg"
        make_thumb(segs[0], data["thumb_text"], thumb)
        vid = upload_and_thumb(str(final_mp4), str(thumb), data)
    HIST["topics"].append(data["topic"].strip().lower())
    HIST["clip_ids"] = HIST["clip_ids"][-200:]
    HIST_PATH.write_text(json.dumps(HIST, indent=2) + "\n")
    print("Published:", vid)

from thumb import make_thumb
if __name__ == "__main__":
    try:
        run()
    except Exception as e:
        alert("Auto Short", str(e))
        raise
