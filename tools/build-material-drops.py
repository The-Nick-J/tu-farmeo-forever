#!/usr/bin/env python3
"""Generate the curated Forever material sample table, no network during gameplay."""
import argparse
import datetime
import json
import re
from pathlib import Path

SKIN_ITEMS = (2318, 2319, 4234, 4304, 8170)


def parse_routes(path):
    items, routes, skins = set(), [], []
    for line in path.read_text().splitlines():
        kind, *fields = line.split("\t")
        if kind == "item":
            # Target leather rates come from native skinning evidence only.
            if int(fields[0]) not in SKIN_ITEMS:
                items.add(fields[0])
        elif kind in {"route", "skin"}:
            route, zone, rate, ids = fields
            if not re.fullmatch(r"[\w-]+", route, re.ASCII):
                raise ValueError(f"invalid route: {route}")
            (routes if kind == "route" else skins).append((route, zone, int(rate), list(dict.fromkeys(ids.split(",")))))
    return items, routes, skins


def supports_map(row, zone):
    maps = row.get("maps", {})
    here = maps.get(zone, 0)
    mapped = sum(n for n in maps.values() if type(n) is int and n > 0)
    return type(here) is int and here >= 3 and here * 10 >= mapped


def make_profile(database, items, zone, npcs):
    kills = lootable = opened = 0
    used, frequencies, amounts, windows_with_item = [], {}, {}, {}
    for npc in npcs:
        row = database.get(npc, {})
        # Location corroborates the route; don't treat the sample as zone-specific.
        if not supports_map(row, zone):
            continue
        bucket = row.get("buckets", {}).get("1", {})
        k, l, o = (bucket.get(key, 0) for key in ("kills", "lootable", "opened"))
        if not (type(k) is type(l) is type(o) is int and 4 <= o <= l <= k and o * 2 >= l):
            continue
        used.append(int(npc))
        kills, lootable, opened = kills + k, lootable + l, opened + o
        for item, values in bucket.get("items", {}).items():
            if item not in items:
                continue
            hits = values["drops"]
            units = values.get("qty", hits)
            if not (type(hits) is type(units) is int and 0 < hits <= o and units >= hits):
                continue
            windows_with_item[item] = windows_with_item.get(item, 0) + hits
            frequencies[item] = frequencies.get(item, 0) + l * hits / o
            amounts[item] = amounts.get(item, 0) + l * units / o
    if not kills:
        return
    drops = [(int(i), amounts[i] / kills, frequencies[i] / kills, windows_with_item[i]) for i in sorted(amounts, key=int)]
    return kills, lootable, opened, used, drops


def observed_anchor(database, npc_ids, zone):
    """Find an observed hotspot, not a polygon or simultaneous spawn count."""
    weight = {}
    for npc in npc_ids:
        cells = database.get(str(npc), {}).get("spots", {}).get(zone, {})
        for key, amount in cells.items():
            if key.isdigit() and 0 <= int(key) < 2500 and type(amount) is int and amount > 0:
                x, y = divmod(int(key), 50)
                weight[x, y] = weight.get((x, y), 0) + amount
    if len(weight) < 4:
        return None
    total = sum(weight.values())
    best = None
    for x, y in sorted(weight):
        nearby = [(a, b, n) for (a, b), n in weight.items() if (a-x)**2 + (b-y)**2 <= 9]
        support = sum(n for _, _, n in nearby)
        if len(nearby) < 4 or support < 12 or support < total * .25:
            continue
        cost = sum(n*((a-x)**2+(b-y)**2) for a,b,n in nearby)
        candidate = (support, -cost, weight[x,y], -x, -y)
        if best is None or candidate > best:
            best = candidate
    if best:
        return (-best[3] + .5)/50, (-best[4] + .5)/50, best[0], total
    return None


