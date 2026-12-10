import os, json
from google.oauth2.credentials import Credentials
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload

def main():
    with open("video_meta.json", "r", encoding="utf-8") as f:
        meta = json.load(f)
    creds = Credentials(
        token=None,
        refresh_token=os.environ["KIDS_YT_REFRESH_TOKEN"],
        token_uri="https://oauth2.googleapis.com/token",
        client_id=os.environ["YT_CLIENT_ID"],
        client_secret=os.environ["YT_CLIENT_SECRET"],
        scopes=["https://www.googleapis.com/auth/youtube.upload"],
    )
    yt = build("youtube", "v3", credentials=creds)
    body = {
        "snippet": {"title": meta["title"], "description": meta["description"], "tags": meta["tags"], "categoryId": meta.get("category_id", "27")},
        "status": {"privacyStatus": "public", "selfDeclaredMadeForKids": False},
    }
    resp = yt.videos().insert(part="snippet,status", body=body, media_body=MediaFileUpload("output_video.mp4", chunksize=-1, resumable=True)).execute()
    print("Uploaded Video:", resp["id"])
    if not meta.get("is_short") and os.path.exists("output_thumb.jpg"):
        yt.thumbnails().set(videoId=resp["id"], media_body=MediaFileUpload("output_thumb.jpg")).execute()

if __name__ == "__main__":
    main()
