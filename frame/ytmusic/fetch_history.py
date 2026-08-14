#!/usr/bin/env python3
"""
Fetch recent YouTube Music listening, de-duplicate by album keeping the most
recent play of each, and download each album cover into covers/ alongside a
manifest.json.

This is step 1 of 2. It talks to the network. Step 2 is build.py, which turns
the manifest into frame tiles and never touches the network -- so you can
include/exclude covers by editing manifest.json and just re-running build.py.

Usage:
    ../../ytmusic-venv/bin/python fetch_history.py               # real history
    ../../ytmusic-venv/bin/python fetch_history.py --recent 20   # 20 newest albums
    ../../ytmusic-venv/bin/python fetch_history.py --manual      # curated list
    ../../ytmusic-venv/bin/python fetch_history.py --demo        # placeholder art

Real history needs browser.json in this folder -- see NOTES.md. OAuth is NOT
usable: ytmusicapi issue #813, YouTube rejects OAuth tokens on the youtubei
endpoints, so every authenticated call 400s. Browser auth only.

Every entry carries a "source" field, so a later authenticated fetch merges
with -- never silently replaces -- entries that came from somewhere else:

    "history"   read from get_history() with your credential
    "manual"    from MANUAL_ALBUMS below, resolved by YTM album id
    "demo"      arbitrary placeholder art, not your listening at all
"""

import argparse
import json
import re
import sys
import unicodedata
from datetime import datetime, timezone
from io import BytesIO
from pathlib import Path

import requests
from PIL import Image

HERE = Path(__file__).resolve().parent
COVERS = HERE / "covers"
MANIFEST = HERE / "manifest.json"
AUTH = HERE / "browser.json"

# Album art comes back advertised at 60-120px. The =wN-hN token in the URL is
# a server-side resize; over-requesting clamps to the native size rather than
# erroring, so asking for 1000 is safe and gets us the real master.
COVER_PX = 1000

# A real album track. Music videos (OMV/UGC), podcast episodes and personal
# uploads either have no cover art or have a 16:9 video still, so they are
# dropped. See the ytmusicapi FAQ on videoType.
ALBUM_VIDEO_TYPE = "MUSIC_VIDEO_TYPE_ATV"

# How many distinct albums, most recent first, a plain fetch keeps. The point
# is recency: history comes back newest-first, so this is a cut off the front,
# not a slice of whatever the parser happened to return.
RECENT_ALBUMS = 30

