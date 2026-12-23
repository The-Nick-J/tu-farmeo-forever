#!/usr/bin/env python3
"""Rebuild the selected Top profiles from the same Forever snapshot as Materiales."""
import argparse
import importlib.util
import json
import re
from pathlib import Path

spec = importlib.util.spec_from_file_location("material_generator", Path(__file__).with_name("build-material-drops.py"))
materials = importlib.util.module_from_spec(spec)
spec.loader.exec_module(materials)

# Whitelist only valued, recurrent fields here. Metadata otherwise comes from
# the game's client at runtime; fallback values come from the existing catalog.
BADLANDS_ITEMS = {4552: (530, False), 4553: (411, False), 4554: (708, False),
                  4784: (360, False), 7067: (400, True), 7075: (400, True),
                  7912: (100, True), 8150: (250, True)}
FELWOOD_ITEMS = {4338: (250, True), 12662: (600, False), 14047: (400, True)}
# Omitted material leads on other profiles sharing their exact Materiales NPCs,
# verified at the pinned snapshot. These are not injected into older samples.
REVIEW = {"arathi-witherbark": {4338}, "duskwood-ogres": {2592}, "living-felwood": {765},
          "redridge-gnolls": {4306}, "winterfall-furbolgs": {14047}}


def encode(ids):
    return "{" + ", ".join(str(x) for x in ids) + "}"


def profile(db, zone, ids, metadata, tracked):
    targets = [db[str(npc)] for npc in ids]
    fields = materials.make_profile(db, set(map(str, set(metadata) | tracked)), str(zone), list(map(str, ids)))
    kills, lootable, opened, used, drops = fields
    assert used == ids, "missing support for an expected NPC in the sample"
    coins = 0
    for mob in targets:
        bucket = mob["buckets"]["1"]
        coins += bucket["lootable"] * bucket.get("money", {}).get("copper", 0) / bucket["opened"]
    values, accepted = [], set()
    for item, units, _, hits in drops:
        if item in metadata and hits >= 3:
            vendor, auction = metadata[item]
            values.append(f"{{{item}, {units:.8f}, {vendor}, {str(auction).lower()}}}")
            accepted.add(item)
    partial = tracked - accepted
    fields = (f"pace = 100, sample = {kills}, opened = {opened}, lootable = {lootable}, "
              f'coverage = "partial", source = "Forever Drop Tables", '
              f'targets = "{", ".join(m["name"] for m in targets)}", coin = {coins / kills:.8f}, npcs = {encode(ids)}')
    if partial:
        fields += f", coverageFocus = {encode(sorted(partial))}"
    return fields + ", drops = {" + ", ".join(values) + "}"


def rewrite(original, db):
    west, southwest, south = [2735], [2736], [92]
    all_ids = west + southwest + south
    badlands = '    ["badlands-elementales"] = {' + profile(db, 1418, all_ids, BADLANDS_ITEMS, {7067, 7075, 8150}) + ',\n        areas = {\n'
    for ids, wanted in ((west, {7067, 8150}), (southwest, {7067, 7075, 8150}), (south, {7067, 8150})):
        badlands += '            {' + profile(db, 1418, ids, BADLANDS_ITEMS, wanted) + '},\n'
    badlands += '        }},\n'
    text, count = re.subn(r'^    \["badlands-elementales"\].*?(?=^    \["bael-modan"\])', lambda _: badlands,
                          original, flags=re.M | re.S)
    assert count == 1
    jadefire = '    ["felcloth-felwood"] = {' + profile(db, 1448, [7106, 7110], FELWOOD_ITEMS, {4338, 14047, 14256}) + '},'
    text, count = re.subn(r'^    \["felcloth-felwood"\][^\n]*', lambda _: jadefire, text, flags=re.M)
    assert count == 1
    for route, known in REVIEW.items():
        def disclose(match):
            row = re.sub(r'coverage = "partial", coverageFocus = \{[^}]*\}, ', "", match[0])
            return row.replace("source = ", f'coverage = "partial", coverageFocus = {encode(sorted(known))}, source = ', 1)
        text, count = re.subn(rf'^    \["{route}"\][^\n]*', disclose, text, flags=re.M)
        assert count == 1
    return text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("target", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    snapshot = json.loads(args.source.read_text())
    if snapshot.get("license") != "CC-BY-SA-4.0":
        parser.error("expected Forever Drop Tables shared data under CC BY-SA 4.0")
    original = args.target.read_text()
    updated = rewrite(original, snapshot["mobs"])
    if args.check:
        if updated != original:
            parser.error("combat profiles do not match the shared snapshot")
    else:
        args.target.write_text(updated)


if __name__ == "__main__":
    main()
