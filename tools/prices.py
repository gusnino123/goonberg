#!/usr/bin/env python3
"""Auction prices for Goonberg Terminal, from Blizzard's Game Data API.

    tools/prices.py collect <state.json.gz>       one snapshot of every auction house
    tools/prices.py due <state.json.gz>           prints true when today's pack isn't out yet
    tools/prices.py pack <state.json.gz> <dir>    writes the data addons (one per market)
    tools/prices.py published <state.json.gz>     notes that today's pack went out
    tools/prices.py site <state.json.gz> <dir>    writes the JSON feed for goonberg.io

Run by .github/workflows/prices.yml. `collect` needs a free Blizzard API client
(https://develop.battle.net/access/clients) in two environment variables:
    BLIZZARD_CLIENT_ID, BLIZZARD_CLIENT_SECRET
Optional: REGIONS (default "us,eu"; kr and tw work too).

Blizzard's API terms (https://www.blizzard.com/en-us/legal/a2989b50-5f16-43b1-abec-2ae17cc09dd6)
set the rules for this data. What we do: it's only handed to players, free, through the
addon and the goonberg.io website, always credited to Blizzard's Game Data API, and never
kept over 30 days. So nothing older than KEEP_DAYS is kept, here, in the pack or in the
site feed, which leaves a week for a copy that's left lying around (a cache, the GitHub
release, a feed file) to be thrown away; and the addon itself stops using anything over
28 days old. Snapshots are never stored: each one is boiled down to a price and a
quantity per item (and, for the site, its lowest price and the previous snapshot's price).
"""
import calendar
import base64
import datetime
import email.utils
import gzip
import json
import math
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seedlib import DAY, b36, lua_str  # noqa: E402

KEEP_DAYS = 21
PUBLISH_HOUR = 6  # UTC: before Europe wakes up, after the US goes to bed
FORMAT = 2        # Pack.lua reads this version (1: a price a day; 2: a price per SLOT)
SLOT = 6 * 3600   # a price every 6 hours: 28 candles a week instead of 7
SLOTS_PER_DAY = DAY // SLOT
KEEP_SLOTS = KEEP_DAYS * SLOTS_PER_DAY
# Forever has one set of auction houses per ruleset, with the same ids in every region;
# the house id alone says which one it is (the ruleset in the URL is ignored). "Neutral" is
# the Blackwater house (Booty Bay, Gadgetzan, Everlook). A house that calls itself
# something else than it says here is refused: rulesets and factions never mix.
HOUSES = {
    110: ("PvP", "Alliance"), 113: ("PvP", "Horde"), 116: ("PvP", "Neutral"),
    111: ("Normal", "Alliance"), 114: ("Normal", "Horde"), 117: ("Normal", "Neutral"),
    119: ("Roleplay", "Alliance"), 120: ("Roleplay", "Horde"), 121: ("Roleplay", "Neutral"),
    123: ("Roleplay PvP", "Alliance"), 124: ("Roleplay PvP", "Horde"), 125: ("Roleplay PvP", "Neutral"),
}
RULESET_IDS = {"PvP": 1, "Normal": 2, "Roleplay": 3, "Roleplay PvP": 15}
FACTION_WORDS = {"Alliance": ("alliance",), "Horde": ("horde",), "Neutral": ("blackwater", "neutral", "goblin")}
REGIONS = {"us": tuple(RULESET_IDS), "eu": tuple(RULESET_IDS), "kr": ("PvP", "Normal"), "tw": ("PvP", "Normal")}
OAUTH = os.environ.get("BLIZZARD_OAUTH") or "https://oauth.battle.net"
API = os.environ.get("BLIZZARD_API") or "https://%s.api.blizzard.com"


def log(*a):
    print(*a, flush=True)


# --- Blizzard's API --------------------------------------------------------------
class NotModified(Exception):
    pass