# --------------------------------------------------------------------------
# MANUAL_ALBUMS -- albums pinned by hand, transcribed from the YouTube Music
# history page, because reading history needs a credential and setting that up
# needs a human at a browser (see NOTES.md).
#
# Each is an *album id* (browseId, MPREb_...), not a search string, and it is
# resolved with get_album(). Search was only used to find these ids once, with
# the album verified by looking up the specific track that appeared in the
# listing -- several of these are Japanese-language releases or classical
# records where a bare album search returns a different recording of the same
# work, so a search string re-run later would not be stable.
# --------------------------------------------------------------------------
MANUAL_ALBUMS = [
    # album id,          expected artist,        expected album
    ('MPREb_l14J3wVbUtu', 'Yurayurateikoku'            , 'Kudo Desu'),
    ('MPREb_lDPP8P88gBJ', 'Bill Ryan'                  , 'Reich, S.: Music for 18 Musicians'),
    ('MPREb_uGCyQlNkyvW', 'Michael Tilson Thomas'      , 'Stravinsky/Cage/Reich - Angel Artistry'),
    ('MPREb_kQJ04VID2pF', 'Fishmans'                   , 'Kuchu Best of Fishmans'),
    ('MPREb_sLZ4MBUQNgi', 'Fishmans'                   , 'Kuuchuu Camp'),
    ('MPREb_sAkMzss5KRm', 'Yo La Tengo'                , 'Popular Songs'),
    ('MPREb_duVM7JF2Nse', 'Cocteau Twins'              , 'The Moon and the Melodies'),
    ('MPREb_iY3KmrGPlGD', 'Cocteau Twins'              , 'Heaven or Las Vegas'),
    ('MPREb_3xyXzK53a77', 'Cocteau Twins'              , 'Blue Bell Knoll'),
    ('MPREb_CcoqwIZmdqN', 'Steve Reich Ensemble'       , 'Reich: Music for 18 Musicians'),
    ('MPREb_sj3sVNKoiNi', 'Charles Mingus'             , 'Mingus Plays Piano'),
    ('MPREb_ly6jBy7Oqxx', 'Luiz Bonfá'                 , 'Introspection'),
    ('MPREb_sxpZZHEgmBa', 'Paul McCartney'             , 'RAM'),
    ('MPREb_V9tm0si3N2D', 'JAŸ-Z'                      , 'Holy Grail (feat. Justin Timberlake)'),
    ('MPREb_DFHT0q7odkn', 'Justin Timberlake'          , 'The 20/20 Experience - 2 of 2 (Deluxe)'),
    ('MPREb_d8vgAvq1kPj', 'Nirvana'                    , 'Nevermind (Deluxe Edition)'),
    ('MPREb_3tvcyCXnKJY', 'Jacob Collier'              , 'In My Room'),
    ('MPREb_5PNrjYzf9Qt', 'Fishmans'                   , "Chappie, Don't Cry"),
    ('MPREb_KcpqJMBVTRP', 'Fishmans'                   , 'Season'),
    ('MPREb_DXGwqh6hdCm', 'Fishmans'                   , 'Uchu Nippon Setagaya'),
    ('MPREb_1sjD103jHHu', 'Hyakkei'                    , 'Standing Still In A Moving Scene'),
    ('MPREb_72kyFnlqpDM', 'Bon Iver'                   , 'For Emma, Forever Ago'),
    ('MPREb_gPOeIed2LUU', 'Bon Iver'                   , 'SABLE, fABLE'),
    ('MPREb_3lyXm3gnq7q', 'Yo La Tengo'                , 'Electr-o-pura'),
    ('MPREb_oWNKR8ayCQi', 'Yo La Tengo'                , 'Painful'),
    ('MPREb_fOBl6NeUrW5', 'Nirvana'                    , 'In Utero (20th Anniversary Remaster)'),
    ('MPREb_30z46kUYLns', 'Chanel Beads'               , 'Your Day Will Come'),
    ('MPREb_WCceth5DMJ1', 'Grouper'                    , 'Paradise Valley'),
    ('MPREb_8sMmQ9k0hkH', 'Broadcast'                  , 'Tender Buttons'),
    ('MPREb_WH9l5IFaLvW', 'MF DOOM'                    , 'MM..FOOD'),
    ('MPREb_8szr0G2x7vG', 'The Velvet Underground'     , 'Loaded: Re-Loaded 45th Anniversary Edition'),
    ('MPREb_hanW8UipE8h', 'Giles, Giles & Fripp'       , 'A Selection from The Brondesbury Tapes'),
    ('MPREb_gxyr1lXUABB', 'King Crimson'               , 'In The Court Of The Crimson King (Expanded & Remastered Original Album Mix)'),
    ('MPREb_OjjaAKPXuWQ', 'The Velvet Underground'     , 'The Velvet Underground & Nico (45th Anniversary / Super Deluxe Edition)'),
    ('MPREb_EWxTfULc1Oc', 'Gayngs'                     , 'Relayted'),
    ('MPREb_5b42EB8tKYq', 'Brian Eno'                  , 'Here Come The Warm Jets (2004 Digital Remaster)'),
    ('MPREb_2oX2KTy0A8S', 'King Crimson'               , 'Starless And Bible Black (Expanded Edition)'),
    ('MPREb_FHndFJ6TFAH', 'Steve Reich'                , 'Triple Quartet'),
    ('MPREb_ASNQVd7Rge5', 'Robert Fripp'               , 'Skyline'),
    ('MPREb_kCtBCIaze1M', 'Andy Summers'               , 'Triboluminescence'),
    ('MPREb_GNwE5T4WPO3', 'Cibo Matto'                 , 'Viva! La Woman'),
    ('MPREb_0ZVCl65Khjd', 'Cibo Matto'                 , 'Stereotype A'),
    ('MPREb_m7AcFmPAyO0', 'Stereolab'                  , 'Dots And Loops'),
    ('MPREb_0nbdEKvDD2g', 'DeYarmond Edison'           , 'Epoch'),
    ('MPREb_MiAmaUkOJEP', 'King Crimson'               , 'The ConstruKction of Light (Expanded Edition)'),
    ('MPREb_qZe2vSStNAH', 'Bon Iver'                   , 'Blood Bank'),
    ('MPREb_CV3KFsT8IdK', 'Bon Iver'                   , 'Bon Iver, Bon Iver'),
    ('MPREb_aIAT8FNyrgK', 'Various Artists'            , 'Dark Was The Night (Red Hot Compilation)'),
    ('MPREb_qj8JmDpnkeW', 'Volcano Choir'              , 'Repave'),
    ('MPREb_KfdyYUE7N37', 'Volcano Choir'              , 'Unmap'),
    ('MPREb_puRQ6jTLwmP', 'Nina Simone'                , 'Nina Simone & Piano (Expanded Edition)'),
    ('MPREb_DkeXwqJENbV', 'John Martyn'                , 'One World'),
    ('MPREb_febVTnhLq6W', 'Dijon'                      , 'Skin'),
    ('MPREb_XR0VK7V5LGA', 'David Bowie'                , 'All Saints'),
    ('MPREb_RYTACjB2XBe', 'Bon Iver'                   , 'Blood Bank EP (10th Anniversary Edition)'),
    ('MPREb_vKX5oVsmqCd', 'Tracy Chapman'              , 'Tracy Chapman'),
    ('MPREb_SuqKHVrqcTo', 'Elliott Smith'              , 'New Moon'),
    ('MPREb_pjgfqa6nbLu', 'Yo La Tengo'                , 'I Can Hear The Heart Beating As One'),
    ('MPREb_eWxGYCt0ihX', 'Yo La Tengo'                , 'And Then Nothing Turned Itself Inside-Out'),
    ('MPREb_yDIH3qWqx1q', 'Brian Eno'                  , 'Another Green World (2004 Remaster)'),
    ('MPREb_91qVtnKmETP', 'Lou Reed'                   , 'Transformer'),
    ('MPREb_TpPNy1SsiS9', 'Elliott Smith'              , 'Either/Or: Expanded Edition'),
    ('MPREb_cVvDYID304P', 'The Jimi Hendrix Experience', 'Electric Ladyland - 50th Anniversary Deluxe Edition'),
    ('MPREb_k8DO709PjGE', 'The National'               , 'Sleep Well Beast'),
    ('MPREb_AxNu7mXUj2I', 'David Bowie'                , 'Low'),
    ('MPREb_9C36yscfgmJ', 'David Bowie'                , '"Heroes"'),
    ('MPREb_0Gw9gpgT549', 'King Crimson'               , 'Discipline (Expanded Edition)'),
    ('MPREb_MlGHASFrLIn', 'The Beatles'                , "Sgt. Pepper's Lonely Hearts Club Band"),
    ('MPREb_IawaWE6E8uK', 'David Bowie'                , 'Blackstar'),
    ('MPREb_bxJPdOa5VhQ', 'Robert Fripp'               , 'I Advance Masked'),
    ('MPREb_UvEAjdnld2a', 'Yo La Tengo'                , 'Stuff Like That There'),
    ('MPREb_6DAFTKiLsQ9', 'Black Country, New Road'    , 'Ants From Up There'),
    ('MPREb_OXs21wIlthC', 'Ryo Fukui'                  , 'Scenery'),
    ('MPREb_Bh7K4Z0zaCl', 'Nick Drake'                 , 'Bryter Layter'),
    ('MPREb_lhT6zoo6CGC', 'Nick Drake'                 , 'Five Leaves Left'),
    ('MPREb_ZoUBeZ7Af62', 'Nick Drake'                 , 'Pink Moon'),
    ('MPREb_gsxHe49IEfl', 'Madvillain'                 , 'Madvillainy'),
    ('MPREb_FD7me4U50Gy', 'Cortex'                     , 'Troupeau bleu'),
    ('MPREb_leKRuEeVETU', 'Joni Mitchell'              , 'Hejira'),
    ('MPREb_NVrtAYqRUvJ', 'Ride'                       , 'Nowhere (Expanded)'),
    ('MPREb_ssG0envVhbY', 'David Bowie'                , 'ChangesTwoBowie'),
    ('MPREb_s1DhOO248RV', 'Toshiko Akiyoshi'           , 'Kogun'),
    ('MPREb_Sl6kNgTVzLB', 'Vansire'                    , 'Metamodernity'),
    ('MPREb_tJ7tPP3KpNw', 'Loukeman'                   , 'Elktorn / All I Could Think Of'),
    ('MPREb_8fXylOtNRyw', 'Brian Eno'                  , 'Before And After Science'),
    ('MPREb_yR8QESNtDCW', 'Prefab Sprout'              , 'I Trawl the Megahertz'),
    ('MPREb_8ihFAVDHeka', 'The Beach Boys'             , 'Sunflower'),
    ('MPREb_HfWBFgnATMT', 'The Velvet Underground'     , 'The Velvet Underground (45th Anniversary)'),
    ('MPREb_1qBJliVHLOD', 'The Beatles'                , 'Revolver (Deluxe)'),
    ('MPREb_NPpc9jtWHdJ', 'The Beatles'                , 'Rubber Soul (Remastered 2009)'),
    ('MPREb_XambxpCu6eP', 'King Crimson'               , 'SHELTERING SKIES (Live in Fréjus, August 27th 1982)'),
    ('MPREb_UUHU7YGJru8', 'Les Rallizes Dénudés'       , "'77 Live (2022 Remastered)"),
    ('MPREb_HYKj6iG9dcl', 'Stereolab'                  , 'Instant Holograms On Metal Film'),
    ('MPREb_DQq6pUaYzsO', 'Red House Painters'         , 'Red House Painters I'),
    ('MPREb_tgiHsySp92q', 'Xinlisupreme'               , 'Tomorrow Never Comes'),
    ('MPREb_5dJ4JcE3Fah', 'The Beach Boys'             , 'Pet Sounds (40th Anniversary Edition)'),
    ('MPREb_3vajdQZ1KVX', 'The Beach Boys'             , 'Pet Sounds (Original Mono & Stereo Mix)'),
]

