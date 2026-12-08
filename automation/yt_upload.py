import os, time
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
        scopes=[
            "https://www.googleapis.com/auth/youtube.upload",
            "https://www.googleapis.com/auth/youtube.readonly",
        ],
    )
    return build("youtube", "v3", credentials=creds)

def upload_and_thumb(mp4_path, thumb_path, meta, privacy="private"):
    yt = yt_client()
    body = {
        "snippet": {
            "title": meta["title"][:100],
            "description": meta["description"] + "\n\n#Shorts",
            "tags": meta["tags"][:15],
            "categoryId": "22",
        },
        "status": {
            "privacyStatus": privacy,
            "selfDeclaredMadeForKids": False,
        },
    }
    req = yt.videos().insert(
        part="snippet,status",
        body=body,
        media_body=MediaFileUpload(mp4_path, mimetype="video/mp4", resumable=True),
    )
    res = None
    while res is None:
        _, res = req.next_chunk()
    vid = res["id"]

    for _ in range(20):
        st = yt.videos().list(part="processingDetails", id=vid).execute()
        proc = st["items"][0]["processingDetails"]["processingStatus"]
        if proc == "succeeded":
            break
        if proc in ("failed", "terminated"):
            raise RuntimeError(f"YT processing {proc}: {vid}")
        time.sleep(15)

    yt.thumbnails().set(
        videoId=vid,
        media_body=MediaFileUpload(thumb_path, mimetype="image/jpeg"),
    ).execute()
    return vid
