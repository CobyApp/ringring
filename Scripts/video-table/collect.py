#!/usr/bin/env python3
"""Collects what the groups' YouTube channels have published, without an API key.

    python3 Scripts/video-table/collect.py DIR

Every step keeps its answer in DIR and is skipped when it is already there, so
a run that stops can be started again. Step 2 needs a browser: open the printed
address and leave the page until it says it is done.

  1. songs     the groups' songs, from the iTunes lookup
  2. lists     up to 200 video ids per channel, from YouTube's embedded player
  3. feeds     the newest and the most watched 15 per channel, from its feeds
  4. wikidata  the video ids Wikidata has for the groups' songs (CC0)
  5. titles    each video's title, from oEmbed; one that may not be embedded
               is refused there, and dropped
  6. songs.json and uploads.json, for `VideoTableReport`

See README, 「YouTube 재생」, for the rest.
"""
import concurrent.futures as cf, html, http.server, json, os, re, sys, threading, time
import urllib.error, urllib.parse, urllib.request

ROOT = os.path.dirname(os.path.abspath(__file__))
SWIFT = os.path.join(ROOT, "../../Modules/RingRingCore/Sources/IdolGroup.swift")
AGENT = {"User-Agent": "video-table/1.0"}
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)


def path(name): return os.path.join(OUT, name)
def load(name): return json.load(open(path(name))) if os.path.exists(path(name)) else None
def save(name, value):
    with open(path(name + ".part"), "w") as f: json.dump(value, f, ensure_ascii=False)
    os.replace(path(name + ".part"), path(name))
    return value
def get(url): return urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=30).read().decode()


def roster():
    source = open(SWIFT).read()
    shared = dict(re.findall(r'static let (\w+) = "(UC[\w-]{22})"', source))
    groups = []
    for m in re.finditer(r'\.init\(id: "(\d+)", name: "([^"]+)".*?youtubeChannels: \[(.*?)\]', source, re.S):
        named = re.sub(r"Channels\.(\w+)", lambda n: shared.get(n[1], ""), m[3])
        groups.append({"id": m[1], "name": m[2], "ch": re.findall(r"UC[\w-]{22}", named)})
    return groups


def songs(groups):
    found = {}
    for k in range(0, len(groups), 5):  # iTunes allows about 20 requests a minute
        ids = ",".join(g["id"] for g in groups[k:k + 5])
        current = None
        for r in json.loads(get(f"https://itunes.apple.com/lookup?id={ids}&entity=song&limit=200&country=jp&lang=ja_jp"))["results"]:
            if r.get("wrapperType") == "artist":
                current = found.setdefault(str(r["artistId"]), [])
            elif r.get("kind") == "song" and current is not None:
                current.append([str(r["trackId"]), r["trackName"], r["artistName"], r.get("trackTimeMillis", 0) / 1000])
        time.sleep(2.5)
    return found


def feeds(channels):
    def read(job):
        prefix, channel = job
        try: text = get(f"https://www.youtube.com/feeds/videos.xml?playlist_id={prefix}{channel[2:]}")
        except urllib.error.HTTPError: return []
        return re.findall(r"<yt:videoId>([^<]+)</yt:videoId>.*?<name>([^<]*)</name>.*?<media:title>([^<]*)", text, re.S)
    jobs = [(p, c) for c in channels for p in ("UULP", "UULF")]
    found = {}
    with cf.ThreadPoolExecutor(6) as pool:
        for (_, channel), entries in zip(jobs, pool.map(read, jobs)):
            for video, name, title in entries:
                found[video] = [html.unescape(title), html.unescape(name), channel]
    return found


