import os, json, wave, random, asyncio, urllib.parse, subprocess, requests
import numpy as np
from PIL import Image

LANG = os.getenv("LANG_MODE", "en").lower()
FORMAT = os.getenv("FORMAT_MODE", "short").lower()
PIXABAY_KEY = os.getenv("PIXABAY_KEY", "").strip()
LLM_KEY = os.getenv("LLM_API_KEY", "").strip()

WORK_DIR = "build_kids"
os.makedirs(WORK_DIR, exist_ok=True)
OUT_VIDEO, OUT_THUMB, OUT_META = "output_video.mp4", "output_thumb.jpg", "video_meta.json"
W, H = (1080, 1920) if FORMAT == "short" else (1920, 1080)
FPS = 24

FALLBACK = {
    "en": [
        {
            "title": "Happy Sunny Day Song | Kids Rhymes",
            "lines": [
                ("Clap your hands and jump up high,", "happy kids jumping cartoon animation"),
                ("Wave hello to the bright blue sky!", "smiling yellow sun cartoon sky"),
                ("Little birdies sing a sweet tune,", "colorful cartoon bird singing tree"),
                ("Dancing all morning until afternoon!", "cute animals dancing forest cartoon"),
                ("Count one two three, laugh and play,", "colorful numbers kids cartoon animation"),
                ("Smile so bright, it's a happy day!", "children laughing colorful park cartoon"),
            ],
        },
        {
            "title": "Twinkle Little Star | Bedtime Kids Song",
            "lines": [
                ("Twinkle twinkle little golden star,", "glowing cartoon star night sky"),
                ("Shining brightly from up so far!", "cute moon and stars cartoon animation"),
                ("Soft white clouds go floating by,", "fluffy clouds night sky animation"),
                ("Fireflies dance and blink up high!", "glowing fireflies forest cartoon"),
                ("Close your eyes and dream so sweet,", "cute sleeping bunny cartoon night"),
                ("Stars will guard you while you sleep!", "magical starry sky cartoon kids"),
            ],
        },
    ],
    "hi": [
        {
            "title": "चंदा मामा और तारे | Hindi Kids Rhyme",
            "lines": [
                ("चंदा मामा दूर के, पुए पकाएं बूर के!", "cute smiling moon night sky cartoon"),
                ("टिम-टिम करते प्यारे तारे,", "twinkling cartoon stars night animation"),
                ("लगते सबको सबसे न्यारे!", "happy kids looking at stars cartoon"),
                ("चिड़िया बोली चीं-चीं-चीं,", "colorful cartoon bird singing on branch"),
                ("तितली नाची झूम-झूम के!", "colorful butterflies flying flowers cartoon"),
                ("आओ मिलकर गाएं गीत, बन जाएं सब मीत!", "happy children dancing park cartoon"),
            ],
        },
        {
            "title": "मछली और बारिश | Hindi Kids Rhymes",
            "lines": [
                ("नीले पानी में मछली तैरती,", "cute colorful cartoon fish swimming water"),
                ("बुलबुले उड़ाके खुशियां बिखेरती!", "underwater bubbles cartoon animation"),
                ("रिमझिम बारिश छम-छम आई,", "cute kids with umbrella rain cartoon"),
                ("मेंढक बोला टर्र-टर्र भाई!", "cute green cartoon frog jumping pond"),
                ("इंद्रधनुष के सातों रंग,", "colorful rainbow sky clouds cartoon"),
                ("नाचो गाओ सबके संग!", "children dancing under rainbow cartoon"),
            ],
        },
    ],
}

