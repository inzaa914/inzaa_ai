import os, json, base64, wave, random, asyncio, urllib.parse, subprocess, requests
import numpy as np
from PIL import Image, ImageDraw

LANG = os.getenv("LANG_MODE", "en").lower()
FORMAT = os.getenv("FORMAT_MODE", "short").lower()
PIXABAY_KEY = os.getenv("PIXABAY_KEY", "").strip()
LLM_KEY = os.getenv("LLM_API_KEY", "").strip()

WORK_DIR = "build_kids"
os.makedirs(WORK_DIR, exist_ok=True)
HIST_FILE = "scripts/kids/history.json"
OUT_VIDEO, OUT_THUMB, OUT_META = "output_video.mp4", "output_thumb.jpg", "video_meta.json"
W, H = (1080, 1920) if FORMAT == "short" else (1920, 1080)
FPS = 24

THEMES = [
    "Space Rocket & Dancing Planets", "Jungle Express Train Ride", "Friendly Rainbow Dinosaur",
    "Little Talking Robot Friend", "Paper Boat in Monsoon Rain", "Magical Ice Cream Castle",
    "Dancing Penguins on Ice", "Flying Magic Carpet", "Picnic on the Moon",
    "Underwater Mermaids & Octopus", "Brave Little Red Firetruck", "Busy Honeybee & Sunflowers",
    "Superhero Puppy Adventure", "Bouncing Jungle Monkeys", "Glowing Firefly Forest",
    "Color-Changing Chameleon", "Cloudy Sky Balloon Ride", "Happy Singing Guitar Bear",
]

FALLBACK = {
    "en": [
        {
            "title": "Rocket Ride to Mars | 3D Musical Story",
            "lines": [
                ("Zoom goes the rocket up so high,", "3d cartoon rocket space"),
                ("Waving at planets passing by!", "3d cartoon planets smiling"),
                ("Red Mars winks and starts to spin,", "3d cartoon astronaut dancing"),
                ("Let the cosmic dance begin!", "3d cartoon stars galaxy"),
                ("Floating in zero gravity fun,", "3d cartoon spaceship colorful"),
                ("Zooming back home before the sun!", "3d cartoon earth sunrise"),
            ],
        },
    ],
    "hi": [
        {
            "title": "जंगल की रेलगाड़ी | 3D Hindi Musical Story",
            "lines": [
                ("छुक-छुक करती आई रेल,", "3d cartoon train jungle"),
                ("हाथी भालू का देखो खेल!", "3d cartoon elephant bear"),
                ("बंदर मामा बजाएं सीटी,", "3d cartoon monkey smiling"),
                ("हिरण नाचे मीठी-मीठी!", "3d cartoon deer forest"),
                ("रंग-बिरंगे गुब्बारे उड़ें,", "3d cartoon balloons sky"),
                ("सब मिलकर खुशियों से जुड़ें!", "3d cartoon animals party"),
            ],
        },
    ],
}

def load_history():
    if os.path.exists(HIST_FILE):
        try:
            return json.load(open(HIST_FILE, "r", encoding="utf-8"))
        except Exception:
            pass
    return []

def save_history(title):
    hist = load_history()
    hist.append(title)
    json.dump(hist[-40:], open(HIST_FILE, "w", encoding="utf-8"), ensure_ascii=False, indent=2)

def get_rhyme_plan():
    n = 6 if FORMAT == "short" else 14
    used = load_history()
    avail = [t for t in THEMES if t not in used[-15:]] or THEMES
    theme = random.choice(avail)
    if LLM_KEY:
        ln = "Hindi (Devanagari)" if LANG == "hi" else "English"
        prompt = (
            f"Write a brand-new, super catchy, modern rhythmic song/poem in {ln} about '{theme}' "
            f"with exactly {n} short singable lines. Avoid generic old rhymes and avoid: {used[-15:]}. "
            f'Return ONLY valid JSON: {{"title": "catchy title (no Kids/Nursery word)", '
            f'"lines": [["singable line", "3-word 3D Pixar cartoon scene description in English"], ...]}}'
        )
        models = ("gemini-2.5-flash", "gemini-3.5-flash-lite", "gemini-3.6-flash", "gemini-3.8-flash")
        for m in models:
            try:
                r = requests.post(
                    f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent",
                    params={"key": LLM_KEY},
                    json={"contents": [{"parts": [{"text": prompt}]}],
                          "generationConfig": {"responseMimeType": "application/json"}},
                    timeout=35,
                )
                if r.status_code == 200:
                    txt = r.json()["candidates"][0]["content"]["parts"][0]["text"]
                    d = json.loads(txt)
                    if len(d.get("lines", [])) >= 4:
                        print(f"Generated fresh rhyme via {m}: {d['title']}")
                        return d
                else:
                    print(f"Model {m} HTTP {r.status_code}: {r.text[:160]}")
            except Exception as e:
                print(f"Model {m} err:", e)

    c = random.choice(FALLBACK[LANG])
    lines = list(c["lines"])
    if FORMAT == "long":
        lines = lines + lines[:4] + lines[-2:]
    return {"title": c["title"], "lines": lines}

