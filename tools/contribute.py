#!/usr/bin/env python3
"""Checks a player's shared price history before it can go into Seed/Data.lua.

    tools/contribute.py fetch <issue body file> <out dir>   downloads the attached file
    tools/contribute.py check <GoonbergShare.lua>            exits 1 with why if it's wrong

Run by .github/workflows/history.yml for the "Share price history" form. Anyone can fill
that in, so nothing is trusted: the attachment must be a GoonbergShare.lua (zipped or
not) from GitHub's own attachment storage, within size limits, holding exactly what
/goon share writes (market names with a faction, item numbers, and per item a list of
time, price, quantity, sold) and nothing else, every number in range. build_seed.py
then reads only prices from it, drops ones far off the usual, and a pull request shows
what it would add: a person merges it.
"""
import io
import json
import os
import re
import struct
import sys
import time
import urllib.request
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seedlib import Reader  # noqa: E402

MAX_DOWNLOAD = 8 * 1024 * 1024
MAX_FILE = 24 * 1024 * 1024
MAX_ZIP_ENTRIES = 8
MAX_CENTRAL_DIRECTORY = 64 * 1024
MAX_COMPRESSION_RATIO = 25
# The shipped history has 7,309 items today; 500,000 points leaves room for more
# than one daily point per item across the addon's full 60-day sharing window.
MAX_TOKENS = 5_000_000
MAX_TOKEN_LENGTH = 256
MAX_NESTING = 12
MAX_TABLE_ENTRIES = 2_250_000
MAX_MARKETS = 64
MAX_ITEMS = 50_000
MAX_POINTS = 500_000
DAY = 86400
URL = re.compile(r"https://github\.com/(?:user-attachments/files/\d+/[\w.\-]+|[\w.\-]+/[\w.\-]+/files/\d+/[\w.\-]+)")
MARKET = re.compile(r"^[A-Za-z0-9' ]{0,48} - (Alliance|Horde|Neutral)$")
TOP_KEYS = {"v", "built", "realms"}
EOCD = struct.Struct("<4s4H2LH")


class Bad(Exception):
    pass


def zip_entries(data):
    """Return bounded ZIP metadata without letting ZipFile expand a huge directory."""
    start = max(0, len(data) - EOCD.size - 0xffff)
    offset = data.rfind(b"PK\x05\x06", start)
    if offset < 0 or offset + EOCD.size > len(data):
        raise Bad("The zip directory couldn't be read.")
    fields = EOCD.unpack_from(data, offset)
    _, disk, directory_disk, disk_entries, entries, size, directory_offset, comment = fields
    if offset + EOCD.size + comment != len(data):
        raise Bad("The zip has unsupported trailing data.")
    if disk or directory_disk or disk_entries != entries:
        raise Bad("Multi-part zip files aren't supported.")
    if entries < 1 or entries > MAX_ZIP_ENTRIES or size > MAX_CENTRAL_DIRECTORY:
        raise Bad("The zip contains too many entries or too much metadata.")
    if directory_offset + size != offset:
        raise Bad("ZIP64 and malformed zip directories aren't supported.")
    return entries


def attachment_data(data):
    """Return a plain GoonbergShare.lua after bounded archive admission."""
    if data[:2] != b"PK":
        if len(data) > MAX_FILE:
            raise Bad("GoonbergShare.lua is too big.")
        return data

    expected_entries = zip_entries(data)
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        infos = archive.infolist()
        if len(infos) != expected_entries:
            raise Bad("The zip directory couldn't be read.")
        # Finder can add AppleDouble metadata beside an ordinary saved file.
        # Ignore it in the bounded directory without decompressing it.
        files = [info for info in infos if not info.is_dir()
                 and not info.filename.startswith("__MACOSX/")]
        if len(files) != 1 or os.path.basename(files[0].filename) != "GoonbergShare.lua":
            raise Bad("The zip has to hold one file, GoonbergShare.lua.")
        info = files[0]
        if info.flag_bits & 1 or info.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
            raise Bad("The zip uses unsupported encryption or compression.")
        if info.file_size > MAX_FILE:
            raise Bad("GoonbergShare.lua is too big.")
        if info.file_size > max(1024, info.compress_size * MAX_COMPRESSION_RATIO):
            raise Bad("GoonbergShare.lua is compressed unusually heavily.")
        with archive.open(info) as src:
            contents = src.read(MAX_FILE + 1)
        if len(contents) > MAX_FILE:
            raise Bad("GoonbergShare.lua is too big.")
        return contents