def skin_lines(database, routes):
    yield "TuFarmeoForeverMaterialSkin = {"
    for route, zone, _, npcs in sorted(routes):
        totals = {item: [0, 0] for item in SKIN_ITEMS}
        n_skins, used = 0, []
        for npc in npcs:
            row = database.get(npc, {})
            records = row.get("skins", {})
            count = records.get("skinned", 0)
            if not supports_map(row, zone) or type(count) is not int or count < 4:
                continue
            used.append(int(npc))
            n_skins += count
            for item, tally in totals.items():
                found = records.get("items", {}).get(str(item), {})
                hits, units = found.get("drops", 0), found.get("qty")
                if type(hits) is int and 0 < hits <= count:
                    tally[0] += hits
                    tally[1] += units if type(units) is int and units >= hits else hits
        focus = observed_anchor(database, used, zone)
        point = f", {focus[0]:.3f}, {focus[1]:.3f}" if focus else ", nil, nil"
        values = ", ".join(f"[{item}] = {{{hits}, {n_skins}, {units}{point}}}"
                           for item, (hits, units) in totals.items() if hits)
        if values:
            yield f'    ["{route}"] = {{{values}}},'
    yield "}"


def build(database, items, routes, version, skins=()):
    timestamp = datetime.datetime.fromtimestamp(database["built"], datetime.timezone.utc).date()
    lines = [
        "-- Generated by tools/build-material-drops.py. CC BY-SA 4.0. See Fuentes-materiales.md.",
        "-- Forever Drop Tables contributors, https://github.com/valcheffnet/DropTables",
        f"-- Input commit: {version}. Data timestamp: {timestamp:%Y-%m-%d} UTC.",
        "-- Per drop: {item ID, units/kill, observed chance, optional composition low/high, windows with item}. Solo buckets only.",
        f'TuFarmeoForeverMaterialDataStamp = "{timestamp:%Y-%m-%d} ({version[:7]})"',
        "TuFarmeoForeverMaterialDrops = {",
    ]
    for route, zone, pace, npcs in sorted(routes):
        profile = make_profile(database["mobs"], items, zone, npcs)
        if not profile:
            continue
        n, l, o, ids, drops = profile
        if not drops:
            continue
        # Sensitivity to route composition, not a statistical confidence interval.
        alternatives = [make_profile(database["mobs"], items, zone, [npc for npc in npcs if npc != str(remove)])
                        for remove in ids]
        alt_drops = [{i: amount for i, amount, _, _ in alt[-1]} for alt in alternatives if alt and alt[0] >= 10]
        values = []
        for i, amount, chance, hits in drops:
            samples = [amount] + [a.get(i, 0.0) for a in alt_drops]
            bounds = f", {min(samples):.8f}, {max(samples):.8f}" if len(alt_drops) >= 2 else ", nil, nil"
            values.append(f"{{{i}, {amount:.8f}, {chance:.8f}{bounds}, {hits}}}")
        values = ", ".join(values)
        encoded = ", ".join(map(str, ids))
        focus = observed_anchor(database["mobs"], ids, zone)
        target = (f"focus = {{{focus[0]:.3f},{focus[1]:.3f},{focus[2]},{focus[3]}}}, " if focus else "")
        lines.append(f'    ["{route}"] = {{pace = {pace}, sample = {n}, materialStats = true, opened = {o}, lootable = {l}, '
                     f'source = "Forever Drop Tables", npcs = {{{encoded}}}, {target}drops = {{{values}}}}},')
    return "\n".join(lines + ["}", "", "-- Per material: {windows with item, all skins, units, approximate x, approximate y}.", *skin_lines(database["mobs"], skins), ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("database", type=Path)
    parser.add_argument("routes", type=Path)
    parser.add_argument("source_sha")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    database = json.loads(args.database.read_text())
    if database.get("license") != "CC-BY-SA-4.0" or not re.fullmatch(r"[a-f0-9]{40}", args.source_sha):
        parser.error("expected the CC BY-SA 4.0 shared data and its full commit SHA")
    items, routes, skins = parse_routes(args.routes)
    args.output.write_text(build(database, items, routes, args.source_sha, skins))


if __name__ == "__main__":
    main()
