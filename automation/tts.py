import asyncio, os, re, time, requests, edge_tts
from gtts import gTTS
from notify import alert

_UUID = re.compile(r"^[0-9a-fA-F-]{36}$")
_vid, _warned = None, False

def _kabir_id(key: str) -> str:
    global _vid
    if _vid:
        return _vid
    env_id = os.environ.get("CARTESIA_KABIR_VOICE_ID", "").strip()
    if _UUID.match(env_id):
        _vid = env_id
        return _vid
    r = requests.get(
        "https://api.cartesia.ai/voices",
        params={"q": "Kabir"},
        headers={"X-API-Key": key, "Cartesia-Version": "2026-08-14"},
        timeout=20,
    )
    if r.status_code == 200:
        data = r.json()
        items = data.get("data", data) if isinstance(data, dict) else data
        for v in items:
            if "kabir" in str(v.get("name", "")).lower() and v.get("id"):
                _vid = v["id"]
                return _vid
    return ""

def synthesize(text: str, out_mp3: str) -> str:
    global _warned
    key = os.environ.get("CARTESIA_API_KEY", "").strip()
    vid = _kabir_id(key) if key else ""
    if key and vid:
        res = requests.post(
            "https://api.cartesia.ai/tts/bytes",
            headers={"X-API-Key": key, "Cartesia-Version": "2026-08-14", "Content-Type": "application/json"},
            json={
                "model_id": "sonic-3.6",
                "transcript": text,
                "voice": {"mode": "id", "id": vid},
                "language": "hi",
                "output_format": {"container": "mp3", "bit_rate": 128000, "sample_rate": 44100},
            },
            timeout=60,
        )
        if res.status_code == 200:
            open(out_mp3, "wb").write(res.content)
            return "cartesia"
        if not _warned:
            alert("Cartesia", f"HTTP {res.status_code}: {res.text[:160]}")
            _warned = True
    elif not _warned:
        alert("Cartesia", "Kabir voice ID nahi mila; fallback voice chali")
        _warned = True
    for voice in ("hi-IN-MadhurNeural", "hi-IN-SwaraNeural"):
        for _ in range(2):
            try:
                asyncio.run(edge_tts.Communicate(text, voice).save(out_mp3))
                return "edge-tts"
            except Exception:
                time.sleep(2)
    gTTS(text=text, lang="hi").save(out_mp3)
    return "gtts"