def fetch(body_path, out_dir):
    body = open(body_path, encoding="utf-8", errors="replace").read()
    urls = URL.findall(body)
    if not urls:
        raise Bad("There's no attached file. Drag the zipped GoonbergShare.lua into the form's box.")
    url = urls[0]
    req = urllib.request.Request(url, headers={"User-Agent": "goonberg-history"})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = r.read(MAX_DOWNLOAD + 1)
    if len(data) > MAX_DOWNLOAD:
        raise Bad("The attachment is over 8 MB.")
    data = attachment_data(data)
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, "GoonbergShare.lua")
    with open(out, "wb") as f:
        f.write(data)
    return out


def num(x, lo, hi, what):
    if isinstance(x, bool) or not isinstance(x, (int, float)) or x != x or not lo <= x <= hi:
        raise Bad("A %s is out of range (%r)." % (what, x))
    return x


def keys_are(value, allowed, required=()):
    return (isinstance(value, dict) and all(key in allowed for key in value)
            and all(key in value for key in required))


def check(path, now=None):
    now = now or int(time.time())
    with open(path, "rb") as f:
        contents = f.read(MAX_FILE + 1)
    if len(contents) > MAX_FILE:
        raise Bad("GoonbergShare.lua is too big.")
    text = contents.decode("utf-8", errors="strict")
    if "function" in text or "--[[" in text:
        raise Bad("That isn't a file /goon share wrote.")
    r = Reader(text, max_tokens=MAX_TOKENS, max_depth=MAX_NESTING,
               max_entries=MAX_TABLE_ENTRIES, max_token_length=MAX_TOKEN_LENGTH,
               list_arrays=True)
    top = {}
    while r.peek()[0]:
        name = r.take()[1]
        r.take("=")
        top[name] = r.value()
    if len(top) != 1 or "GoonbergShareDB" not in top:
        raise Bad("That isn't GoonbergShare.lua (it should hold GoonbergShareDB only).")
    db = top["GoonbergShareDB"]
    if (not keys_are(db, TOP_KEYS, {"v", "realms"}) or db.get("v") != 1
            or not isinstance(db.get("realms"), dict)):
        raise Bad("GoonbergShare.lua is from another version or was changed: run /goon share again.")
    if len(db["realms"]) > MAX_MARKETS:
        raise Bad("GoonbergShare.lua holds too many markets.")
    summary = {}
    total_items = total_points = 0
    for key, market in db["realms"].items():
        if not isinstance(key, str) or not MARKET.match(key):
            raise Bad("%r isn't a market name." % (key,))
        if not keys_are(market, {"items"}, {"items"}) or not isinstance(market["items"], dict):
            raise Bad("%s holds more than prices." % key)
        total_items += len(market["items"])
        if total_items > MAX_ITEMS:
            raise Bad("GoonbergShare.lua holds too many items.")
        items = points = 0
        first = last = None
        for item, it in market["items"].items():
            num(item, 1, 10 ** 7, "item number")
            if not keys_are(it, {"h"}, {"h"}):
                raise Bad("An item holds more than prices.")
            h = it["h"]
            if isinstance(h, (dict, list)) and len(h) > MAX_POINTS * 4:
                raise Bad("GoonbergShare.lua holds too many price points.")
            h = [h[i] for i in range(1, len(h) + 1)] if isinstance(h, dict) else h
            if not isinstance(h, list) or not h or len(h) % 4:
                raise Bad("An item's history isn't time, price, quantity, sold.")
            total_points += len(h) // 4
            if total_points > MAX_POINTS:
                raise Bad("GoonbergShare.lua holds too many price points.")
            for i in range(0, len(h), 4):
                t = num(h[i], now - 120 * DAY, now + 3600, "time")
                num(h[i + 1], 0, 99999999999, "price")  # (WoW's highest price: 9,999,999g 99s 99c)
                num(h[i + 2], 0, 10 ** 7, "quantity")
                num(h[i + 3], 0, 10 ** 7, "sold")
                first = t if first is None else min(first, t)
                last = t if last is None else max(last, t)
            items, points = items + 1, points + len(h) // 4
        summary[key] = {"items": items, "prices": points,
                        "from": time.strftime("%b %d", time.gmtime(first)) if first else "-",
                        "to": time.strftime("%b %d", time.gmtime(last)) if last else "-"}
    if not summary:
        raise Bad("It holds no prices: scan the Auction House, then /goon share.")
    return summary


def main(argv):
    try:
        if argv[:1] == ["fetch"]:
            print(fetch(argv[1], argv[2]))
        elif argv[:1] == ["check"]:
            print(json.dumps(check(argv[1])))
        else:
            sys.exit(__doc__)
    except Bad as e:
        print(str(e))
        sys.exit(1)
    except (UnicodeDecodeError, ValueError, KeyError, IndexError, zipfile.BadZipFile) as e:
        print("The file couldn't be read (%s). Run /goon share again and attach the new one." % type(e).__name__)
        sys.exit(1)


if __name__ == "__main__":
    main(sys.argv[1:])