def get_rhyme_plan():
    n = 6 if FORMAT == "short" else 14
    if LLM_KEY:
        try:
            ln = "Hindi (Devanagari)" if LANG == "hi" else "English"
            p = f'Write a cheerful kids rhyme in {ln} with {n} short lines. Return ONLY JSON: {{"title":"...","lines":[["lyric","english 3D cartoon query"]]}}'
            r = requests.post(f"https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key={LLM_KEY}",
                              json={"contents": [{"parts": [{"text": p}]}]}, timeout=25)
            txt = r.json()["candidates"][0]["content"]["parts"][0]["text"].strip().strip("`").removeprefix("json").strip()
            d = json.loads(txt)
            if len(d.get("lines", [])) >= 4:
                return d
        except Exception as e:
            print("LLM fallback:", e)
    c = random.choice(FALLBACK[LANG])
    lines = list(c["lines"])
    if FORMAT == "long":
        lines = lines + lines[:4] + lines[-2:]
    return {"title": c["title"], "lines": lines}

def try_acestep(lyrics, dur):
    try:
        from gradio_client import Client
        client = Client("ACE-Step/Ace-Step-v1.5")
        res = client.predict(audio_duration=float(dur), prompt="cheerful kids nursery rhyme, playful vocals, ukulele, glockenspiel, 120 bpm", lyrics=lyrics, api_name="/__call__")
        f = res[0] if isinstance(res, (list, tuple)) else res
        if f and os.path.exists(str(f)):
            out = os.path.join(WORK_DIR, "song.wav")
            subprocess.run(["ffmpeg", "-y", "-i", str(f), out], check=True)
            return out
    except Exception as e:
        print("ACE-Step fallback:", e)
    return None

def synth_melody(path, dur):
    sr, n = 44100, int(44100 * dur)
    audio = np.zeros(n, dtype=np.float64)
    scale = [72, 74, 76, 79, 81, 79, 76, 74]
    t_pos, idx = 0.0, 0
    while t_pos < dur - 0.3:
        f = 440.0 * (2.0 ** ((scale[idx % 8] - 69) / 12.0))
        i0, ln = int(t_pos * sr), int(0.42 * sr)
        t = np.arange(ln) / sr
        tone = (0.7 * np.sin(2 * np.pi * f * t) + 0.25 * np.sin(4 * np.pi * f * t)) * np.minimum(1.0, t / 0.01) * np.exp(-t * 4.5) * 0.22
        end = min(n, i0 + ln)
        audio[i0:end] += tone[:end - i0]
        t_pos += 0.5
        idx += 1
    with wave.open(path, "w") as wf:
        wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(sr)
        wf.writeframes((np.clip(audio, -0.9, 0.9) * 32767).astype(np.int16).tobytes())

async def build_tts(lines, out_wav):
    import edge_tts
    voice = "hi-IN-SwaraNeural" if LANG == "hi" else "en-US-AnaNeural"
    tts_mp3 = os.path.join(WORK_DIR, "tts.mp3")
    await edge_tts.Communicate(" ... ".join([x[0] for x in lines]), voice=voice, pitch="+12Hz", rate="+5%").save(tts_mp3)
    dur = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", tts_mp3]).decode())
    mel = os.path.join(WORK_DIR, "mel.wav")
    synth_melody(mel, dur + 1.5)
    subprocess.run(["ffmpeg", "-y", "-i", tts_mp3, "-i", mel, "-filter_complex", "[0:a]volume=1.15[v];[1:a]volume=0.45[m];[v][m]amix=inputs=2:duration=longest", out_wav], check=True)
    return dur + 1.0

