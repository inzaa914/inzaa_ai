import os, json, base64, wave, random, asyncio, urllib.parse, subprocess, requests
import numpy as np
from PIL import Image, ImageDraw

LANG = "en"
FORMAT = os.getenv("FORMAT_MODE", "short").lower()
PIXABAY_KEY = os.getenv("PIXABAY_KEY", "").strip()
LLM_KEY = os.getenv("LLM_API_KEY", "").strip()

WORK_DIR = "build_kids"
os.makedirs(WORK_DIR, exist_ok=True)
HIST_FILE = "scripts/kids/history.json"
OUT_VIDEO, OUT_THUMB, OUT_META = "output_video.mp4", "output_thumb.jpg", "video_meta.json"
W, H = (1080, 1920) if FORMAT == "short" else (1920, 1080)
FPS = 24

SHORT_THEMES = [
    "Stoic Wisdom on Letting Go of What You Cannot Control",
    "Dark Psychology Truths About Silent Strength",
    "Life-Changing Rules for Self-Respect and Inner Peace",
    "Why Disciplined Minds Never Announce Their Next Move",
    "Deep Truths About Time, Focus, and Real Loyalty",
    "Emotional Mastery: How Calm People Win Every Room",
]

LONG_THEMES = [
    "The Psychology of Why Humans Sabotage Their Own Success",
    "The Mysterious Voynich Manuscript Nobody Can Decode",
    "How Ancient Stoics Built Unbreakable Mental Strength",
    "The Hidden Science of How Sleep Rewires Your Brain",
    "Deep Ocean Mysteries: What Lives Below 10,000 Meters",
    "Why Time Feels Faster as You Get Older: Brain Science",
    "The Lost City of Petra and Its Forgotten Engineers",
    "The Untold Story Behind Nikola Tesla's Boldest Ideas",
]

FALLBACK_SHORT = {
    "title": "5 Silent Rules That Change Your Life Forever",
    "lines": [
        ("Never explain your goals to people who only watch your delays.", "lone silhouette standing on misty mountain peak at golden hour, cinematic moody lighting"),
        ("Peace begins the moment you stop arguing with someone committed to misunderstanding you.", "calm dark ocean waves under silver moonlight, dramatic atmospheric photography"),
        ("Discipline is choosing what you want most over what you want right now.", "focused person walking alone in rain-slicked neon city street at night"),
        ("When you protect your energy, you stop losing battles that never mattered.", "ancient stone library bathed in warm golden sunbeams, dust motes in air"),
        ("Grow in silence, and let your consistency make all the noise.", "dramatic desert canyon at sunrise with glowing amber sky"),
        ("The strongest mind is the one that stays gentle even after hard storms.", "minimalist dark portrait of a calm thinker beside glowing window light"),
    ],
}

FALLBACK_LONG = {
    "title": "Why Time Feels Faster as You Get Older | Brain Documentary",
    "lines": [
        ("Have you ever noticed how a single childhood summer felt endless, yet an entire adult year vanishes in a blink?", "vintage hourglass glowing with golden sand in dark atmospheric studio"),
        ("Neuroscientists say this isn't just nostalgia—it is a real illusion built by how your brain records memory.", "glowing blue human brain neural pathways in deep space dark background"),
        ("When you are young, almost every experience is brand new, forcing your brain to capture dense, detailed snapshots.", "childhood bicycle on sunlit empty countryside road, warm cinematic film grain"),
        ("New sights, new sounds, and unfamiliar places stretch your perception of time because your mind works overtime.", "bustling glowing city skyline at twilight from high aerial angle"),
        ("As you grow older, daily routines take over—same commute, same desk, same scrolling, same familiar walls.", "dimly lit modern office desk with warm lamp light at midnight"),
        ("Because your brain already knows the pattern, it stops recording fresh frames and compresses the hours together.", "abstract spiral clock melting into soft dark mist, cinematic surreal art"),
        ("Psychologists call this the Holiday Paradox: routine weeks fly by while in motion, yet look tiny in hindsight.", "train speeding through snowy pine forest at dusk, motion blur"),
        ("Meanwhile, a three-day trip to a new country feels longer in memory than an entire month at home.", "traveler looking out over dramatic mountain valley and clouds"),
        ("Even our internal biological clock slows slightly with age, making external minutes appear to race ahead.", "macro close-up of antique brass pocket watch gears turning"),
        ("The good news is you can hack this clock back—simply by breaking autopilot and seeking novelty.", "person opening wooden door into bright sunlit forest trail"),
        ("Learn an unfamiliar skill, take a different route, or travel somewhere your brain cannot predict.", "winding coastal cliff road overlooking deep turquoise ocean"),
        ("Every new memory you force your brain to write literally expands how long your life feels.", "starry night milky way over quiet glowing lake reflection"),
    ],
}

