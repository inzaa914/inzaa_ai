import json, math, os, re, subprocess, time
from pathlib import Path
import requests
from gtts import gTTS
from google.oauth2.credentials import Credentials
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload
from media_wide import fetch_wide
from thumb_wide import make_wide_thumb
from trends import india_trends

def _plan(used_topics):
    tr = india_trends()
    p = (
        "Return strict JSON only: subject (English name), topic, title, description, tags (list), "
        "thumb_text (2-4 Devanagari words), scenes (8 items: narration, entity, visual). "
        "Devanagari Hindi 4-5 min mini-documentary/history/mystery story (~80 Hindi words/scene). "
        f"Visual = 2-3 English keywords. Anchor to India trends if fitting: {tr}. "
        f"Avoid topics: {used_topics[-25:]}"
    )
    k = os.environ["LLM_API_KEY"]
    for m in ("gemini-3.5-flash-lite", "gemini-3.6-flash", "gemini-3.8-flash", "gemini-3.1-flash-lite") * 2:
        try:
            r = requests.post(
                f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent?key={k}",
                json={"contents": [{"parts": [{"text": p}]}], "generationConfig": {"responseMimeType": "application/json"}},
                timeout=90,
            )
            if r.status_code == 200:
                t = r.json()["candidates"][0]["content"]["parts"][0]["text"]
                return json.loads(re.sub(r"^```json|```$", "", t.strip(), flags=re.M))
        except Exception:
            pass
    raise RuntimeError("Gemini failed")
def _rohan(txt, wav):
    raw = wav.with_suffix(".raw.wav")
    m = Path("automation/models/rohan.onnx")
    if m.exists():
        subprocess.run(["piper", "-m", str(m), "-f", str(raw)], input=txt.encode(), check=True)
    else:
        mp3 = wav.with_suffix(".mp3")
        gTTS(txt, lang="hi").save(str(mp3))
        subprocess.run(["ffmpeg", "-y", "-i", str(mp3), str(raw)], check=True)
    af = "silenceremove=start_periods=1:start_threshold=-40dB:stop_periods=-1:stop_duration=0.22:stop_threshold=-40dB"
    subprocess.run(["ffmpeg", "-y", "-i", str(raw), "-ar", "44100", "-ac", "1", "-af", af, str(wav)], check=True)

def _dur(p):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=nw=1:nk=1", str(p)], capture_output=True, text=True, check=True)
    return max(3.0, float(r.stdout.strip()))