def fetch_clip(query, i, dur):
    out = os.path.join(WORK_DIR, f"c_{i}.mp4")
    if PIXABAY_KEY:
        try:
            hits = requests.get(f"https://pixabay.com/api/videos/?key={PIXABAY_KEY}&q={urllib.parse.quote(query)}&per_page=5&safesearch=true", timeout=15).json().get("hits", [])
            if hits:
                raw = os.path.join(WORK_DIR, f"r_{i}.mp4")
                open(raw, "wb").write(requests.get(random.choice(hits[:3])["videos"]["medium"]["url"], timeout=30).content)
                subprocess.run(["ffmpeg", "-y", "-stream_loop", "-1", "-i", raw, "-t", f"{dur:.2f}", "-vf", f"scale={W}:{H}:force_original_aspect_ratio=increase,crop={W}:{H},fps={FPS}", "-an", "-c:v", "libx264", "-preset", "fast", "-pix_fmt", "yuv420p", out], check=True)
                return out
        except Exception as e:
            print("Pixabay fallback:", e)
    img = os.path.join(WORK_DIR, f"im_{i}.jpg")
    try:
        r = requests.get(f"https://image.pollinations.ai/prompt/{urllib.parse.quote('Vibrant 3D Pixar cartoon, ' + query + ', no text')}?width={W}&height={H}&nologo=true", timeout=45)
        if r.status_code == 200 and len(r.content) > 5000:
            open(img, "wb").write(r.content)
        else:
            raise RuntimeError("img")
    except Exception:
        Image.new("RGB", (W, H), (50, 120, 220)).save(img)
    fr = max(24, int(dur * FPS))
    subprocess.run(["ffmpeg", "-y", "-loop", "1", "-i", img, "-vf", f"zoompan=z='min(zoom+0.0012,1.15)':d={fr}:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s={W}x{H}:fps={FPS}", "-t", f"{dur:.2f}", "-c:v", "libx264", "-preset", "fast", "-pix_fmt", "yuv420p", out], check=True)
    return out

def write_ass(lines, dur, path):
    fn = "Noto Sans Devanagari" if LANG == "hi" else "DejaVu Sans"
    fs, mv = (54, 240) if FORMAT == "short" else (48, 70)
    hdr = f"[Script Info]\nScriptType: v4.00+\nPlayResX: {W}\nPlayResY: {H}\n\n[V4+ Styles]\nFormat: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\nStyle: Kids,{fn},{fs},&H004BFF,&H00FFFFFF,&H00000000,&H80000000,-1,0,0,0,100,100,0,0,1,4,2,2,40,40,{mv},1\n\n[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n"
    fmt = lambda s: f"{int(s//3600)}:{int((s%3600)//60):02d}:{s%60:05.2f}"
    step = dur / len(lines)
    ev = [f"Dialogue: 0,{fmt(i*step)},{fmt((i+1)*step)},Kids,,0,0,0,,{l[0]}" for i, l in enumerate(lines)]
    open(path, "w", encoding="utf-8").write(hdr + "\n".join(ev))

def main():
    plan = get_rhyme_plan()
    lines = plan["lines"]
    ltxt = "\n".join([x[0] for x in lines])
    wav = try_acestep(ltxt, 40.0 if FORMAT == "short" else 110.0)
    if wav:
        dur = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", wav]).decode())
    else:
        wav = os.path.join(WORK_DIR, "fb.wav")
        dur = asyncio.run(build_tts(lines, wav))
    clips = [fetch_clip(x[1], i, dur / len(lines)) for i, x in enumerate(lines)]
    ctxt = os.path.join(WORK_DIR, "concat.txt")
    open(ctxt, "w").write("\n".join([f"file '{os.path.abspath(c)}'" for c in clips]))
    raw = os.path.join(WORK_DIR, "raw.mp4")
    subprocess.run(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", ctxt, "-c", "copy", raw], check=True)
    ass = os.path.join(WORK_DIR, "lyr.ass")
    write_ass(lines, dur, ass)
    subprocess.run(["ffmpeg", "-y", "-i", raw, "-i", wav, "-vf", f"ass={ass}", "-map", "0:v:0", "-map", "1:a:0", "-c:v", "libx264", "-preset", "fast", "-crf", "19", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", OUT_VIDEO], check=True)
    subprocess.run(["ffmpeg", "-y", "-ss", "2", "-i", OUT_VIDEO, "-vframes", "1", "-vf", "scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720", OUT_THUMB], check=True)
    json.dump({"title": f"{plan['title']} {'#shorts' if FORMAT=='short' else ''}".strip()[:100], "description": f"{plan['title']}\n\n{ltxt}\n\n#KidsRhymes #NurseryRhymes", "tags": ["kids rhymes", "nursery rhymes"], "is_short": FORMAT == "short"}, open(OUT_META, "w", encoding="utf-8"), ensure_ascii=False, indent=2)

if __name__ == "__main__":
    main()