# Some history rows are personal uploads with no album behind them, so there
# is no cover art to fetch. The history filter drops videoType OMV/UGC
# entries for the same reason.

DEMO_ALBUMS = [
    "Radiohead In Rainbows", "Talk Talk Spirit of Eden", "Portishead Dummy",
    "Aphex Twin Selected Ambient Works 85-92", "Bjork Homogenic",
    "Massive Attack Mezzanine", "Boards of Canada Music Has the Right",
    "Nick Drake Pink Moon", "Fleetwood Mac Rumours", "Kate Bush Hounds of Love",
]


def hi_res(thumbnails, size=COVER_PX):
    """Largest square cover URL, or None when the art is not square album art."""
    if not thumbnails:
        return None
    url = thumbnails[-1]["url"]
    # i.ytimg.com stills are 16:9 video frames, not cover art, and do not
    # respond to the =wN-hN resize token.
    if "ytimg.com" in url or "=w" not in url:
        return None
    return re.sub(r"=w\d+-h\d+", f"=w{size}-h{size}", url)


def slug(text, limit=40):
    """Filesystem- and human-friendly fragment of a title."""
    text = unicodedata.normalize("NFKD", text or "")
    text = text.encode("ascii", "ignore").decode("ascii").lower()
    text = re.sub(r"[^a-z0-9]+", "-", text).strip("-")
    return (text[:limit].rstrip("-")) or "unknown"