def try_acestep(lyrics, dur):
    try:
        from gradio_client import Client
        client = Client("ACE-Step/Ace-Step-v1.5")
        style = ("upbeat acoustic pop song, clear adult female vocal, guitar, glockenspiel, 120 bpm"
                 if LANG == "en" else
                 "upbeat acoustic pop song, clear adult male vocal, guitar, glockenspiel, 120 bpm")
        res = client.predict(audio_duration=float(dur), prompt=style, lyrics=lyrics, api_name="/__call__")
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
        tone = (0.7 * np.sin(2 * np.pi * f * t) + 0.25 * np.sin(4 * np.pi * f * t)) * np.minimum(1.0, t / 0.01) * np.exp(-t * 4.5) * 0.20
        end = min(n, i0 + ln)
        audio[i0:end] += tone[:end - i0]
        t_pos += 0.5
        idx += 1
    with wave.open(path, "w") as wf:
        wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(sr)
        wf.writeframes((np.clip(audio, -0.9, 0.9) * 32767).astype(np.int16).tobytes())

async def build_tts(lines, out_wav):
    import edge_tts
    voice = "hi-IN-MadhurNeural" if LANG == "hi" else "en-US-AvaMultilingualNeural"
    tts_mp3 = os.path.join(WORK_DIR, "tts.mp3")
    await edge_tts.Communicate(" ... ".join([x[0] for x in lines]), voice=voice, pitch="+0Hz", rate="+0%").save(tts_mp3)
    dur = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", tts_mp3]).decode())
    mel = os.path.join(WORK_DIR, "mel.wav")
    synth_melody(mel, dur + 1.5)
    subprocess.run(["ffmpeg", "-y", "-i", tts_mp3, "-i", mel, "-filter_complex", "[0:a]volume=1.15[v];[1:a]volume=0.40[m];[v][m]amix=inputs=2:duration=longest", out_wav], check=True)
    return dur + 1.0

def draw_cartoon_scene(path, seed):
    rng = random.Random(seed)
    palettes = [((30, 144, 255), (135, 206, 250), (60, 179, 113)), ((25, 35, 105), (72, 61, 139), (46, 139, 87)), ((255, 160, 90), (255, 220, 140), (70, 180, 100))]
    top_c, mid_c, hill_c = palettes[seed % len(palettes)]
    im = Image.new("RGB", (W, H), top_c)
    d = ImageDraw.Draw(im)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=(int(top_c[0]*(1-t)+mid_c[0]*t), int(top_c[1]*(1-t)+mid_c[1]*t), int(top_c[2]*(1-t)+mid_c[2]*t)))
    cx, cy = int(W * 0.72), int(H * 0.22)
    d.ellipse([cx - 110, cy - 110, cx + 110, cy + 110], fill=(255, 225, 75))
    for _ in range(18):
        sx, sy, sr = rng.randint(40, W - 40), rng.randint(60, int(H * 0.6)), rng.randint(8, 22)
        d.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=(255, 255, 210))
    d.ellipse([-200, int(H * 0.72), W + 200, H + 300], fill=hill_c)
    im.save(path)

def try_gemini_image(query, out_path):
    if not LLM_KEY:
        return False
    try:
        url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash-exp-image-generation:generateContent?key={LLM_KEY}"
        payload = {"contents": [{"parts": [{"text": f"Vibrant 3D Pixar-style cartoon animated character scene for: {query}. Cute, colorful, high detail, no text."}]}], "generationConfig": {"responseModalities": ["IMAGE", "TEXT"]}}
        r = requests.post(url, json=payload, timeout=40).json()
        for part in r.get("candidates", [{}])[0].get("content", {}).get("parts", []):
            if "inlineData" in part:
                open(out_path, "wb").write(base64.b64decode(part["inlineData"]["data"]))
                return True
    except Exception as e:
        print("Gemini img fallback:", e)
    return False

