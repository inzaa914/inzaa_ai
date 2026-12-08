import os, re, time
from google.oauth2.credentials import Credentials
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload

def yt_client():
    creds = Credentials(
        token=None,
        refresh_token=os.environ["YT_REFRESH_TOKEN"],
        token_uri="https://oauth2.googleapis.com/token",
        client_id=os.environ["YT_CLIENT_ID"],
        client_secret=os.environ["YT_CLIENT_SECRET"],
        scopes=["https://www.googleapis.com/auth/youtube.upload", "https://www.googleapis.com/auth/youtube.readonly"],
    )
    return build("youtube", "v3", credentials=creds)

def upload_and_thumb(mp4_path, thumb_path, meta):
    yt = yt_client()
    tags = [t.strip() for t in meta.get("tags", []) if t.strip()][:15]
    ht = " ".join("#" + re.sub(r"\W+", "", t) for t in tags[:3] if re.sub(r"\W+", "", t))
    desc = f"{meta['description'].strip()}\n\n#Shorts {ht}".strip()
    req = yt.videos().insert(
        part="snippet,status",
        body={
            "snippet": {"title": meta["title"][:100], "description": desc, "tags": tags, "categoryId": "22"},
            "status": {"privacyStatus": "public", "selfDeclaredMadeForKids": False},
        },
        media_body=MediaFileUpload(mp4_path, mimetype="video/mp4", resumable=True),
    )
    res = None
    while res is None:
        _, res = req.next_chunk()
    vid = res["id"]
    for _ in range(12):
        st = yt.videos().list(part="processingDetails", id=vid).execute()
        proc = st["items"][0]["processingDetails"]["processingStatus"]
        if proc == "succeeded":
            yt.thumbnails().set(videoId=vid, media_body=MediaFileUpload(thumb_path, mimetype="image/jpeg")).execute()
            break
        if proc in ("failed", "terminated"):
            raise RuntimeError(f"YT processing {proc}: {vid}")
        time.sleep(10)
    return vid
