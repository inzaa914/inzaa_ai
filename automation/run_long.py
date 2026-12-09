import json, math, os, random, re, subprocess, time
from pathlib import Path
import requests
from gtts import gTTS
from google.oauth2.credentials import Credentials
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload
from cards import make_card
from media_wide import fetch_wide
from thumb_wide import make_wide_thumb
from trends import india_trends

XF = ["wipeleft", "wiperight", "slideleft", "slideright", "smoothleft", "circleopen"]

def _plan(used_topics):
    tr = india_trends()
    p = (
        "Return strict JSON object only: subject (English), topic, "
        "title (curiosity Hindi title under 65 chars, never write the word HOOK), description (Devanagari Hindi), tags (list), "
        "thumb_text (2-3 Devanagari words), fallback_queries (4 topic-locked English keywords), "
        "scenes (8 items: narration, entity, visual, stat, headline). "
        "First 10s = sharp curiosity hook; end each scene with an open loop; pay off in scenes 7-8. "
        f"~80 Devanagari Hindi words/scene. Anchor to India trends if fitting: {tr}. "
        f"Avoid: {used_topics[-25:]}"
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
                obj = json.loads(re.sub(r"^```json|```$", "", t.strip(), flags=re.M))
                return obj[0] if isinstance(obj, list) else obj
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
    af = (
        "silenceremove=start_periods=1:start_threshold=-40dB:stop_periods=-1:stop_duration=0.22:stop_threshold=-40dB,"
        "highpass=f=85,equalizer=f=3200:t=q:w=1.2:g=3,loudnorm=I=-14:TP=-1.5:LRA=9"
    )
    subprocess.run(["ffmpeg", "-y", "-i", str(raw), "-ar", "44100", "-ac", "1", "-af", af, str(wav)], check=True)

def _dur(p):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=nw=1:nk=1", str(p)], capture_output=True, text=True, check=True)
    return max(3.0, float(r.stdout.strip()))

def _ts(s):
    h, m = int(s // 3600), int((s % 3600) // 60)
    return f"{h:02d}:{m:02d}:{int(s % 60):02d},{int((s % 1) * 1000):03d}"

def _merge(segs, work):
    rnd, cur = 0, list(segs)
    while len(cur) > 1:
        nxt = []
        for i in range(0, len(cur), 2):
            if i + 1 == len(cur):
                nxt.append(cur[i])
                continue
            out = work / f"m_{rnd}_{i}.mp4"
            off = max(0.5, _dur(cur[i]) - 1.0)
            subprocess.run([
                "ffmpeg", "-y", "-i", str(cur[i]), "-i", str(cur[i+1]),
                "-filter_complex", f"[0:v][1:v]xfade=transition={random.choice(XF)}:duration=1.0:offset={off:.2f}[v]",
                "-map", "[v]", "-an", "-c:v", "libx264", "-preset", "veryfast", "-crf", "18", "-pix_fmt", "yuv420p", str(out),
            ], check=True)
            nxt.append(out)
        cur, rnd = nxt, rnd + 1
    return cur[0]
def run():
    hp = Path("automation/history.json")
    hist = "Fontname=Noto Sans Devanagari,Fontsize=18,Bold=-1,BorderStyle=1,OutlineColour=\st = json.loads(hp.read_text()) if hp.exists() else {"topics": [], "clip_ids": []}H00000000,Outline=2,Shadow=1,MarginV=16"
    data = _plan(hist["topics"])
    work = Path("build_long")
    work.mkdir(exist_ok=True)
    shift_fx = work / "shift.wav"
    subprocess.run([
        "ffmpeg", "-y", "-f", "lavfi", "-i", "anoisesrc=color=pink:r=44100", "-t", "0.35", "-ac", "1",
        "-af", "lowpass=f=650,afade=t=in:st=0:d=0.10,afade=t=out:st=0.12:d=0.23,volume=0.22", str(shift_fx),
    ], check=True)
    bed = Path("automation/assets/bgm.mp3")
    if not bed.exists():
        bed = work / "bed.wav"
        subprocess.run(["ffmpeg", "-y", "-f", "lavfi", "-i", "anoisesrc=color=brown:r=44100", "-t", "600", "-ac", "1", "-af", "lowpass=f=140,volume=0.12", str(bed)], check=True)
    used, segs, auds, subs, cur, cut = set(hist["clip_ids"]), [], [], [], 0.0, 0
    fbs = data.get("fallback_queries", [])
    for i, sc in enumerate(data["scenes"][:8]):
        w0 = work / f"w{i}.wav"
        _rohan(sc["narration"], w0)
        sd = _dur(w0)
        n = 3 if sd > 24 else 2
        cd, ws = sd / n, sc["narration"].split()
        step = max(1, math.ceil(len(ws) / n))
        for j in range(n):
            raw_c, chunk_w = work / f"r{i}_{j}.wav", work / f"a{i}_{j}.wav"
            subprocess.run(["ffmpeg", "-y", "-ss", f"{j*cd:.2f}", "-t", f"{cd:.2f}", "-i", str(w0), str(raw_c)], check=True)
            if j == 0 and i > 0:
                subprocess.run(["ffmpeg", "-y", "-i", str(raw_c), "-i", str(shift_fx), "-filter_complex", "[0:a][1:a]amix=inputs=2:duration=first:normalize=0[a]", "-map", "[a]", str(chunk_w)], check=True)
            else:
                chunk_w = raw_c
            mp4, vd = work / f"v{i}_{j}.mp4", cd + (1.0 if cut > 0 else 0.0)
            if j == 0 and sc.get("stat"):
                make_card(sc["stat"], sc.get("headline", ""), vd, mp4)
            else:
                cid = fetch_wide(sc["visual"], used, vd, mp4, sc.get("entity", "") if j == 1 else "", data.get("subject", ""), fbs, cut % 2 == 0, sc.get("headline", ""))
                if cid:
                    used.add(cid)
                    hist["clip_ids"].append(cid)
            segs.append(mp4)
            auds.append(chunk_w)
            bws = ws[j*step:(j+1)*step]
            half = max(1, math.ceil(len(bws) / 2))
            for q_idx, part in enumerate((bws[:half], bws[half:])):
                if part:
                    subs.append((cur + q_idx * (cd / 2), cur + (q_idx + 1) * (cd / 2), " ".join(part)))
            cur += cd
            cut += 1
    vid = _merge(segs, work)
    (work / "a.txt").write_text("\n".join(f"file '{p.name}'" for p in auds))
    (work / "cap.srt").write_text("\n".join(f"{i}\n{_ts(a)} --> {_ts(b)}\n{tx}\n" for i, (a, b, tx) in enumerate(subs, 1)), encoding="utf-8")
    subprocess.run(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(work / "a.txt"), "-c:a", "aac", str(work / "vox.m4a")], check=True)
    st = "Fontname=Noto Sans Devanagari,Fontsize=18,Bold=-1,BorderStyle=1,OutlineColour=\st = "Fontname=Noto Sans Devanagari,Fontsize=44,Bold=-1,ScaleX=100,Spacing=0,BorderStyle=1,OutlineColour=&HFF000000,BackColour=&H90000000,Outline=4,Shadow=2,MarginV=48"H00000000,Outline=2,Shadow=1,MarginV=16"
    fc = "[1:a]asplit=2[v1][v2];[2:a][v2]sidechaincompress=threshold=0.02:ratio=6:attack=40:release=350[bg];[v1][bg]amix=inputs=2:duration=first:normalize=0[a]"
    final = work / "long.mp4"
    subprocess.run([
        "ffmpeg", "-y", "-i", str(vid), "-i", str(work / "vox.m4a"), "-stream_loop", "-1", "-i", str(bed),
        "-vf", f"subtitles={work}/cap.srt:force_style='{st}'",
        "-filter_complex", fc,
        "-map", "0:v", "-map", "[a]", "-c:v", "libx264", "-preset", "fast", "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest", str(final),
    ], check=True)
    thumb = work / "thumb.jpg"
    make_wide_thumb(segs[1] if len(segs) > 1 else segs[0], data["thumb_text"], thumb, data.get("subject", ""))
    tags = [t for t in data.get("tags", [])[:12] if "short" not in t.lower()]
    hs = " ".join("#" + re.sub(r"\W+", "", t) for t in ([data.get("subject", "")] + tags)[:5] if re.sub(r"\W+", "", t))
    desc = f"{data['description']}\n\n{hs}".strip()
    creds = Credentials(None, refresh_token=os.environ["YT_REFRESH_TOKEN"], token_uri="https://oauth2.googleapis.com/token", client_id=os.environ["YT_CLIENT_ID"], client_secret=os.environ["YT_CLIENT_SECRET"])
    yt = build("youtube", "v3", credentials=creds)
    res = yt.videos().insert(part="snippet,status", body={
        "snippet": {"title": data["title"][:95], "description": desc, "tags": tags, "categoryId": "27"},
        "status": {"privacyStatus": "public", "selfDeclaredMadeForKids": False},
    }, media_body=MediaFileUpload(str(final), chunksize=-1, resumable=True)).execute()
    vid_id = res["id"]
    for _ in range(18):
        if yt.videos().list(part="processingDetails", id=vid_id).execute()["items"][0]["processingDetails"]["processingStatus"] == "succeeded":
            break
        time.sleep(10)
    yt.thumbnails().set(videoId=vid_id, media_body=MediaFileUpload(str(thumb))).execute()
    hist["topics"].append(data["topic"])
    hist["clip_ids"] = hist["clip_ids"][-300:]
    hp.write_text(json.dumps(hist, ensure_ascii=False, indent=2))

if __name__ == "__main__":
    run()
