import os, requests

def alert(service: str, msg: str):
    topic = os.environ.get("NTFY_TOPIC", "").strip()
    if not topic:
        return
    try:
        requests.post(
            f"https://ntfy.sh/{topic}",
            headers={"Title": f"INZAA AI: {service}"},
            data=msg[:500].encode("utf-8"),
            timeout=10,
        )
    except Exception:
        pass
