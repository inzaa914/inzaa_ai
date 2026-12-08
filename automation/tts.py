import asyncio, os, requests
import edge_tts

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
            "output_format": {
                "container": "mp3",
                "bit_rate": 128000,
                "sample_rate": 44100,
            },
        },
        timeout=60,
    )
    if res.status_code == 200:
        with open(out_mp3, "wb") as f:
            f.write(res.content)
        return "cartesia"
    if res.status_code in (402, 429):
        asyncio.run(edge_tts.Communicate(text, "hi-IN-MadhurNeural").save(out_mp3))
        return "edge-tts"
    raise RuntimeError(f"Cartesia error {res.status_code}: {res.text}")
