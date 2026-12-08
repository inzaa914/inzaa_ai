import asyncio, os, requests, edge_tts
from notify import alert

def synthesize(text: str, out_mp3: str) -> str:
    res = requests.post(
        "https://api.cartesia.ai/tts/bytes",
        headers={
            "X-API-Key": os.environ["CARTESIA_API_KEY"],
            "Cartesia-Version": "2026-08-14",
            "Content-Type": "application/json",
        },
        json={
            "model_id": "sonic-3.6",
            "transcript": text,
            "voice": {"mode": "id", "id": os.environ["CARTESIA_KABIR_VOICE_ID"]},
            "language": "hi",
            "output_format": {"container": "mp3", "bit_rate": 128000, "sample_rate": 44100},
        },
        timeout=60,
    )
    if res.status_code == 200:
        open(out_mp3, "wb").write(res.content)
        return "cartesia"
    if res.status_code in (402, 429):
        alert("Cartesia", "Credits/limit khatam. edge-tts fallback chala—nayi key daalo.")
        asyncio.run(edge_tts.Communicate(text, "hi-IN-MadhurNeural").save(out_mp3))
        return "edge-tts"
    alert("Cartesia", f"HTTP {res.status_code}: {res.text[:200]}")
    raise RuntimeError(f"Cartesia {res.status_code}")
