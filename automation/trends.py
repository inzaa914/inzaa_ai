import xml.etree.ElementTree as ET, requests

def india_trends(limit=8):
    try:
        r = requests.get(
            "https://trends.google.com/trending/rss?geo=IN",
            headers={"User-Agent": "Mozilla/5.0"}, timeout=15,
        )
        if r.status_code != 200:
            return ""
        root = ET.fromstring(r.content)
        ns = {"ht": "https://trends.google.com/trending/rss"}
        out = []
        for it in root.findall(".//item")[:limit]:
            t = (it.findtext("title") or "").strip()
            n = (it.findtext("ht:news_item/ht:news_item_title", namespaces=ns) or "").strip()
            if t:
                out.append(f"{t} ({n})" if n else t)
        return "; ".join(out)
    except Exception:
        return ""
