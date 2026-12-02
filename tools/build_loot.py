#!/usr/bin/env python3
"""Build Loot/Data.lua (bundled dungeon loot tables) from Dungeon Codex.

Usage:
    DUNGEON_CODEX_COMMIT="8118ef220e7e9dbb4fd3aa923a579ae3bec81d67"
    DUNGEON_CODEX_DIR="$(mktemp -d)"
    git init "$DUNGEON_CODEX_DIR"
    git -C "$DUNGEON_CODEX_DIR" remote add origin https://github.com/dldvlpr-addons-wow/dungeonCodex
    git -C "$DUNGEON_CODEX_DIR" fetch --depth 1 origin "$DUNGEON_CODEX_COMMIT"
    git -C "$DUNGEON_CODEX_DIR" checkout --detach FETCH_HEAD
    python tools/build_loot.py "$DUNGEON_CODEX_DIR"

Pass another full, reviewed commit ID as the second argument to update the pin.

Dungeon Codex (GPL-2.0) bundles WoW Forever dungeon loot: bosses and their items from
AtlasLootClassic (GPL-2.0), with Forever drop chances and new items from
foreverchanges.pro. Goonberg uses the bosses (creature IDs), their loot and the drop
chances; everything else in it (maps, tactics, quests) is left out.

Its tools/foreverchanges.json also has what Data.lua leaves out, and that's where
most rare Bind on Equip drops are: each dungeon's trash table, chests and other
objects, and a few bosses. Those are added too (quest items are not).
Data.lua is parsed as data; supplier-controlled Lua is never executed.
"""
import json
import os
import re
import subprocess
import sys
import time

if __package__:
    from .seedlib import Reader
else:
    from seedlib import Reader

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Loot", "Data.lua")
MAX_DATA_LUA_BYTES = 8 * 1024 * 1024
DEFAULT_DUNGEON_CODEX_COMMIT = "8118ef220e7e9dbb4fd3aa923a579ae3bec81d67"
DEFAULT_DUNGEON_COUNT = 29
SPECIAL = {"Ragefire": "Ragefire Chasm", "Deadmines": "The Deadmines", "Stockade": "The Stockade",
           "Gnomeregan": "Gnomeregan", "Uldaman": "Uldaman", "Maraudon": "Maraudon",
           "Scholomance": "Scholomance", "Stratholme": "Stratholme"}


class SourcePinError(ValueError):
    """The supplied checkout does not match the reviewed upstream revision."""


class LuaDataError(ValueError):
    """Data.lua contains syntax outside the supported data-only subset."""


def parse_namespace_tables(source):
    """Read literal namespace assignments without compiling or executing Lua."""
    if len(source.encode("utf-8")) > MAX_DATA_LUA_BYTES:
        raise LuaDataError("Lua data exceeds the parser size limit")
    try:
        reader = Reader(source.lstrip("\ufeff"), max_depth=64, max_entries=500_000)
        reader.take("local")
        first_kind, _ = reader.take()
        if first_kind != "name":
            raise ValueError("the first addon local must be a name")
        reader.take(",")
        namespace_kind, namespace = reader.take()
        if namespace_kind != "name":
            raise ValueError("the addon namespace must be a name")
        reader.take("=")
        reader.take("...")
        if reader.peek()[1] == ";":
            reader.take(";")

        assignments = {}
        while reader.peek()[0] is not None:
            target_kind, target = reader.take()
            if target_kind != "name" or target != namespace:
                raise ValueError("only assignments to the addon namespace are allowed")
            reader.take(".")
            field_kind, field = reader.take()
            if field_kind != "name":
                raise ValueError("namespace fields must be names")
            if field in assignments:
                raise ValueError("duplicate namespace field %s" % field)
            reader.take("=")
            assignments[field] = reader.value()
            if reader.peek()[1] == ";":
                reader.take(";")
        return assignments
    except (IndexError, KeyError, TypeError, ValueError) as exc:
        raise LuaDataError("Lua data is not a literal namespace table: %s" % exc) from exc


def parse_dungeons(source):
    dungeons = parse_namespace_tables(source).get("Dungeons")
    if not isinstance(dungeons, dict):
        raise LuaDataError("Data.lua must assign a literal NS.Dungeons table")
    return dungeons


def _git_text(src, *args):
    return subprocess.check_output(
        ["git", "--no-replace-objects", "--no-pager", "-C", src] + list(args), text=True, encoding="utf-8",
        stderr=subprocess.STDOUT)