def http(url, headers, data=None, tries=4):
    """-> (json or None when there's no such page, response headers)"""
    for attempt in range(tries):
        req = urllib.request.Request(url, data=data, headers=dict(headers, **{"Accept-Encoding": "gzip"}))
        try:
            with urllib.request.urlopen(req, timeout=120) as r:
                body = r.read()
                if r.headers.get("Content-Encoding") == "gzip":
                    body = gzip.decompress(body)
                return json.loads(body.decode("utf-8")), r.headers
        except urllib.error.HTTPError as e:
            if e.code == 304:
                raise NotModified()
            if e.code == 404:
                return None, e.headers
            if e.code in (400, 401, 403) or attempt == tries - 1:
                raise
        except (urllib.error.URLError, OSError, EOFError, ValueError):
            if attempt == tries - 1:
                raise
        time.sleep(2 ** attempt * float(os.environ.get("RETRY_SECONDS") or 3))


def get_token(cid, secret):
    auth = base64.b64encode(("%s:%s" % (cid, secret)).encode()).decode()
    try:
        r, _ = http(OAUTH + "/token", {"Authorization": "Basic " + auth}, data=b"grant_type=client_credentials")
    except urllib.error.HTTPError as e:
        raise SystemExit("Blizzard refused the API client (HTTP %d): check the two BLIZZARD_ secrets." % e.code)
    return r["access_token"]


def api(region, path, token, since=None):
    q = urllib.parse.urlencode({"namespace": "dynamic-forever-" + region, "locale": "en_US"})
    headers = {"Authorization": "Bearer " + token}
    if since:
        headers["If-Modified-Since"] = since
    return http("%s%s?%s" % (API.replace("%s", region), path, q), headers)


def regions():
    out = [r.strip().lower() for r in (os.environ.get("REGIONS") or "us,eu").split(",") if r.strip()]
    for r in out:
        if r not in REGIONS:
            raise SystemExit("Unknown region %r in REGIONS: use us, eu, kr or tw." % r)
    return out


def markets(wanted):
    """-> [(state key, region, house id, ruleset, faction)]"""
    return [("%s:%d" % (region, hid), region, hid, ruleset, faction)
            for region in wanted for hid, (ruleset, faction) in HOUSES.items() if ruleset in REGIONS[region]]


def name_of(x):
    n = x.get("name") if isinstance(x, dict) else None
    if isinstance(n, dict):
        n = n.get("en_US")
    return n or ""


def same_ruleset(x, ruleset):
    """False only when the answer clearly names another ruleset (the field isn't documented)."""
    if isinstance(x, dict) and name_of(x):
        # "Roleplaying PvP", "RP-PvP"... -> which of the two words it has
        n = name_of(x).lower().replace("-", " ")
        rp, pvp = "roleplay" in n or n.startswith("rp"), "pvp" in n
        return (rp, pvp) == ("Roleplay" in ruleset, "PvP" in ruleset)
    x = x.get("id") if isinstance(x, dict) else x
    return x not in RULESET_IDS.values() or x == RULESET_IDS[ruleset]


# --- one snapshot ------------------------------------------------------------------
MARKET_JUMP = 1.5  # History.MARKET_JUMP


def market_price(units):
    """units: [(unit price, quantity)]. The addon's own rule (History.MarketPrice): the
    average unit price of the cheapest 15% of units, at least one, stopping at a price
    jump over 1.5x (so one cheap listing under a wall doesn't average in the wall)."""
    units.sort()
    total = sum(q for _, q in units)
    want = max(1, math.ceil(total * 0.15))
    got = s = 0
    last = None
    for p, q in units:
        if got > 0 and p > last * MARKET_JUMP:
            break
        last = p
        take = min(q, want - got)
        s += p * take
        got += take
        if got >= want:
            break
    return (int(s / got + 0.5) if got else 0), total