def album_key(artist, album, album_id):
    """Stable identity for de-duplication. Prefer YTM's own album id."""
    if album_id:
        return f"id:{album_id}"
    return f"na:{slug(artist, 80)}|{slug(album, 80)}"


# --------------------------------------------------------------------------
# On timestamps, plainly
#
# There is no played-at time available. get_history() returns items grouped
# under shelves whose titles are coarse buckets -- "Today", "Yesterday",
# "This week", "Last week" -- and ytmusicapi copies that shelf title onto each
# item as `played`. That string is the entirety of the timing information
# YouTube Music's history page carries; there is no per-play timestamp in the
# response for ytmusicapi to expose, so none is invented here.
#
# What *is* reliable is the ordering: the response is reverse-chronological,
# shelf by shelf and within each shelf. So position in that list is the real
# recency signal, and it is recorded per entry as `position` (0 = most recently
# played) along with the bucket in `played` and the wall-clock time of the
# fetch itself in `fetched_at`. Sorting the manifest by `position` therefore
# genuinely orders by recency; the buckets just say how coarse "recent" is.
#
# Note also that get_history() issues one browse call and follows no
# continuations, so it is inherently the newest slice of history rather than a
# paginated walk with a long tail. The --recent cut below is belt and braces:
# it bounds how far back the frame reaches even if that ever changes upstream.
# --------------------------------------------------------------------------
def collect_from_history(yt, recent):
    """
    Most recent `recent` distinct albums from get_history(), newest first.

    De-duplication keeps the *most recent* occurrence of an album: history is
    newest-first, so the first time an album is seen is its latest play, and
    later sightings only bump its play count.
    """
    history = yt.get_history()
    print(f"  history returned {len(history)} items")

    buckets = []
    for item in history:
        b = item.get("played")
        if b and b not in buckets:
            buckets.append(b)
    if buckets:
        print(f"  spanning: {', '.join(buckets)}")

    albums, skipped = {}, {"not_atv": 0, "no_album": 0, "no_art": 0}
    fetched_at = datetime.now(timezone.utc).isoformat(timespec="seconds")

    for position, item in enumerate(history):
        # Both signals are checked: album is None for videos/uploads/podcasts,
        # but the parser is layout-dependent so videoType is the firmer test.
        if item.get("videoType") != ALBUM_VIDEO_TYPE:
            skipped["not_atv"] += 1
            continue
        album = item.get("album")
        if not album or not album.get("name"):
            skipped["no_album"] += 1
            continue
        url = hi_res(item.get("thumbnails"))
        if not url:
            skipped["no_art"] += 1
            continue

        artists = [a["name"] for a in (item.get("artists") or []) if a.get("name")]
        artist = artists[0] if artists else "Unknown Artist"
        key = album_key(artist, album["name"], album.get("id"))

        if key in albums:
            # Already have it from an earlier (== more recent) position. Keep
            # that position; this is only evidence of another play.
            albums[key]["plays"] += 1
            continue

        albums[key] = {
            "key": key,
            "album": album["name"],
            "artist": artist,
            "album_id": album.get("id"),
            "source_url": url,
            "source": "history",
            "plays": 1,
            # Index of the most recent play in the reverse-chronological
            # history list. 0 = the very last thing played.
            "position": position,
            # Coarse bucket from the history shelf: "Today", "Yesterday", ...
            # This is all YouTube Music gives; there is no exact play time.
            "played": item.get("played"),
            "fetched_at": fetched_at,
        }

    print(f"  skipped: {skipped['not_atv']} non-album (video/podcast/upload), "
          f"{skipped['no_album']} without album, {skipped['no_art']} without square art")

    ordered = sorted(albums.values(), key=lambda a: a["position"])
    if len(ordered) > recent:
        print(f"  {len(ordered)} distinct albums in history; keeping the "
              f"{recent} most recent")
        ordered = ordered[:recent]
    return ordered