def load_history():
    try:
        return json.load(open(HIST_FILE, "r", encoding="utf-8")) if os.path.exists(HIST_FILE) else []
    except Exception:
        return []

def save_history(t):
    h = load_history(); h.append(t)
    json.dump(h[-40:], open(HIST_FILE, "w", encoding="utf-8"), ensure_ascii=False, indent=2)

def get_rhyme_plan():
    used = load_history()
    if FORMAT == "short":
        pool = SHORT_THEMES
        theme = random.choice([t for t in pool if t not in used[-10:]] or pool)
        prompt = (
            f"Write a viral, deep, thought-provoking English Quotes Short for a global US/Europe audience on '{theme}'. "
            f"Write exactly 6 punchy, memorable quote lines (10-16 words each). Avoid: {used[-10:]}. "
            f'Return ONLY valid JSON: {{"title": "catchy viral English title (max 65 chars)", '
            f'"lines": [["quote line", "dramatic cinematic visual scene description in English, no text"], ...]}}'
        )
    else:
        pool = LONG_THEMES
        theme = random.choice([t for t in pool if t not in used[-10:]] or pool)
        prompt = (
            f"Write an engaging, high-retention English mini-documentary script for a global US/Europe audience about '{theme}'. "
            f"Write 14 clear, dramatic documentary narration segments (18-28 words each) with a strong hook, surprising facts, and memorable ending. "
            f"Avoid: {used[-10:]}. "
            f'Return ONLY valid JSON: {{"title": "intriguing documentary YouTube title (max 70 chars)", '
            f'"lines": [["narration segment", "cinematic documentary visual scene description in English, no text"], ...]}}'
        )
    if LLM_KEY:
        for m in ("gemini-3.6-flash", "gemini-3.8-flash", "gemini-3.5-flash-lite"):
            try:
                r = requests.post(
                    f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent",
                    params={"key": LLM_KEY},
                    json={"contents": [{"parts": [{"text": prompt}]}], "generationConfig": {"responseMimeType": "application/json"}},
                    timeout=40,
                )
                if r.status_code == 200:
                    d = json.loads(r.json()["candidates"][0]["content"]["parts"][0]["text"])
                    if len(d.get("lines", [])) >= 5:
                        print(f"{FORMAT.upper()} script via {m}: {d['title']}")
                        return d
            except Exception as e:
                print(f"Model {m} err:", e)
    return FALLBACK_SHORT if FORMAT == "short" else FALLBACK_LONG