def pinned_sources(src, expected_commit):
    """Read source blobs only after HEAD matches a full, caller-reviewed commit ID."""
    expected_commit = expected_commit.lower()
    if not re.fullmatch(r"(?:[0-9a-f]{40}|[0-9a-f]{64})", expected_commit):
        raise SourcePinError("expected commit must be a full 40- or 64-character object ID")
    head = _git_text(src, "rev-parse", "--verify", "HEAD^{commit}").strip().lower()
    if head != expected_commit:
        raise SourcePinError("checkout HEAD does not match the reviewed commit")
    metadata = _git_text(src, "show", "-s", "--format=%H %cs", expected_commit).strip()
    resolved, _, date = metadata.partition(" ")
    if resolved.lower() != expected_commit or not date:
        raise SourcePinError("Git did not resolve the reviewed commit exactly")
    data_lua = _git_text(src, "show", "%s:Data.lua" % expected_commit)
    try:
        extras_json = _git_text(src, "show", "%s:tools/foreverchanges.json" % expected_commit)
    except subprocess.CalledProcessError:
        extras_json = None
    return data_lua, extras_json, "%s %s" % (expected_commit, date)


def english(key):
    if key in SPECIAL:
        return SPECIAL[key]
    words = re.sub(r"(?<=[a-z])(?=[A-Z])", " ", key).split(" ")
    small = {"Of", "The", "And"}
    return " ".join(w.lower() if i > 0 and w in small else w for i, w in enumerate(words))