def collect_manual(yt, pinned):
    """
    Resolve hand-pinned album ids with get_album().

    Unauthenticated, so this works with no credential at all. Each id was
    verified against the specific release intended; the
    expected artist/album are re-checked here so a catalogue change shows up as
    a warning rather than a quietly wrong cover.
    """
    fetched_at = datetime.now(timezone.utc).isoformat(timespec="seconds")
    out = []
    for position, (album_id, want_artist, want_album) in enumerate(pinned):
        try:
            data = yt.get_album(album_id)
        except Exception as exc:
            print(f"  ! get_album failed for {want_artist} - {want_album}: {exc}")
            continue

        artists = [a["name"] for a in (data.get("artists") or []) if a.get("name")]
        artist = artists[0] if artists else want_artist
        title = data.get("title") or want_album
        url = hi_res(data.get("thumbnails"))
        if not url:
            print(f"  ! no square art for {artist} - {title}")
            continue

        if slug(title, 80) != slug(want_album, 80):
            print(f"  ? album title drifted: expected {want_album!r}, got {title!r}")
        if slug(artist, 80) != slug(want_artist, 80):
            print(f"  ? artist drifted: expected {want_artist!r}, got {artist!r}")

        out.append({
            "key": album_key(artist, title, album_id),
            "album": title,
            "artist": ", ".join(artists) if len(artists) > 1 else artist,
            "album_id": album_id,
            "source_url": url,
            "source": "manual",
            "plays": 1,
            # Manual entries have no place in the history ordering. They are
            # ordered as listed, after anything with a real history position.
            "position": None,
            "played": None,
            "fetched_at": fetched_at,
        })
        print(f"  + {out[-1]['artist']} - {title}")
    return out


