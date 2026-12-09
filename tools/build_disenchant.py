"""Builds Disenchant/Tables.lua: what each classic item disenchants into.

Source: the cMaNGOS classic-db (Full_DB/ClassicDB_*.sql.gz, GPL), the same dump
tools/build_nodisenchant.py reads:
  - disenchant_loot_template: each disenchant table (DisenchantID) and what it gives:
    material, chance, min-max count. In a group, entries with chance 0 share what the
    others leave equally; that's worked out here, so the Lua only sees real chances.
  - item_template: each item's DisenchantID. It follows from the item's quality, item
    level and whether it's a weapon or armor, so Tables.lua stores that rule as item
    level ranges and lists only the items that don't follow it. Shields and
    held-in-off-hand items are armor (see ARMOR_TABLE below).
Items above the highest classic item ID (WoW Forever's own) aren't in the dump: the
addon estimates those from its level-band table.

usage: python3 tools/build_disenchant.py path/to/ClassicDB_1_12_1_zXXXX.sql.gz
"""
import collections, gzip, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from build_nodisenchant import tuples  # noqa: E402

OUT = os.path.join(HERE, '..', 'Disenchant', 'Tables.lua')
HELD = ('14', '23')  # INVTYPE_SHIELD, INVTYPE_HOLDABLE
# The dump wrongly gives green shields and held-in-off-hand items the weapon tables
# (21-31): in the game they disenchant like armor. They get the armor table of the
# same level instead (21 -> 1 ... 31 -> 11).
ARMOR_TABLE = {w: w - 20 for w in range(21, 32)}
# Table 50 (rare gear, item level 71+) lists only its 0.5% Nexus Crystal: the Large
# Brilliant Shard every other rare table of the band gives is missing from the dump.
# It gets table 49's results (99.5% shard, 0.5% crystal).
PATCH = {50: 49}


def read(src):
    want = ('item_template', 'disenchant_loot_template')
    cols = {t: [] for t in want}
    rows = {t: [] for t in want}
    cur = None
    with gzip.open(src, 'rt', encoding='latin-1') as f:
        for line in f:
            m = re.match(r'CREATE TABLE `(\w+)`', line)
            if m:
                cur = m.group(1) if m.group(1) in want else None
                continue
            if cur:
                m = re.match(r'\s+`(\w+)`', line)
                if m: cols[cur].append(m.group(1))
                if line.startswith(')'): cur = None
                continue
            for t in want:
                if line.startswith('INSERT INTO `%s`' % t):
                    rows[t] += tuples(line[line.index('VALUES') + 6:])
    return cols, rows


def loot_tables(cols, rows):
    c = {k: cols.index(k) for k in ('entry', 'item', 'ChanceOrQuestChance', 'groupid', 'mincountOrRef', 'maxcount')}
    groups = collections.defaultdict(list)
    for r in rows:
        if int(r[c['mincountOrRef']]) < 0:
            raise SystemExit('reference entries are not supported: %r' % (r,))
        groups[(int(r[c['entry']]), int(r[c['groupid']]))].append(
            (int(r[c['item']]), float(r[c['ChanceOrQuestChance']]), int(r[c['mincountOrRef']]), int(r[c['maxcount']])))
    out = collections.defaultdict(list)
    for (entry, gid), items in sorted(groups.items()):
        if gid == 0:
            # ungrouped: each entry rolls on its own
            for it, ch, lo, hi in items: out[entry].append((it, ch / 100, lo, hi))
            continue
        explicit = sum(ch for _, ch, _, _ in items if ch > 0)
        equal = [x for x in items if x[1] == 0]
        share = max(0.0, 100 - explicit) / len(equal) if equal else 0
        for it, ch, lo, hi in items:
            p = (ch if ch > 0 else share) / 100
            if p > 0: out[entry].append((it, p, lo, hi))
    for entry, src in PATCH.items():
        out[entry] = list(out[src])
    for entry in out: out[entry].sort(key=lambda x: -x[1])
    return out


def kind(cls):
    return 'w' if cls == '2' else 'a'