def lua_str(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'


def num(v):
    v = float(v)
    return ("%d" % v) if v == int(v) else ("%.2f" % v).rstrip("0").rstrip(".")


def norm(s):
    return re.sub(r"[^a-z]", "", s.lower())


SLUGS = {"ragefirechasm": "ragefire", "sunkentemple": "thetempleofatalhakkar",
         "stratholmemaingate": "stratholme", "stratholmeservicegate": "stratholme"}


def extras_from_site(source):
    """dungeon key (normalized) -> {"trash": {id: chance}, "sources": [(kind, name, {id: chance})]}"""
    if source is None:
        return {}
    out = {}
    for dg in json.loads(source):
        key = SLUGS.get(norm(dg["slug"]), norm(dg["slug"]))
        e = out.setdefault(key, {"trash": {}, "sources": [], "bossItems": {}})
        for b in dg.get("bosses", []):
            items = {int(it["id"]): it.get("chance") for it in b.get("items", []) if it.get("id")}
            if not items:
                continue
            kind = b.get("kind")
            if kind == "trash":
                for i, c in items.items():
                    if i not in e["trash"] or (c and not e["trash"][i]):
                        e["trash"][i] = c
            elif kind in ("object", "boss", "rare"):
                e["sources"].append((kind, b.get("english") or b.get("name"), items))
    return out


def build_output(code, extras_json, commit, built=None):
    """Convert literal supplier data to the bundled Lua file contents."""
    dungeons = parse_dungeons(code)
    out = [
        "-- Goonberg Terminal: bundled WoW Forever dungeon loot. Built by tools/build_loot.py, do not edit.",
        "-- From Dungeon Codex (GPL-2.0, github.com/dldvlpr-addons-wow/dungeonCodex, %s):" % commit,
        "-- bosses and loot from AtlasLootClassic (GPL-2.0), Forever drop chances and items from foreverchanges.pro.",
        "-- Per boss: { creature ID, name, { items }, { [item] = drop % }, rare spawn, object }",
        "-- Per dungeon trash: trash = { { items }, { [item] = drop % per trash mob } }",
        "local _, FI = ...",
        "FI.LootData = {",
        "  built = %d," % (int(time.time()) if built is None else int(built)),
        "  source = %s," % lua_str("Dungeon Codex " + commit),
        "  dungeons = {",
    ]
    n_d = n_b = n_i = n_c = n_x = n_t = 0
    extras = extras_from_site(extras_json)
    trash_lines = []
    for dg in dungeons.values():
        if not isinstance(dg, dict):
            raise LuaDataError("each dungeon must be a literal table")
        dungeon_bosses = dg.get("bosses")
        if dg.get("upcoming") or not dungeon_bosses:
            continue
        bosses = []
        for boss in dungeon_bosses.values():
            if not isinstance(boss, dict):
                raise LuaDataError("each boss must be a literal table")
            source_items = boss.get("items") or {}
            source_drops = boss.get("drops") or {}
            items = [int(item) for item in source_items.values()]
            drops = {int(item): float(chance) for item, chance in source_drops.items()}
            if not items and not drops:
                continue
            for item in drops:
                if item not in items:
                    items.append(item)
            bosses.append("      { %d, %s, { %s }, { %s }%s }," % (
                int(boss["npc"]), lua_str(boss["name"]), ", ".join(str(i) for i in items),
                ", ".join("[%d] = %s" % (i, num(c)) for i, c in sorted(drops.items())),
                ", true" if boss.get("rare") else ""))
            n_b += 1
            n_i += len(items)
            n_c += len(drops)
        dungeon_key = dg["key"]
        site = extras.get(norm(dungeon_key))
        if site:
            have_names = {norm(boss["name"]) for boss in dungeon_bosses.values()}
            have_items = set()
            for boss in dungeon_bosses.values():
                if boss.get("items"):
                    have_items.update(int(item) for item in boss["items"].values())
            for kind, name, items in site["sources"]:
                if kind == "boss" and norm(name) in have_names:
                    continue
                new = {i: c for i, c in items.items() if i not in have_items}
                if not new:
                    continue
                # no creature ID for these: 0 (chests and the like can't be "killed" anyway)
                bosses.append("      { 0, %s, { %s }, { %s }, %s }," % (
                    lua_str(name), ", ".join(str(i) for i in new),
                    ", ".join("[%d] = %s" % (i, num(c)) for i, c in sorted(new.items()) if c),
                    "false, true" if kind == "object" else "false"))
                n_x += len(new)
            if site["trash"]:
                trash_lines.append((dungeon_key, site["trash"]))
        if not bosses:
            continue
        lv = dg.get("levels")
        levels = "{ %d, %d }" % (int(lv[2]), int(lv[3])) if lv else "nil"
        out.append("    { key = %s, name = %s, instance = %d, levels = %s, status = %s, bosses = {" % (
            lua_str(dungeon_key), lua_str(english(dungeon_key)), int(dg.get("instance") or 0),
            levels, lua_str(dg.get("status") or "")))
        out += bosses
        trash = dict(trash_lines).get(dungeon_key)
        if trash:
            out.append("    }, trash = { { %s }, { %s } } }," % (
                ", ".join(str(i) for i in sorted(trash)),
                ", ".join("[%d] = %s" % (i, num(c)) for i, c in sorted(trash.items()) if c)))
            n_t += len(trash)
        else:
            out.append("    } },")
        n_d += 1
    out += ["  },", "}", ""]
    return "\n".join(out), (n_d, n_b, n_i, n_c, n_x, n_t)


def dungeons_from_output(source):
    """Read generated dungeon data without executing Lua."""
    loot_data = parse_namespace_tables(source).get("LootData")
    if not isinstance(loot_data, dict) or not isinstance(loot_data.get("dungeons"), dict):
        raise LuaDataError("loot output must assign a literal FI.LootData.dungeons table")
    return loot_data["dungeons"]


def dungeon_keys_from_output(source):
    """Read ordered dungeon keys from generated loot data without executing it."""
    keys = []
    for dungeon in dungeons_from_output(source).values():
        if not isinstance(dungeon, dict) or not isinstance(dungeon.get("key"), str):
            raise LuaDataError("every generated dungeon must have a string key")
        keys.append(dungeon["key"])
    return keys


def compare_default_dungeons(generated, bundled):
    """Require the shipped pin to retain the bundled 29-dungeon data set."""
    generated_dungeons = dungeons_from_output(generated)
    bundled_dungeons = dungeons_from_output(bundled)
    if len(bundled_dungeons) != DEFAULT_DUNGEON_COUNT:
        raise LuaDataError("bundled loot data no longer contains 29 dungeons")
    if generated_dungeons != bundled_dungeons:
        raise LuaDataError("generated dungeons do not match the bundled 29-dungeon data set")


def main(src, expected_commit=DEFAULT_DUNGEON_CODEX_COMMIT):
    expected_commit = expected_commit.lower()
    code, extras_json, commit = pinned_sources(src, expected_commit)
    output, counts = build_output(code, extras_json, commit)
    if expected_commit == DEFAULT_DUNGEON_CODEX_COMMIT:
        with open(OUT, encoding="utf-8") as bundled_file:
            compare_default_dungeons(output, bundled_file.read())
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(output)
    n_d, n_b, n_i, n_c, n_x, n_t = counts
    print("Wrote %s: %d dungeons, %d bosses, %d items, %d drop chances, +%d chest/extra items, +%d trash items (%.0f KB)" % (
        os.path.normpath(OUT), n_d, n_b, n_i, n_c, n_x, n_t, os.path.getsize(OUT) / 1024))


def cli(argv):
    if len(argv) not in (1, 2):
        print(__doc__)
        return 1
    main(argv[0], argv[1] if len(argv) == 2 else DEFAULT_DUNGEON_CODEX_COMMIT)
    return 0


if __name__ == "__main__":
    sys.exit(cli(sys.argv[1:]))