def collect_from_demo(yt, queries):
    """Placeholder art via unauthenticated album search, to prove the pipeline.

    These are NOT your listening -- they are arbitrary well-known records. They
    are marked "source": "demo" so they can be told apart from real entries and
    removed wholesale.
    """
    fetched_at = datetime.now(timezone.utc).isoformat(timespec="seconds")
    out = {}
    for q in queries:
        try:
            hits = yt.search(q, filter="albums", limit=1)
        except Exception as exc:
            print(f"  ! search failed for {q!r}: {exc}")
            continue
        if not hits:
            print(f"  ! no result for {q!r}")
            continue
        hit = hits[0]
        url = hi_res(hit.get("thumbnails"))
        if not url:
            continue
        artists = [a["name"] for a in (hit.get("artists") or []) if a.get("name")]
        artist = artists[0] if artists else "Unknown Artist"
        key = album_key(artist, hit["title"], hit.get("browseId"))
        out.setdefault(key, {
            "key": key,
            "album": hit["title"],
            "artist": artist,
            "album_id": hit.get("browseId"),
            "source_url": url,
            "source": "demo",
            "plays": 1,
            "position": None,
            "played": None,
            "fetched_at": fetched_at,
        })
        print(f"  + {artist} - {hit['title']}")
    return list(out.values())


def download(entry, n):
    """Fetch one cover, verify it really is square art, write it to covers/."""
    name = f"{n:03d}-{slug(entry['artist'])}-{slug(entry['album'])}.jpg"
    path = COVERS / name
    try:
        resp = requests.get(entry["source_url"], timeout=30)
        resp.raise_for_status()
        img = Image.open(BytesIO(resp.content))
        img.load()
    except Exception as exc:
        print(f"  ! download failed for {entry['artist']} - {entry['album']}: {exc}")
        return None

    w, h = img.size
    # Guard against a non-square or thumbnail-sized image sneaking through.
    if w < 200 or h < 200 or abs(w - h) / max(w, h) > 0.05:
        print(f"  ! rejected {entry['artist']} - {entry['album']}: {w}x{h} not square art")
        return None

    img.convert("RGB").save(path, "JPEG", quality=92)
    entry["file"] = name
    entry["px"] = w
    return name


# Fields that describe *this* sighting rather than the album, and so are
# refreshed on every fetch. Everything else on an existing entry -- its number,
# filename, include flag, and which source first put it there -- is left alone.
VOLATILE = ("plays", "position", "played", "fetched_at", "source_url")