def _ts(s):
    h, m = int(s // 3600), int((s % 3600) // 60)
    return f"{h:02d}:{m:02d}:{int(s % 60):02d},{int((s % 1) * 1000):03d}"

def _write_srt(lines, srt):
    srt.write_text("\n".join(f"{i}\n{_ts(a)} --> {_ts(b)}\n{tx}\n" for i, (a, b, tx) in enumerate(lines, 1)), encoding="utf-8")
def run():
    hp = Path("automation/history.json")
    hist = json.loads(hp.read_text()) if hp.exists() else {"topics": [], "clip_ids": []}
    data = _plan(hist["topics"])
    work = Path("build_long")
    work.mkdir(exist_ok=True)
    g_fx, c_fx = work / "glitch.wav", work / "click.wav"
    subprocess.run(["ffmpeg", "-y", "-f", "lavfi", "-i", "anoisesrc=color=white:r=44100", "-t", "0.18", "-ac", "1", "-af", "bandpass=f=2200:w=1600,volume=0.14", str(g_fx)], check=True)
    subprocess.run(["ffmpeg", "-y", "-f", "lavfi", "-i", "sine=f=1900:r=44100", "-t", "0.03", "-ac", "1", "-af", "afade=t=out:st=0.005:d=0.025,volume=0.22", str(c_fx)], check=True)
    bed = work / "bed.wav"
    subprocess.run(["ffmpeg", "-y", "-f", "lavfi", "-i", "anoisesrc=color=brown:r=44100", "-t", "600", "-ac", "1", "-af", "lowpass=f=140,volume=0.06", str(bed)], check=True)
    used, segs, auds, subs, cur, cut = set(hist["clip_ids"]), [], [], [], 0.0, 0
    for i, sc in enumerate(data["scenes"][:8]):
        w0 = work / f"w{i}.wav"
        _rohan(sc["narration"], w0)
        sd = _dur(w0)
        n = max(1, round(sd / 5.0))
        cd = sd / n
        ws = sc["narration"].split()
        step = max(1, math.ceil(len(ws) / n))
        for j in range(n):
            chunk_w = work / f"a{i}_{j}.wav"
            raw_c = work / f"r{i}_{j}.wav"
            subprocess.run(["ffmpeg", "-y", "-ss", f"{j*cd:.2f}", "-t", f"{cd:.2f}", "-i", str(w0), str(raw_c)], check=True)
            if cut == 0:
                chunk_w = raw_c
            else:
                fx = g_fx if cut % 2 == 0 else c_fx
                subprocess.run(["ffmpeg", "-y", "-i", str(raw_c), "-i", str(fx), "-filter_complex", "[0:a][1:a]amix=inputs=2:duration=first:normalize=0[a]", "-map", "[a]", str(chunk_w)], check=True)
            mp4 = work / f"v{i}_{j}.mp4"
            cid = fetch_wide(sc["visual"], used, cd, mp4, sc.get("entity", ""), data.get("subject", ""))
            if cut > 0 and cut % 2 == 0:
                gm = work / f"vg{i}_{j}.mp4"
                subprocess.run(["ffmpeg", "-y", "-i", str(mp4), "-vf", "rgbashift=rh=7:bh=-7:enable='lt(t,0.22)'", "-an", "-c:v", "libx264", "-preset", "fast", "-crf", "18", "-pix_fmt", "yuv420p", str(gm)], check=True)
                mp4 = gm
            if cid:
                used.add(cid)
                hist["clip_ids"].append(cid)
            segs.append(mp4)
            auds.append(chunk_w)
            tx = " ".join(ws[j*step:(j+1)*step])
            if tx:
                subs.append((cur, cur + cd, tx))
            cur += cd
            cut += 1
    (work / "v.txt").write_text("\n".join(f"file '{p.name}'" for p in segs))
    (work / "a.txt").write_text("\n".join(f"file '{p.name}'" for p in auds))
    _write_srt(subs, work / "cap.srt")
    subprocess.run(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(work / "v.txt"), "-c", "copy", str(work / "vid.mp4")], check=True)
    subprocess.run(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(work / "a.txt"), "-c:a", "aac", str(work / "vox.m4a")], check=True)
    st = "Fontname=Noto Sans Devanagari,Fontsize=44,Bold=-1,ScaleX=100,Spacing=0,BorderStyle=3,BackColour=&HCC000000,Outline=12,Shadow=0,MarginV=55"
    final = work / "long.mp4"
    subprocess.run([
        "ffmpeg", "-y", "-i", str(work / "vid.mp4"), "-i", str(work / "vox.m4a"), "-stream_loop", "-1", "-i", str(bed),
        "-vf", f"subtitles={work}/cap.srt:force_style='{st}'",
        "-filter_complex", "[1:a][2:a]amix=inputs=2:duration=first:normalize=0[a]",
        "-map", "0:v", "-map", "[a]", "-c:v", "libx264", "-preset", "fast", "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest", str(final),
    ], check=True)
    thumb = work / "thumb.jpg"
    make_wide_thumb(segs[0], data["thumb_text"], thumb, data.get("subject", ""))
    tags = [t for t in data.get("tags", [])[:12] if "short" not in t.lower()]
    hs = " ".join("#" + re.sub(r"\W+", "", t) for t in ([data.get("subject", "")] + tags)[:5] if re.sub(r"\W+", "", t))
    desc = f"{data['description']}\n\n{hs}".strip()
    creds = Credentials(None, refresh_token=os.environ["YT_REFRESH_TOKEN"], token_uri="https://oauth2.googleapis.com/token", client_id=os.environ["YT_CLIENT_ID"], client_secret=os.environ["YT_CLIENT_SECRET"])
    yt = build("youtube", "v3", credentials=creds)
    res = yt.videos().insert(part="snippet,status", body={
        "snippet": {"title": data["title"][:95], "description": desc, "tags": tags, "categoryId": "27"},
        "status": {"privacyStatus": "public", "selfDeclaredMadeForKids": False},
    }, media_body=MediaFileUpload(str(final), chunksize=-1, resumable=True)).execute()
    vid = res["id"]
    for _ in range(18):
        if yt.videos().list(part="processingDetails", id=vid).execute()["items"][0]["processingDetails"]["processingStatus"] == "succeeded":
            break
        time.sleep(10)
    yt.thumbnails().set(videoId=vid, media_body=MediaFileUpload(str(thumb))).execute()
    hist["topics"].append(data["topic"])
    hist["clip_ids"] = hist["clip_ids"][-300:]
    hp.write_text(json.dumps(hist, ensure_ascii=False, indent=2))

if __name__ == "__main__":
    run()