def add_listings(listings, units):
    for a in listings or []:
        item = a.get("item")
        item = item.get("id") if isinstance(item, dict) else item
        qty = a.get("quantity") or 1
        unit = a.get("unit_price") or (a.get("buyout") or 0) / qty  # a bid-only auction has no price
        if item and qty > 0 and unit > 0:
            # whole copper, as the game lists them (a buyout split over a stack can leave a fraction)
            units.setdefault(int(item), []).append((math.floor(unit + 0.5), qty))


def snapshot(region, hid, token, since):
    """-> ({item: (price, quantity)}, time, Last-Modified, {item: lowest unit price}).
    Raises NotModified."""
    ruleset, faction = HOUSES[hid]
    path = "/data/wow/ruleset/%d/auctions/%d" % (RULESET_IDS[ruleset], hid)
    data, headers = api(region, path, token, since)
    if not data:
        raise ValueError("no such auction house")
    name = name_of(data)
    if name and not any(w in name.lower() for w in FACTION_WORDS[faction]):
        raise ValueError("expected the %s house, got %r" % (faction, name))
    if not same_ruleset(data.get("ruleset"), ruleset):
        raise ValueError("expected a %s house, got %r" % (ruleset, data.get("ruleset")))
    units = {}
    add_listings(data.get("auctions"), units)
    commodities = data.get("commodities")
    if not isinstance(commodities, list):
        commodities = ((api(region, path + "/commodities", token)[0]) or {}).get("auctions")
    add_listings(commodities, units)
    prices, lows = {}, {}
    for item, u in units.items():
        p, q = market_price(u)  # (sorts u)
        if p > 0:
            prices[item] = (p, q)
            lows[item] = int(u[0][0] + 0.5)
    modified = headers.get("Last-Modified")
    t = email.utils.parsedate_to_datetime(modified).timestamp() if modified else time.time()
    return prices, int(t), modified, lows


# --- the state: per house, the closed days, today's samples and the latest snapshot ----
#   t, lm   when the latest snapshot was taken, and its Last-Modified header
#   now     {item: [price, quantity]} in the latest snapshot
#   day     the day (UTC) `today` belongs to
#   today   {item: [price, quantity, price, quantity...]}
#   hist    {item: "day,price,qty;day,price,qty"} base36, oldest first
#   low     {item: lowest unit price} in the latest snapshot (the site feed only)
#   pt, prev  the snapshot before the latest: its time and {item: price} (the site's 1h change)
def load(path):
    if not os.path.exists(path):
        return {"v": 3, "houses": {}}
    with gzip.open(path, "rt", encoding="utf-8") as f:
        state = json.load(f)
    if state.get("v", 2) < 3:
        upgrade(state)
    return state