def lists(channels):
    """Serves the page that asks the embedded player, and keeps what it posts."""
    found = load("ids.json") or {}
    finished = threading.Event()

    class Handler(http.server.BaseHTTPRequestHandler):
        def answer(self, body, kind):
            self.send_response(200); self.send_header("Content-Type", kind); self.end_headers(); self.wfile.write(body)
        def do_GET(self):
            if self.path == "/wanted":
                wanted = [p + c[2:] for c in channels for p in ("UULP", "UULF") if not found.get(p + c[2:])]
                self.answer(json.dumps(wanted).encode(), "application/json")
            else:
                self.answer(open(os.path.join(ROOT, "collect.html"), "rb").read(), "text/html; charset=utf-8")
        def do_POST(self):
            found.update(json.loads(self.rfile.read(int(self.headers["Content-Length"])) or "{}"))
            save("ids.json", found)
            self.answer(b"", "text/plain")
            if self.path == "/done": finished.set()
        def log_message(self, *_): pass

    server = http.server.HTTPServer(("127.0.0.1", 8932), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    print("open http://127.0.0.1:8932/ and leave it until it says done", flush=True)
    finished.wait()
    server.shutdown()
    save("lists-done.json", True)
    return found


def wikidata(groups):
    ids = " ".join(f'"{g["id"]}"' for g in groups)
    query = f"SELECT DISTINCT ?i ?v WHERE {{ VALUES ?i {{{ids}}} ?a wdt:P2850 ?i . ?s wdt:P175 ?a ; wdt:P1651 ?v . }}"
    rows = json.loads(get("https://query.wikidata.org/sparql?format=json&query=" + urllib.parse.quote(query)))["results"]["bindings"]
    return [[r["i"]["value"], r["v"]["value"]] for r in rows]


def titles(wanted):
    known = load("titles.json") or {}
    def ask(video):
        watch = urllib.parse.quote(f"https://www.youtube.com/watch?v={video}", safe="")
        try:
            d = json.loads(get(f"https://www.youtube.com/oembed?format=json&url={watch}"))
            # Now and then an answer has no title: a video that is no longer there.
            return video, [d["title"], d.get("author_name", ""), d.get("width"), d.get("height"), 200] if d.get("title") else ["", "", 0, 0, 404]
        except urllib.error.HTTPError as e: return video, ["", "", 0, 0, e.code] if e.code in (400, 401, 403, 404) else None
        except OSError: return video, None
    missing = [v for v in dict.fromkeys(wanted) if v not in known]
    with cf.ThreadPoolExecutor(8) as pool:
        for k in range(0, len(missing), 400):
            answers = list(pool.map(ask, missing[k:k + 400]))
            known.update({v: a for v, a in answers if a})
            save("titles.json", known)
            print(f"titles {k + len(answers)}/{len(missing)}", flush=True)
            if sum(a is None for _, a in answers) > 200: sys.exit("YouTube is refusing; try again later")
    return known


groups = save("groups.json", roster())
channels = list(dict.fromkeys(c for g in groups for c in g["ch"]))
catalogue = load("allsongs.json") or save("allsongs.json", songs(groups))
newest = load("feeds.json") or save("feeds.json", feeds(channels))
listed = load("ids.json") if load("lists-done.json") else lists(sorted({v[2] for v in newest.values()}))
known = load("wikidata.json") or save("wikidata.json", wikidata(groups))
named = titles([v for l in listed.values() for v in l] + [v for _, v in known])

uploads = {}
def add(channel, video, title, name, owner):
    uploads.setdefault(channel, {}).setdefault(video, dict(videoID=video, title=title, channelTitle=name, channelID=owner))
for playlist, videos in listed.items():
    for video in videos:
        t = named.get(video)
        if t and t[4] == 200: add("UC" + playlist[4:], video, t[0], t[1], "UC" + playlist[4:])
for video, (title, name, channel) in newest.items():
    if named.get(video, [0] * 5)[4] in (0, 200): add(channel, video, title, name, channel)
first = {g["id"]: g["ch"][0] for g in groups if g["ch"]}
for artist, video in known:
    t = named.get(video)
    if t and t[4] == 200 and artist in first: add(first[artist], video, t[0], t[1], "")

save("uploads.json", {c: list(v.values()) for c, v in uploads.items()})
save("songs.json", {a: [dict(id=s[0], title=s[1], artist=s[2], duration=s[3]) for s in l] for a, l in catalogue.items()})
print(f"{sum(map(len, uploads.values()))} videos on {len(uploads)} channels, {sum(map(len, catalogue.values()))} songs")