# --------------------------------------------------------------------------
# Same art, different release
#
# build.py guarantees no *cover file* is drawn twice on the frame. That is not
# quite the same as no cover LOOKING like it appears twice: a remaster, an
# anniversary edition, a deluxe reissue and a best-of will happily be four
# distinct album ids carrying one identical piece of artwork. Play a record and
# its 10th-anniversary reissue in the same week and the frame shows the sleeve
# twice, each legitimately "once".
#
# So compare the pixels, not the ids. This is a difference hash: shrink to 9x8
# greyscale and record whether each pixel is brighter than the one to its right,
# giving 64 bits that survive rescaling and JPEG noise but change as soon as the
# picture does. Near-identical art is flagged and the later entry is switched to
# "include": false rather than deleted, so the manifest still records that you
# played it -- flip it back by hand if the two sleeves really are different.
# --------------------------------------------------------------------------
def dhash(path, size=8):
    img = Image.open(path).convert("L").resize((size + 1, size), Image.LANCZOS)
    px = img.load()
    bits = 0
    for y in range(size):
        for x in range(size):
            bits = (bits << 1) | (1 if px[x, y] > px[x + 1, y] else 0)
    return bits


def dedupe_artwork(albums, threshold=4):
    """Flag entries whose cover is visually the same as an earlier one."""
    kept, flagged = [], 0
    for entry in albums:
        path = COVERS / (entry.get("file") or "")
        if not path.exists():
            continue
        try:
            h = dhash(path)
        except Exception:
            continue
        twin = next((k for k in kept if bin(k[0] ^ h).count("1") <= threshold), None)
        if twin and entry.get("include"):
            entry["include"] = False
            entry["duplicate_art_of"] = twin[1]["file"]
            print(f"  = same art as {twin[1]['artist']} - {twin[1]['album']}: "
                  f"excluding {entry['artist']} - {entry['album']}")
            flagged += 1
        elif not twin:
            kept.append((h, entry))
    return flagged