def upgrade(state):
    """State 2 kept a price a day (entries by day number); 3 keeps one per SLOT. A day
    becomes its midday slot; the day still being sampled carries on in the current slot."""
    for house in state["houses"].values():
        for item, text in list(house.get("hist", {}).items()):
            out = []
            for e in text.split(";"):
                d, p, q = e.split(",")
                out.append("%s,%s,%s" % (b36(int(d, 36) * SLOTS_PER_DAY + SLOTS_PER_DAY // 2), p, q))
            house["hist"][item] = ";".join(out)
        if house.get("t"):
            house["day"] = house["t"] // SLOT
        elif house.get("day") is not None:
            house["day"] = house["day"] * SLOTS_PER_DAY
    state["v"] = 3


def save(path, state):
    tmp = path + ".new"
    with gzip.open(tmp, "wt", encoding="utf-8", compresslevel=6) as f:
        json.dump(state, f, separators=(",", ":"))
    os.replace(tmp, path)  # never half a file


def median(values):
    values = sorted(values)
    n = len(values)
    mid = n // 2
    return values[mid] if n % 2 else (values[mid - 1] + values[mid]) / 2


def day_value(samples):
    """A slot's price is the median of its snapshots, its quantity the average listed.
    (house["day"] and the entries' first field are slot numbers: t // SLOT.)"""
    return int(median(samples[0::2]) + 0.5), max(1, int(sum(samples[1::2]) / (len(samples) / 2) + 0.5))


def entry_day(entry):
    return int(entry.split(",", 1)[0], 36)


def prune(house, day):
    """Drops everything older than KEEP_DAYS days (KEEP_SLOTS slots; this one counts)."""
    first = day - KEEP_SLOTS + 1
    for item in list(house["hist"]):
        entries = house["hist"][item].split(";")
        if entry_day(entries[0]) >= first:
            continue
        entries = [e for e in entries if entry_day(e) >= first]
        if entries:
            house["hist"][item] = ";".join(entries)
        else:
            del house["hist"][item]


def close_day(house):
    for item, samples in house["today"].items():
        p, q = day_value(samples)
        entry = "%s,%s,%s" % (b36(house["day"]), b36(p), b36(q))
        old = house["hist"].get(item)
        house["hist"][item] = old + ";" + entry if old else entry
    house["today"] = {}


def add_snapshot(house, prices, t, modified, lows=None):
    day = t // SLOT
    if house.get("day") is not None and day != house["day"]:
        close_day(house)
    house["day"] = day
    prune(house, day)
    if house.get("t") and house.get("now"):
        house["pt"], house["prev"] = house["t"], {i: v[0] for i, v in house["now"].items()}
    house["low"] = {str(i): v for i, v in (lows or {}).items()}
    house["t"], house["lm"] = t, modified
    house["now"] = {str(i): [p, q] for i, (p, q) in prices.items()}
    for item, (p, q) in prices.items():
        house["today"].setdefault(str(item), []).extend((p, q))


def prune_all(state):
    """Every house, also one that Blizzard stopped updating or that isn't read any more."""
    today = int(time.time()) // SLOT
    for key, house in state["houses"].items():
        if house.get("t") and today - house["t"] // SLOT >= KEEP_SLOTS:
            state["houses"][key] = {"today": {}, "hist": {}, "now": {}}
        else:
            prune(house, today)


def collect(path):
    cid, secret = os.environ.get("BLIZZARD_CLIENT_ID"), os.environ.get("BLIZZARD_CLIENT_SECRET")
    if not cid or not secret:
        raise SystemExit("BLIZZARD_CLIENT_ID and BLIZZARD_CLIENT_SECRET aren't set.")
    wanted = markets(regions())
    state = load(path)
    prune_all(state)
    save(path, state)  # before anything can fail: old data goes even if Blizzard's API is gone
    token = get_token(cid, secret)
    ok = failed = 0
    for key, region, hid, ruleset, faction in wanted:
        label = "%s %d (%s %s)" % (region.upper(), hid, ruleset, faction)
        house = state["houses"].setdefault(key, {"today": {}, "hist": {}, "now": {}})
        try:
            prices, t, modified, lows = snapshot(region, hid, token, house.get("lm"))
        except NotModified:
            log(label + ": no change")
            ok += 1
            continue
        except Exception as e:  # one house failing must not lose the others
            log("::warning::%s: %s: %s" % (label, type(e).__name__, e))
            failed += 1
            continue
        before = house.get("t") or 0
        if t <= before:
            log(label + ": no change")
            ok += 1
            continue
        # a snapshot with most of the market missing is an outage, not a crash in supply
        if not prices or (t - before < DAY and len(prices) < 0.3 * len(house["now"])):
            log("::warning::%s: only %d items (%d last time), skipped" % (label, len(prices), len(house["now"])))
            failed += 1
            continue
        add_snapshot(house, prices, t, modified, lows)
        log("%s: %d items" % (label, len(prices)))
        ok += 1
    save(path, state)
    log("%d houses fine, %d failed, %.1f MB kept" % (ok, failed, os.path.getsize(path) / 1e6))
    return 0 if ok else 1


# --- the data addons ------------------------------------------------------------------
def addon_name(region, ruleset, faction):
    # the same name Pack.lua looks for
    return "GoonbergData_%s_%s_%s" % (region.upper(), ruleset.replace(" ", ""), faction)


def market_lua(key, house):
    """One market's Lua file. Per item: "price,qty" in the latest snapshot (0,0 when not
    listed), then ";day,price,qty" per day, oldest first. All base36, days from `base`."""
    first = house["day"] - KEEP_SLOTS + 1
    series, days = {}, set()
    for item, text in house["hist"].items():
        for e in text.split(";"):
            d, p, q = e.split(",")
            d = int(d, 36)
            if d >= first:
                series.setdefault(int(item), []).append((d, p, q))
                days.add(d)
    for item, samples in house["today"].items():
        p, q = day_value(samples)
        series.setdefault(int(item), []).append((house["day"], b36(p), b36(q)))
        days.add(house["day"])
    base = min(days)
    out = [
        "-- Auction House prices for Goonberg Terminal, %s." % key,
        "-- Source: Blizzard Entertainment's Game Data API. The prices are Blizzard's, provided as is,",
        "-- for your own use with Goonberg Terminal. Not affiliated with or endorsed by Blizzard.",
        "-- Rebuilt every day; don't edit.",
        "GoonbergPack = {",
        "  v = %d," % FORMAT,
        "  market = %s," % lua_str(key),
        "  t = %d," % house["t"],
        "  slot = %d," % SLOT,
        "  base = %d," % base,
        '  days = "%s",' % " ".join(b36(d - base) for d in sorted(days)),
        "  items = {",
    ]
    for item in sorted(series):
        p, q = house["now"].get(str(item), (0, 0))
        out.append('[%d]="%s,%s;%s",' % (item, b36(p), b36(q), ";".join(
            "%s,%s,%s" % (b36(d - base), p2, q2) for d, p2, q2 in series[item])))
    out += ["}}", ""]
    return "\n".join(out), len(series)


def interface():
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    with open(os.path.join(root, "GoonbergTerminal.toc"), encoding="utf-8") as f:
        for line in f:
            if line.startswith("## Interface:"):
                return line.split(":", 1)[1].strip()
    raise SystemExit("No Interface line in GoonbergTerminal.toc")


def pack(path, out_dir):
    state, number, now, newest, made = load(path), interface(), time.time(), 0, 0
    for state_key, region, _, ruleset, faction in markets(regions()):
        house = state["houses"].get(state_key) or {}
        key = "%s %s - %s" % (region.upper(), ruleset, faction)
        if not house.get("t") or now - house["t"] > 2 * DAY:
            log("::warning::%s: no recent snapshot, left out" % key)
            continue
        text, n = market_lua(key, house)
        name = addon_name(region, ruleset, faction)
        folder = os.path.join(out_dir, name)
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "Data.lua"), "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        version = time.strftime("%Y.%m.%d", time.gmtime(house["t"]))
        toc = "\n".join([
            "## Interface: " + number,
            "## Title: Goonberg Data |cff9e998f(%s)|r" % key.replace("- Neutral", "- Neutral AH"),
            "## Notes: Daily Auction House prices for Goonberg Terminal, from Blizzard's Game Data API. Loaded only on this market. Not affiliated with or endorsed by Blizzard.",
            "## Author: Goonberg Terminal",
            "## Version: " + version,
            "## Group: GoonbergTerminal",
            "## LoadOnDemand: 1",
            "## Dependencies: GoonbergTerminal",
            "", "Data.lua", ""])
        for suffix in ("", "_Camelot"):  # the same two the main addon has
            with open(os.path.join(folder, name + suffix + ".toc"), "w", encoding="utf-8", newline="\n") as f:
                f.write(toc)
        log("%s: %d items, %.1f MB" % (key, n, len(text) / 1e6))
        newest, made = max(newest, house["t"]), made + 1
    if not made:
        raise SystemExit("No market has recent prices: nothing to publish.")
    with open(os.path.join(out_dir, "version"), "w") as f:
        f.write(time.strftime("%Y.%m.%d", time.gmtime(newest)) + "\n")
    return 0


# --- the goonberg.io feed ----------------------------------------------------------------
SITE_FORMAT = 1
SITE_ITEMS = 300    # per market: the most gold listed (price x quantity)...
SITE_MOVERS = 50    # ...plus the biggest 24-hour movers among items listed in some depth
MOVER_MIN_QTY = 20
CREDIT = "Auction data from Blizzard Entertainment's Game Data API"


def iso(t):
    return datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def site_key(region, ruleset, faction):
    return "%s-%s-%s" % (region, ruleset.lower().replace(" ", "-"), faction.lower())


def site_label(region, ruleset, faction):
    return "%s · %s · %s" % (region.upper(), ruleset, "Neutral AH" if faction == "Neutral" else faction)


def pct(ref, cur):
    return round((cur - ref) / ref * 100, 1) if ref and ref > 0 and cur > 0 else None


CHANGE_MIN_QTY = 5  # a change needs this many listed, then and now: under that, one troll auction
                    # stands in for the market. (No cap on the size of a move: most moves over
                    # threefold hold at the new price. A price that isn't the market's is an outlier.)


def change(then, price, qty):
    """The % change from an earlier (price, quantity) to now, or None when it would only
    measure a mislisting: one troll auction standing in for the market at either end
    (under CHANGE_MIN_QTY listed)."""
    if not then or qty < CHANGE_MIN_QTY:
        return None
    ref, ref_qty = then
    if ref <= 0 or price <= 0 or (ref_qty is not None and ref_qty < CHANGE_MIN_QTY):
        return None
    return pct(ref, price)


OUTLIER = 10.0      # a price over 10x away from the item's usual price is an outlier
OUTLIER_DAYS = 7    # ...the usual price being the median of its last week of 6-hour slots
OUTLIER_MIN_POINTS = 3


# Until 2 December 2026 the collector kept one price a day, by an older rule; upgrade() set
# each at its day's midday slot. Some are 10-20x under every 6-hour price since, so the feed
# doesn't work out a change or a usual price from them. (They age out of the history anyway.)
DAILY_UNTIL = calendar.timegm((2026, 12, 2, 12, 0, 0)) // SLOT


def usual_price(entries, t):
    """The item's usual price: the median of its 6-hour slots of the last OUTLIER_DAYS
    days (the current slot not counted), or None with under OUTLIER_MIN_POINTS of them."""
    first = t // SLOT - OUTLIER_DAYS * SLOTS_PER_DAY
    prices = [p for d, p, _ in entries if first <= d < t // SLOT]
    return int(median(prices) + 0.5) if len(prices) >= OUTLIER_MIN_POINTS else None


def is_outlier(price, usual):
    return bool(usual) and not 1 / OUTLIER <= price / usual <= OUTLIER


def price_back(entries, t, back):
    """The (price, quantity) of the last 6-hour slot that ended by t - back, or the slot before it (for
    a week back, any of that day's slots: the backfill has one a day): a real price from
    at least that long ago, never a later one standing in."""
    want = (t - back) // SLOT - 1
    reach = SLOTS_PER_DAY if back >= 7 * DAY else 2
    found = None
    for d, p, q in entries:
        if want - reach < d <= want:
            found = (p, q)
    return found


INDEX_NAME = "Goonberg Index"
INDEX_SIZE = 25        # the same basket size as in game (History.lua)...
INDEX_MIN_QTY = 20     # ...each with 20+ listed in both slots
INDEX_CLAMP = (0.8, 1.25)  # one item's step is capped at -20%/+25%, as in game
INDEX_MAX_WEIGHT = 0.10    # and here no item weighs more than 10% of a step
INDEX_MIN_POINTS = 8


def goonberg_index(house, hist):
    """The Goonberg Index, worked out the way the addon does (History.lua), from the
    6-hour slots: it starts at 100, and each step moves it by the weighted geometric
    mean of the price changes of the 25 busiest items priced in both slots (20+ listed
    in both, each move capped at -20%/+25%). The addon weighs by gold sold in a week;
    Blizzard's data has no sales, so here it's gold listed, taken from both slots so the
    basket doesn't lean toward items that were briefly overpriced (at most 10% each). The last
    point is the current slot so far. None with fewer than INDEX_MIN_POINTS points."""
    series = {item: {d: (p, q) for d, p, q in entries} for item, entries in hist.items()}
    day = house.get("day")
    if day is not None:
        for item, samples in house["today"].items():
            if samples:
                series.setdefault(item, {})[day] = day_value(samples)
    slots = sorted({d for s in series.values() for d in s})
    if len(slots) < INDEX_MIN_POINTS:
        return None
    lo, hi = INDEX_CLAMP
    value, points, members = 100.0, [[slots[0] * SLOT, 100.0]], 0
    for a, b in zip(slots, slots[1:]):
        cands = []
        for item, s in series.items():
            pa, pb = s.get(a), s.get(b)
            if pa and pb and pa[0] > 0 and pb[0] > 0 and pa[1] >= INDEX_MIN_QTY and pb[1] >= INDEX_MIN_QTY:
                cands.append((math.sqrt(pa[0] * pa[1] * pb[0] * pb[1]), int(item), pb[0] / pa[0]))  # (both slots: no lean)
        cands.sort(key=lambda c: (-c[0], c[1]))
        cands = cands[:INDEX_SIZE]
        members = len(cands)
        if cands:
            cap = sum(w for w, _, _ in cands) * INDEX_MAX_WEIGHT
            num = den = 0.0
            for w, _, r in cands:
                w = min(w, cap)
                num += w * math.log(min(hi, max(lo, r)))
                den += w
            value *= math.exp(num / den)
        points.append([b * SLOT, round(value, 2)])
    back = {s: v for (s, v) in zip(slots, (p[1] for p in points))}
    ref = back.get(slots[-1] - SLOTS_PER_DAY)
    return {
        "name": INDEX_NAME, "value": points[-1][1],
        "c24": round((points[-1][1] - ref) / ref * 100, 1) if ref else None,
        "members": members, "series": points,
    }


SEED = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Seed", "Data.lua")
BACKFILL_SOURCE = "Goonberg players' own scans"


def seed_name(region, ruleset, faction):
    """The addon's name for a market ("US PvP - Horde", "US PvP - Neutral AH")."""
    return "%s %s - %s" % (region.upper(), ruleset, "Neutral AH" if faction == "Neutral" else faction)


def backfill(hist, seed, first):
    """Fills the days before Blizzard's data starts with the addon's seed: players' own
    scans, one price a day, set in the middle slot of its day. Only for the feed's files:
    it's never saved with the collected history. -> the first collected slot, or None."""
    start = min((d for entries in hist.values() for d, _, _ in entries), default=None)
    if not seed or start is None:
        return None
    added = False
    for item, days in seed.items():
        old = [(d * SLOTS_PER_DAY + 2, p, q) for d, (p, q) in sorted(days.items())
               if p > 0 and first <= d * SLOTS_PER_DAY + 2 < start]
        if old:
            hist[str(item)] = old + hist.get(str(item), [])
            added = True
    return start if added else None


def market_json(key, label, house, seed=None):
    t = house["t"]
    first = t // SLOT - KEEP_SLOTS + 1  # (never anything over KEEP_DAYS old)
    hist = {}
    for item, text in house["hist"].items():
        hist[item] = [(int(d, 36), int(p, 36), int(q, 36)) for d, p, q in (e.split(",") for e in text.split(";")) if int(d, 36) >= first]
    daily = {(item, d) for item, entries in hist.items() for d, _, _ in entries if d <= DAILY_UNTIL}
    filled = backfill(hist, seed, first)
    lows, prev = house.get("low") or {}, house.get("prev") or {}
    hour_ok = house.get("pt") and 1800 <= t - house["pt"] <= 2 * 3600
    rows, listed = [], 0
    for item, (p, q) in house["now"].items():
        if p <= 0 or q <= 0:
            continue
        listed += q
        h = [e for e in hist.get(item, []) if (item, e[0]) not in daily]
        # A price far from the item's usual one (a troll auction, or a few stragglers under
        # a wall selling out) is marked, and no change is worked out from or to it.
        usual = usual_price(h, t)
        odd = is_outlier(p, usual)

        def since(back):
            then = price_back(h, t, back)
            return None if odd or not then or is_outlier(then[0], usual) else change(then, p, q)

        rows.append({
            "id": int(item), "name": None, "cat": None, "price": p, "low": lows.get(item), "qty": q,
            "usual": usual, "outlier": odd,
            "c1": change((prev.get(item), None), p, q) if hour_ok and prev.get(item) and not odd else None,
            "c24": since(DAY),
            "c7": since(7 * DAY),
            "sold": None,
        })
    # (an outlier ranks by its usual price, so one 400g troll auction isn't a deep market)
    gold = lambda r: (r["usual"] if r["outlier"] else r["price"]) * r["qty"]
    rows.sort(key=lambda r: (-gold(r), r["id"]))
    keep = rows[:SITE_ITEMS]
    movers = sorted((r for r in rows[SITE_ITEMS:] if r["c24"] is not None and r["qty"] >= MOVER_MIN_QTY),
                    key=lambda r: (-abs(r["c24"]), r["id"]))
    keep += movers[:SITE_MOVERS]
    return {
        "format": SITE_FORMAT, "key": key, "label": label, "updated": iso(t),
        "index": goonberg_index(house, hist),
        "backfill": {"source": BACKFILL_SOURCE, "until": iso(filled * SLOT)} if filled else None,
        "summary": {"listed": listed, "traded": None},
        "items": keep,
    }


def site(path, out_dir):
    state, now, entries = load(path), time.time(), []
    import seedlib
    seeds = seedlib.read_seed(SEED)
    folder = os.path.join(out_dir, "v1", "market")
    os.makedirs(folder, exist_ok=True)
    for state_key, region, _, ruleset, faction in markets(regions()):
        house = state["houses"].get(state_key) or {}
        key, label = site_key(region, ruleset, faction), site_label(region, ruleset, faction)
        if not house.get("t") or now - house["t"] > 2 * DAY or not house.get("now"):
            continue  # (the upload deletes its old file)
        doc = market_json(key, label, house, seeds.get(seed_name(region, ruleset, faction)))
        with open(os.path.join(folder, key + ".json"), "w", encoding="utf-8", newline="\n") as f:
            json.dump(doc, f, separators=(",", ":"), ensure_ascii=False)
        entries.append({"key": key, "region": region, "ruleset": ruleset.lower().replace(" ", "-"),
                        "faction": faction.lower(), "label": label, "updated": iso(house["t"])})
        log("%s: %d items" % (key, len(doc["items"])))
    with open(os.path.join(out_dir, "v1", "markets.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"format": SITE_FORMAT, "generated": iso(now), "credit": CREDIT, "markets": entries},
                  f, separators=(",", ":"), ensure_ascii=False)
    return 0


def due(path):
    now = time.gmtime()
    out = load(path).get("published") != int(time.time()) // DAY and now.tm_hour >= PUBLISH_HOUR
    print("true" if out else "false")
    return 0


def published(path):
    state = load(path)
    state["published"] = int(time.time()) // DAY
    save(path, state)
    return 0


def main(argv):
    commands = {"collect": (collect, 1), "due": (due, 1), "pack": (pack, 2), "published": (published, 1), "site": (site, 2)}
    fn, n = commands.get(argv[0] if argv else "", (None, 0))
    if not fn or len(argv) != n + 1:
        print(__doc__.split("\n\n")[1])
        return 2
    return fn(*argv[1:])


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