def fetch_clip(query, i, dur):
    out = os.path.join(WORK_DIR, f"c_{i}.mp4")
    # Alternate between Pixabay 3D cartoon animation videos & Pollinations 3D Pixar scenes for rich 3D cartoon mix
    if PIXABAY_KEY and i % 2 == 0:
        for q in [f"{query} cartoon", "3d cartoon", "cartoon animal", "cute animation", "fairy tale animation"]:
            try:
                url = f"https://pixabay.com/api/videos/?key={PIXABAY_KEY}&q={urllib.parse.quote(q)}&video_type=animation&per_page=10&safesearch=true"
                hits = requests.get(url, timeout=15).json().get("hits", [])
                if hits:
                    pick = random.choice(hits[:6])
                    v_url = pick["videos"].get("medium", pick["videos"]["small"])["url"]
                    raw = os.path.join(WORK_DIR, f"r_{i}.mp4")
                    open(raw, "wb").write(requests.get(v_url, timeout=30).content)
                    subprocess.run(["ffmpeg", "-y", "-stream_loop", "-1", "-i", raw, "-t", f"{dur:.2f}", "-vf", f"scale={W}:{H}:force_original_aspect_ratio=increase,crop={W}:{H},fps={FPS}", "-an", "-c:v", "libx264", "-preset", "fast", "-pix_fmt", "yuv420p", out], check=True)
                    return out
            except Exception as e:
                print("Pixabay video try:", q, e)

    img = os.path.join(WORK_DIR, f"im_{i}.jpg")
    got_img = False
    pw, ph = (720, 1280) if FORMAT == "short" else (1280, 720)
    try:
        seed = random.randint(1, 999999)
        p_url = f"https://image.pollinations.ai/prompt/{urllib.parse.quote('3D Pixar Disney cartoon animation, cute characters, ' + query + ', vibrant colorful lighting, no text')}?width={pw}&height={ph}&seed={seed}&nologo=true"
        r = requests.get(p_url, timeout=45)
        if r.status_code == 200 and len(r.content) > 5000:
            open(img, "wb").write(r.content)
            got_img = True
    except Exception:
        pass
    if not got_img:
        got_img = try_gemini_image(query, img)
    if not got_img and PIXABAY_KEY:
        for q in [f"{query} cartoon", "3d cartoon", "cute animal illustration"]:
            try:
                hits = requests.get(f"https://pixabay.com/api/?key={PIXABAY_KEY}&q={urllib.parse.quote(q)}&image_type=illustration&per_page=8&safesearch=true", timeout=15).json().get("hits", [])
                if hits:
                    open(img, "wb").write(requests.get(random.choice(hits[:5])["largeImageURL"], timeout=25).content)
                    got_img = True
                    break
            except Exception:
                pass
    if not got_img:
        draw_cartoon_scene(img, i)

    fr = max(24, int(dur * FPS))
    subprocess.run(["ffmpeg", "-y", "-loop", "1", "-i", img, "-vf", f"scale={W}:{H}:force_original_aspect_ratio=increase,crop={W}:{H},zoompan=z='min(zoom+0.0014,1.16)':d={fr}:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s={W}x{H}:fps={FPS}", "-t", f"{dur:.2f}", "-c:v", "libx264", "-preset", "fast", "-pix_fmt", "yuv420p", out], check=True)
    return out

def write_ass(lines, dur, path):
    fn = "Noto Sans Devanagari" if LANG == "hi" else "DejaVu Sans"
    fs, mv = (56, 480) if FORMAT == "short" else (50, 85)
    hdr = f"[Script Info]\nScriptType: v4.00+\nPlayResX: {W}\nPlayResY: {H}\n\n[V4+ Styles]\nFormat: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\nStyle: Main,{fn},{fs},&H003CE6FF,&H00FFFFFF,&H00000000,&H99000000,-1,0,0,0,100,100,0,0,1,5,2,2,45,45,{mv},1\n\n[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n"
    fmt = lambda s: f"{int(s//3600)}:{int((s%3600)//60):02d}:{s%60:05.2f}"
    step = dur / len(lines)
    ev = [f"Dialogue: 0,{fmt(i*step)},{fmt((i+1)*step)},Main,,0,0,0,,{l[0]}" for i, l in enumerate(lines)]
    open(path, "w", encoding="utf-8").write(hdr + "\n".join(ev))

def main():
    plan = get_rhyme_plan()
    save_history(plan["title"])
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
    subprocess.run(["ffmpeg", "-y", "-i", raw, "-i", wav, "-vf", f"ass={ass}", "-map", "0:v:0", "-map", "1:a:0", "-c:v", "libx264", "-preset", "fast", "-crf", "17", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", OUT_VIDEO], check=True)
    subprocess.run(["ffmpeg", "-y", "-ss", "2", "-i", OUT_VIDEO, "-vframes", "1", "-vf", "scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,eq=contrast=1.08:saturation=1.18", "-q:v", "2", OUT_THUMB], check=True)
    desc = (
        f"✨🎬 {plan['title']} 🎧🎵\n\n"
        f"🌟 Lyrics / बोल:\n{ltxt}\n\n"
        f"🌈 3D Animated Music & Rhythmic Storytelling for Everyone 🚀🔥\n"
        f"#3DAnimation #MusicVideo #RhythmicPoetry #AnimatedStory #HindiSong #EnglishSong"
    )
    json.dump({
        "title": f"{plan['title']} {'#shorts' if FORMAT=='short' else ''}".strip()[:100],
        "description": desc,
        "tags": ["3d animation", "music video", "animated story", "rhythmic poetry", "hindi song" if LANG=="hi" else "english song"],
        "is_short": FORMAT == "short"
    }, open(OUT_META, "w", encoding="utf-8"), ensure_ascii=False, indent=2)

if __name__ == "__main__":
    main()