def sort_key(entry):
    """Most recent history entries first, then manual, then everything else."""
    pos = entry.get("position")
    if entry.get("source") == "history" and pos is not None:
        return (0, pos, entry.get("n", 0))
    if entry.get("source") == "manual":
        return (1, entry.get("n", 0), 0)
    return (2, entry.get("n", 0), 0)


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--manual", action="store_true",
                    help="resolve the hand-pinned MANUAL_ALBUMS list instead of "
                         "reading history (no browser.json needed)")
    ap.add_argument("--demo", action="store_true",
                    help="populate arbitrary placeholder covers via unauthenticated "
                         "search -- NOT your listening (no browser.json needed)")
    ap.add_argument("--recent", type=int, default=RECENT_ALBUMS, metavar="N",
                    help=f"keep only the N most recently played distinct albums "
                         f"(default {RECENT_ALBUMS})")
    ap.add_argument("--replace", action="store_true",
                    help="drop history albums that are no longer recent instead of "
                         "merging them with what is already in the manifest. Manual "
                         "entries are kept regardless; use --drop-source to remove them.")
    ap.add_argument("--drop-source", metavar="SOURCE", action="append", default=[],
                    help="purge every existing entry with this \"source\" (e.g. "
                         "demo) before merging. Repeatable.")
    args = ap.parse_args()

    if args.manual and args.demo:
        sys.exit("--manual and --demo are mutually exclusive.")

    from ytmusicapi import YTMusic

    COVERS.mkdir(parents=True, exist_ok=True)

    if args.manual:
        print(f"Manual mode: resolving {len(MANUAL_ALBUMS)} pinned album ids "
              "(unauthenticated).")
        fetched = collect_manual(YTMusic(), MANUAL_ALBUMS)
        mode = "manual"
    elif args.demo:
        print("Demo mode: arbitrary placeholder art. This is NOT your listening.")
        fetched = collect_from_demo(YTMusic(), DEMO_ALBUMS)
        mode = "demo"
    else:
        if not AUTH.exists():
            sys.exit(
                f"No {AUTH.name} in {HERE}.\n"
                "YouTube Music history needs browser authentication -- OAuth is\n"
                "broken upstream (ytmusicapi issue #813). Run ./setup_auth.sh and\n"
                "follow the printed steps, then re-run this script.\n"
                "Meanwhile the hand-pinned list still works: fetch_history.py --manual"
            )
        print(f"Reading listening history (most recent {args.recent} albums)...")
        fetched = collect_from_history(YTMusic(str(AUTH)), args.recent)
        mode = "get_history"

    if not fetched:
        sys.exit("No usable albums found -- nothing written.")

    # Merge with the existing manifest so hand-edited `include` flags and
    # already-assigned numbers survive a re-fetch.
    old, prev_doc = {}, {}
    if MANIFEST.exists():
        prev_doc = json.loads(MANIFEST.read_text())
        for a in prev_doc.get("albums", []):
            if a.get("source") in args.drop_source:
                continue
            old[a["key"]] = a
    dropped = len(prev_doc.get("albums", [])) - len(old)
    if dropped:
        print(f"\nPurged {dropped} existing entries with source in {args.drop_source}.")

    next_n = max((a.get("n", 0) for a in old.values()), default=0) + 1
    albums, seen = [], set()

    for entry in fetched:
        seen.add(entry["key"])
        prior = old.get(entry["key"])
        if prior and (COVERS / prior.get("file", "")).exists():
            # Already have the art. Keep the file, number, include flag and the
            # source that first put it here; refresh only the volatile fields.
            for field in VOLATILE:
                if field in entry:
                    prior[field] = entry[field]
            albums.append(prior)
            continue
        entry["n"] = prior["n"] if prior else next_n
        if not prior:
            next_n += 1
        entry["include"] = prior["include"] if prior else True
        if download(entry, entry["n"]):
            albums.append(entry)

    # Everything already in the manifest that this fetch did not see. Manual
    # entries are ALWAYS kept -- a later authenticated run must merge with the
    # hand-pinned collection, never wipe it. Other sources are kept too unless
    # --replace asks for a hard reset to what is currently recent.
    for key, prior in old.items():
        if key in seen:
            continue
        if not (COVERS / prior.get("file", "")).exists():
            continue
        if args.replace and prior.get("source") != "manual":
            continue
        albums.append(prior)

    albums.sort(key=sort_key)

    print("\nChecking for releases that share the same artwork...")
    twins = dedupe_artwork(albums)
    print(f"  {twins} excluded as visual duplicates." if twins
          else "  none -- every cover is visually distinct.")

    MANIFEST.write_text(json.dumps({
        "generated": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "mode": mode,
        "note": "Entries are ordered most-recently-played first. \"source\" says "
                "where an entry came from: history (get_history), manual "
                "(hand-pinned album id), demo (arbitrary placeholder). Set "
                "\"include\": false to drop a cover from the frame, then re-run "
                "build.py.",
        "recency": "\"position\" is the index of an album's most recent play in "
                   "get_history()'s reverse-chronological list, 0 being the last "
                   "thing played. \"played\" is the coarse shelf bucket (Today, "
                   "Yesterday, ...) -- YouTube Music exposes no per-play "
                   "timestamp, so none is fabricated. \"fetched_at\" is when this "
                   "script read it.",
        "albums": albums,
    }, indent=2, ensure_ascii=False) + "\n")

    included = sum(1 for a in albums if a.get("include"))
    by_source = {}
    for a in albums:
        by_source[a.get("source", "?")] = by_source.get(a.get("source", "?"), 0) + 1
    print(f"\n{len(albums)} albums in manifest ({included} included): "
          + ", ".join(f"{v} {k}" for k, v in sorted(by_source.items())))
    print(f"Covers: {COVERS}")
    print(f"Manifest: {MANIFEST}")
    print("\nNext: ../../ytmusic-venv/bin/python build.py")


if __name__ == "__main__":
    main()