def table_of(invtype, de):
    """The item's disenchant table: the dump's, with shields and off-hands on armor's."""
    return ARMOR_TABLE.get(de, de) if invtype in HELD else de


def rules(items):
    """Item level ranges per (quality, kind): [(maxIlvl, table)], and the exceptions."""
    votes = collections.defaultdict(collections.Counter)
    for _, q, k, ilvl, de in items: votes[(q, k, ilvl)][de] += 1
    best = {key: c.most_common(1)[0][0] for key, c in votes.items()}
    ranges = collections.defaultdict(list)
    for (q, k, ilvl) in sorted(best):
        de = best[(q, k, ilvl)]
        r = ranges[(q, k)]
        if r and r[-1][1] == de: r[-1] = (ilvl, de)
        else: r.append((ilvl, de))
    def rule(q, k, ilvl):
        for top, de in ranges.get((q, k), []):
            if ilvl <= top: return de
        r = ranges.get((q, k))
        return r[-1][1] if r else None
    exceptions = {e: de for e, q, k, ilvl, de in items if rule(q, k, ilvl) != de}
    return ranges, exceptions, rule


def fmt(x):
    return ('%.4f' % x).rstrip('0').rstrip('.')


def main(src, dst):
    cols, rows = read(src)
    loot = loot_tables(cols['disenchant_loot_template'], rows['disenchant_loot_template'])
    ic = {k: cols['item_template'].index(k) for k in ('entry', 'class', 'Quality', 'ItemLevel', 'InventoryType', 'DisenchantID')}
    items, max_id = [], 0
    for r in rows['item_template']:
        e = int(r[ic['entry']])
        max_id = max(max_id, e)
        de = int(r[ic['DisenchantID']])
        if not de: continue
        if de not in loot: raise SystemExit('item %d: disenchant table %d is missing' % (e, de))
        de = table_of(r[ic['InventoryType']], de)
        items.append((e, int(r[ic['Quality']]), kind(r[ic['class']]), int(r[ic['ItemLevel']]), de))
    ranges, exceptions, rule = rules(items)
    name = os.path.basename(src)
    with open(dst, 'w', encoding='utf-8', newline='\n') as f:
        f.write('-- Generated by tools/build_disenchant.py from the cMaNGOS classic-db (GPL), %s. Do not edit.\n' % name)
        f.write('-- What classic gear disenchants into (see Disenchant.lua).\n')
        f.write('-- loot[table] = { { material, chance 0-1, min, max }, ... }\n')
        f.write('-- rules[quality][kind] = { { up to item level, table }, ... }  (kind "w": weapons;\n')
        f.write('--   "a": armor, shields and held-in-off-hand items too; past the last range, the last table)\n')
        f.write('-- items[itemID] = table, for the items that don\'t follow the rules\n')
        f.write('local _, FI = ...\nFI.DisenchantData = {\n')
        f.write('  source = "cMaNGOS classic-db %s",\n' % name.replace('.sql.gz', ''))
        f.write('  maxClassicID = %d, -- higher IDs are WoW Forever\'s own items: not listed here\n' % max_id)
        f.write('  loot = {\n')
        for entry in sorted(loot):
            parts = ', '.join('{ %d, %s, %d, %d }' % (it, fmt(p), lo, hi) for it, p, lo, hi in loot[entry])
            f.write('    [%d] = { %s },\n' % (entry, parts))
        f.write('  },\n  rules = {\n')
        for q in sorted({q for q, _ in ranges}):
            f.write('    [%d] = {\n' % q)
            for k in ('a', 'w'):
                if (q, k) not in ranges: continue
                rs = ', '.join('{ %d, %d }' % x for x in ranges[(q, k)])
                f.write('      %s = { %s },\n' % (k, rs))
            f.write('    },\n')
        f.write('  },\n  items = {\n')
        for e in sorted(exceptions):
            f.write('    [%d] = %d,\n' % (e, exceptions[e]))
        f.write('  },\n}\n')
    print('%d items with a disenchant table, %d tables, %d exceptions, highest classic ID %d' %
          (len(items), len(loot), len(exceptions), max_id))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else OUT)