def synth_melody(path, dur):
    cc0_tracks = [
        "https://freepd.com/music/Inspirational%20Outlook.mp3",
        "https://freepd.com/music/Deep%20Haze.mp3",
        "https://freepd.com/music/Study%20And%20Relax.mp3",
    ]
    for url in random.sample(cc0_tracks, len(cc0_tracks)):
        try:
            r = requests.get(url, timeout=20)
            if r.status_code == 200 and len(r.content) > 50000:
                mp3 = os.path.join(WORK_DIR, "cc0_bgm.mp3")
                open(mp3, "wb").write(r.content)
                subprocess.run(["ffmpeg", "-y", "-stream_loop", "-1", "-i", mp3, "-t", f"{dur:.2f}", path], check=True)
                print("CC0 Non-Copyright BGM loaded:", url)
                return
        except Exception:
            pass

    sr, n = 44100, int(44100 * dur)
    audio = np.zeros(n, dtype=np.float64)
    scale = [72, 74, 76, 79, 81, 79, 76, 74]
    bass_notes = [48, 53, 55, 48]
    rng = np.random.default_rng(42)
    t_pos, idx = 0.0, 0
    while t_pos < dur - 0.3:
        f = 440.0 * (2.0 ** ((scale[idx % 8] - 69) / 12.0))
        i0, ln = int(t_pos * sr), int(0.42 * sr)
        t = np.arange(ln) / sr
        tone = (0.65 * np.sin(2*np.pi*f*t) + 0.25 * np.sin(4*np.pi*f*t)) * np.minimum(1.0, t/0.01) * np.exp(-t*4.2) * 0.22
        end = min(n, i0 + ln)
        audio[i0:end] += tone[:end - i0]
        if idx % 2 == 0:
            bf = 440.0 * (2.0 ** ((bass_notes[(idx // 2) % 4] - 69) / 12.0))
            bln = int(0.85 * sr)
            bt = np.arange(bln) / sr
            btone = np.sin(2*np.pi*bf*bt) * np.minimum(1.0, bt/0.02) * np.exp(-bt*1.8) * 0.16
            bend = min(n, i0 + bln)
            audio[i0:bend] += btone[:bend - i0]
        else:
            cln = int(0.05 * sr)
            ct = np.arange(cln) / sr
            clap = rng.normal(0, 1, cln) * np.exp(-ct * 55.0) * 0.04
            cend = min(n, i0 + cln)
            audio[i0:cend] += clap[:cend - i0]
        t_pos += 0.5
        idx += 1
    with wave.open(path, "w") as wf:
        wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(sr)
        wf.writeframes((np.clip(audio, -0.9, 0.9) * 32767).astype(np.int16).tobytes())

def build_zephyr_voice(lines, out_wav):
    if not LLM_KEY:
        return None
    try:
        tone = (
            "Speak in a calm, deep, warm, natural male human voice with confident dramatic pauses for these inspiring quotes: "
            if FORMAT == "short" else
            "Narrate in an engaging, clear, authoritative yet warm male documentary human voice with natural pacing: "
        )
        script_txt = tone + " ... ".join([x[0] for x in lines])
        url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-preview-tts:generateContent?key={LLM_KEY}"
        payload = {
            "contents": [{"parts": [{"text": script_txt}]}],
            "generationConfig": {
                "responseModalities": ["AUDIO"],
                "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": "Charon"}}}
            }
        }
        r = requests.post(url, json=payload, timeout=75).json()
        b64 = r["candidates"][0]["content"]["parts"][0]["inlineData"]["data"]
        pcm = base64.b64decode(b64)
        v_wav = os.path.join(WORK_DIR, "male_voice.wav")
        with wave.open(v_wav, "w") as wf:
            wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(24000)
            wf.writeframes(pcm)
        dur = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", v_wav]).decode())
        mel = os.path.join(WORK_DIR, "mel_z.wav")
        synth_melody(mel, dur + 1.5)
        subprocess.run(["ffmpeg", "-y", "-i", v_wav, "-i", mel, "-filter_complex", "[0:a]volume=1.25[v];[1:a]volume=0.18[m];[v][m]amix=inputs=2:duration=longest", out_wav], check=True)
        print("Male Voice (Charon) OK, dur:", dur)
        return dur + 1.0
    except Exception as e:
        print("Male TTS fallback:", e)
        return None

async def build_tts(lines, out_wav):
    import edge_tts
    tts_mp3 = os.path.join(WORK_DIR, "tts.mp3")
    await edge_tts.Communicate(" ... ".join([x[0] for x in lines]), voice="en-US-AndrewMultilingualNeural", pitch="-2Hz", rate="-3%").save(tts_mp3)
    dur = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", tts_mp3]).decode())
    mel = os.path.join(WORK_DIR, "mel.wav")
    synth_melody(mel, dur + 1.5)
    subprocess.run(["ffmpeg", "-y", "-i", tts_mp3, "-i", mel, "-filter_complex", "[0:a]volume=1.20[v];[1:a]volume=0.18[m];[v][m]amix=inputs=2:duration=longest", out_wav], check=True)
    return dur + 1.0


def draw_cartoon_scene(path, seed):
    im = Image.new("RGB", (W, H), (80, 175, 250))
    d = ImageDraw.Draw(im)
    d.ellipse([W - 260, 120, W - 60, 320], fill=(255, 225, 75))
    d.ellipse([-200, int(H * 0.72), W + 200, H + 300], fill=(60, 180, 95))
    im.save(path)

def fetch_flux_3d(prompt, out_img, pw, ph):
    import urllib.parse
    try:
        url = f"https://image.pollinations.ai/prompt/{urllib.parse.quote(prompt)}?model=flux&width={pw}&height={ph}&nologo=true&seed={random.randint(1,999999)}"
        r = requests.get(url, timeout=30)
        if r.status_code == 200 and len(r.content) > 15000 and r.content[:2] in (b'\xff\xd8', b'\x89P'):
            open(out_img, "wb").write(r.content)
            print("Pollinations 3D Pixar image OK")
            return True
    except Exception as e:
        print("Pollinations fallback:", e)
    try:
        client = make_hf_client("black-forest-labs/FLUX.1-schnell")
        res = client.predict(prompt=prompt, seed=0, randomize_seed=True, width=pw, height=ph, num_inference_steps=4, api_name="/infer")
        img = res[0] if isinstance(res, (list, tuple)) else res
        if isinstance(img, dict):
            img = img.get("path") or img.get("url")
        if img and os.path.exists(str(img)):
            from PIL import Image
            Image.open(str(img)).convert("RGB").save(out_img, quality=95)
            print("FLUX 3D Pixar image OK")
            return True
    except Exception as e:
        print("FLUX.1-schnell err:", e)
    return False

def make_hf_client(space):
    import inspect
    from gradio_client import Client
    tok = os.environ.get("HF_TOKEN", "").strip() or None
    sig = inspect.signature(Client.__init__).parameters
    if tok and "token" in sig:
        return Client(space, token=tok)
    if tok and "hf_token" in sig:
        return Client(space, hf_token=tok)
    return Client(space)

def try_image_to_video(img_path, out_vid, dur):
    if FORMAT != "short":
        return False
    from gradio_client import handle_file
    for space in ("multimodalart/wan2-1-fast",):
        try:
            client = make_hf_client(space)
            api = client.view_api(return_format="dict")
            ep_name, ep_info = None, None
            for name, info in api.get("named_endpoints", {}).items():
                nl = name.lower()
                if "handle" in nl or "dim" in nl or "seed" in nl:
                    continue
                params = info.get("parameters", [])
                rets = info.get("returns", [])
                pnames = [x.get("parameter_name", "").lower() for x in params]
                has_img = any(("image" in n or "img" in n) and "video" not in n for n in pnames)
                has_prompt = any(n == "prompt" or "prompt" in n for n in pnames)
                has_vid_ret = any("video" in str(r).lower() for r in rets)
                if has_img and has_prompt and has_vid_ret:
                    ep_name, ep_info = name, info
                    break
            if not ep_name:
                print(f"I2V ({space}) no matching endpoint")
                continue
            print("Trying I2V:", space, ep_name)
            kwargs = {}
            for param in ep_info.get("parameters", []):
                pname = param.get("parameter_name", "")
                pl = pname.lower()
                if ("image" in pl or "img" in pl) and "video" not in pl:
                    kwargs[pname] = handle_file(img_path)
                elif pl == "prompt":
                    kwargs[pname] = "subtle cinematic atmospheric motion, gentle camera drift, dramatic lighting, smooth realistic animation"
                elif "height" in pl:
                    kwargs[pname] = 896
                elif "width" in pl:
                    kwargs[pname] = 512
                elif "duration" in pl:
                    kwargs[pname] = min(3.0, max(1.5, float(dur)))
                elif param.get("parameter_has_default"):
                    kwargs[pname] = param.get("parameter_default")
            res = client.predict(**kwargs, api_name=ep_name)
            v = res[0] if isinstance(res, (list, tuple)) else res
            if isinstance(v, dict):
                v = v.get("video") or v.get("value") or v.get("path")
            if v and os.path.exists(str(v)):
                subprocess.run([
                    "ffmpeg", "-y", "-stream_loop", "-1", "-i", str(v), "-t", f"{dur:.2f}",
                    "-vf", f"scale={W}:{H}:force_original_aspect_ratio=increase,crop={W}:{H},fps={FPS}",
                    "-an", "-c:v", "libx264", "-preset", "fast", "-pix_fmt", "yuv420p", out_vid
                ], check=True)
                print("Animated I2V OK via", space, ep_name)
                return True
        except Exception as e:
            print(f"I2V ({space}) fallback:", repr(e))
    return False
    from gradio_client import handle_file
    for space in ("multimodalart/wan2-1-fast",):
        try:
            client = make_hf_client(space)
            api = client.view_api(return_format="dict")
            ep_name, ep_info = None, None
            for name, info in api.get("named_endpoints", {}).items():
                pnames = [x.get("parameter_name", "").lower() for x in info.get("parameters", [])]
                if any("image" in n for n in pnames) and any("prompt" in n for n in pnames):
                    ep_name, ep_info = name, info
                    break
            if not ep_name:
                continue
            kwargs = {}
            for param in ep_info.get("parameters", []):
                pname = param.get("parameter_name", "")
                pl = pname.lower()
                if "image" in pl and "video" not in pl:
                    kwargs[pname] = handle_file(img_path)
                elif pl == "prompt":
                    kwargs[pname] = "subtle cinematic atmospheric motion, gentle camera drift, dramatic lighting, smooth realistic animation"
                elif "duration" in pl:
                    kwargs[pname] = min(3.0, max(1.5, float(dur)))
                elif param.get("parameter_has_default"):
                    kwargs[pname] = param.get("parameter_default")
            res = client.predict(**kwargs, api_name=ep_name)
            v = res[0] if isinstance(res, (list, tuple)) else res
            if isinstance(v, dict):
                v = v.get("video") or v.get("value") or v.get("path")
            if v and os.path.exists(str(v)):
                subprocess.run([
                    "ffmpeg", "-y", "-stream_loop", "-1", "-i", str(v), "-t", f"{dur:.2f}",
                    "-vf", f"scale={W}:{H}:force_original_aspect_ratio=increase,crop={W}:{H},fps={FPS}",
                    "-an", "-c:v", "libx264", "-preset", "fast", "-pix_fmt", "yuv420p", out_vid
                ], check=True)
                print("Animated I2V OK via", space, ep_name)
                return True
        except Exception as e:
            print(f"I2V ({space}) fallback:", e)
    return False
    from gradio_client import Client, handle_file
    for space in ("multimodalart/wan2-1-fast",):
        try:
            client = Client(space)
            res = client.predict(
                image=handle_file(img_path),
                prompt="cute 3D Pixar children smiling, clapping, playing guitar, swaying happily, lively cartoon animation",
                api_name="/predict"
            )
            v = res[0] if isinstance(res, (list, tuple)) else res
            if isinstance(v, dict):
                v = v.get("video") or v.get("value") or v.get("path")
            if v and os.path.exists(str(v)):
                subprocess.run([
                    "ffmpeg", "-y", "-stream_loop", "-1", "-i", str(v), "-t", f"{dur:.2f}",
                    "-vf", f"scale={W}:{H}:force_original_aspect_ratio=increase,crop={W}:{H},fps={FPS}",
                    "-an", "-c:v", "libx264", "-preset", "fast", "-pix_fmt", "yuv420p", out_vid
                ], check=True)
                print("Animated I2V OK via", space)
                return True
        except Exception as e:
            print(f"I2V ({space}) fallback:", e)
    return False

def fetch_clip(query, i, dur):
    out = os.path.join(WORK_DIR, f"c_{i}.mp4")
    img = os.path.join(WORK_DIR, f"im_{i}.jpg")
    pw, ph = (768, 1344) if FORMAT == "short" else (1344, 768)
    style_prompt = (
        f"Cinematic atmospheric dark-gold aesthetic, dramatic volumetric lighting, {query}, hyper-detailed editorial photography look, moody depth of field, no text"
        if FORMAT == "short" else
        f"Cinematic documentary visual scene, dramatic film lighting, rich atmospheric depth, {query}, ultra-detailed realistic editorial illustration, no text"
    )
    got_img = fetch_flux_3d(style_prompt, img, pw, ph)
    if not got_img:
        try:
            r = requests.get(f"https://image.pollinations.ai/prompt/{urllib.parse.quote(style_prompt)}?width={pw}&height={ph}&model=flux&seed={random.randint(1,999999)}&nologo=true", timeout=45)
            if r.status_code == 200 and "image" in r.headers.get("content-type", "") and len(r.content) > 15000:
                open(img, "wb").write(r.content)
                got_img = True
                print("Pollinations 3D image OK")
        except Exception as e:
            print("Pollinations err:", e)
    if not got_img:
        draw_cartoon_scene(img, i)

    if try_image_to_video(img, out, dur):
        return out

    fr = max(24, int(dur * FPS))
    if i % 3 == 0:
        zp = f"zoompan=z='min(zoom+0.0018,1.18)':d={fr}:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s={W}x{H}:fps={FPS}"
    elif i % 3 == 1:
        zp = f"zoompan=z='if(lte(on,1),1.16,max(zoom-0.0016,1.0))':d={fr}:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s={W}x{H}:fps={FPS}"
    else:
        zp = f"zoompan=z='1.12':d={fr}:x='(iw-iw/zoom)*on/{fr}':y='ih/2-(ih/zoom/2)':s={W}x{H}:fps={FPS}"

    subprocess.run([
        "ffmpeg", "-y", "-loop", "1", "-i", img,
        "-vf", f"scale={W*2}:{H*2}:force_original_aspect_ratio=increase,crop={W*2}:{H*2},{zp},eq=saturation=1.12:contrast=1.04",
        "-t", f"{dur:.2f}", "-c:v", "libx264", "-preset", "fast", "-pix_fmt", "yuv420p", out
    ], check=True)
    return out

def write_ass(lines, dur, path):
    mv = 480 if FORMAT == "short" else 85
    fs = 56 if FORMAT == "short" else 50
    hdr = f"[Script Info]\nScriptType: v4.00+\nPlayResX: {W}\nPlayResY: {H}\n\n[V4+ Styles]\nFormat: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\nStyle: Main,DejaVu Sans,{fs},&H003CE6FF,&H00FFFFFF,&H00000000,&H99000000,-1,0,0,0,100,100,0,0,1,5,2,2,45,45,{mv},1\n\n[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n"
    fmt = lambda s: f"{int(s//3600)}:{int((s%3600)//60):02d}:{s%60:05.2f}"
    step = dur / len(lines)
    ev = [f"Dialogue: 0,{fmt(i*step)},{fmt((i+1)*step)},Main,,0,0,0,,{l[0]}" for i, l in enumerate(lines)]
    open(path, "w", encoding="utf-8").write(hdr + "\n".join(ev))


def enhance_viral_thumb(thumb_path, title):
    if FORMAT == "short" or not os.path.exists(thumb_path):
        return
    try:
        from PIL import Image, ImageDraw, ImageFont, ImageEnhance
        im = Image.open(thumb_path).convert("RGB").resize((1280, 720))
        im = ImageEnhance.Color(im).enhance(1.28)
        im = ImageEnhance.Contrast(im).enhance(1.14)
        im = ImageEnhance.Sharpness(im).enhance(1.25)

        ov = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
        od = ImageDraw.Draw(ov)
        for y in range(420, 720):
            a = int(175 * ((y - 420) / 300) ** 1.3)
            od.line([(0, y), (1280, y)], fill=(0, 0, 0, a))
        im = Image.alpha_composite(im.convert("RGBA"), ov).convert("RGB")
        draw = ImageDraw.Draw(im)

        words = [w.strip(".,!?:-") for w in title.split() if w.strip(".,!?:-")]
        hook = " ".join(words[:4]).upper() if words else "FUNNY 3D STORY!"
        parts = hook.split()
        mid = max(1, len(parts) // 2)
        line1 = " ".join(parts[:mid])
        line2 = " ".join(parts[mid:])

        font = None
        for fp in (
            "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
            "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf",
        ):
            if os.path.exists(fp):
                font = ImageFont.truetype(fp, 86)
                break
        if font is None:
            font = ImageFont.load_default()

        if line2:
            draw.text((640, 520), line1, font=font, fill="#FFD600", stroke_width=9, stroke_fill="#000000", anchor="mm")
            draw.text((640, 625), line2, font=font, fill="#FFFFFF", stroke_width=9, stroke_fill="#000000", anchor="mm")
        else:
            draw.text((640, 585), line1, font=font, fill="#FFD600", stroke_width=9, stroke_fill="#000000", anchor="mm")

        draw.rectangle([4, 4, 1275, 715], outline="#FFD600", width=8)
        im.save(thumb_path, quality=95)
        print("Attractive viral thumbnail OK:", hook)
    except Exception as e:
        print("Thumbnail enhance skipped:", e)

def main():
    plan = get_rhyme_plan()
    save_history(plan["title"])
    lines = plan["lines"]
    ltxt = "\n".join([x[0] for x in lines])
    wav = os.path.join(WORK_DIR, "voice1.wav")
    dur = build_zephyr_voice(lines, wav)
    if not dur:
        dur = asyncio.run(build_tts(lines, wav))
    clips = [fetch_clip(x[1], i, dur / len(lines)) for i, x in enumerate(lines)]
    ctxt = os.path.join(WORK_DIR, "concat.txt")
    open(ctxt, "w").write("\n".join([f"file '{os.path.abspath(c)}'" for c in clips]))
    raw = os.path.join(WORK_DIR, "raw.mp4")
    subprocess.run(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", ctxt, "-c", "copy", raw], check=True)
    ass = os.path.join(WORK_DIR, "lyr.ass")
    write_ass(lines, dur, ass)
    subprocess.run(["ffmpeg", "-y", "-i", raw, "-i", wav, "-vf", f"ass={ass}", "-map", "0:v:0", "-map", "1:a:0", "-c:v", "libx264", "-preset", "fast", "-crf", "17", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", OUT_VIDEO], check=True)
    subprocess.run(["ffmpeg", "-y", "-ss", "2", "-i", raw, "-vframes", "1", "-vf", "scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,eq=contrast=1.08:saturation=1.18", "-q:v", "2", OUT_THUMB], check=True)
    if FORMAT == "short":
        desc = f"✨ {plan['title']}

{ltxt}

#Quotes #Motivation #Psychology #Mindset #DailyWisdom #Shorts"
        tags = ["quotes", "motivation", "psychology facts", "mindset", "daily wisdom", "shorts"]
    else:
        desc = f"🎬 {plan['title']}

Full Story & Script:
{ltxt}

#Documentary #Facts #Psychology #History #Science #DeepDive"
        tags = ["documentary", "mini documentary", "facts", "psychology", "science", "mystery"]
    json.dump({"title": f"{plan['title']} {'#shorts' if FORMAT=='short' else ''}".strip()[:100], "description": desc, "tags": tags, "category_id": "27", "is_short": FORMAT == "short"}, open(OUT_META, "w", encoding="utf-8"), ensure_ascii=False, indent=2)

if __name__ == "__main__":
    main()
