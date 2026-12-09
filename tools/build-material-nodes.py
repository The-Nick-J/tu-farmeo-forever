#!/usr/bin/env python3
"""Summarize registered positions (not live spawn counts) from Forever Nodes."""
import argparse
import math
import re
from collections import defaultdict
from pathlib import Path

ITEM_KEYS = {
    2770: ["copper_vein"], 2771: ["tin_vein"], 2772: ["iron_deposit"], 3858: ["mithril_deposit"],
    10620: ["small_thorium_vein", "rich_thorium_vein", "heavy_thorium_vein"],
    2775: ["silver_vein"], 2449: ["earthroot"], 2450: ["briarthorn"], 2452: ["briarthorn"],
    2447: ["peacebloom"], 765: ["silverleaf"], 785: ["mageroyal"], 3820: ["stranglekelp"],
    13464: ["golden_sansam"],
}
ZONES = {1411:"Durotar",1412:"Mulgore",1413:"Los Baldíos",1416:"Montañas de Alterac",
    1417:"Tierras Altas de Arathi",1418:"Tierras Inhóspitas",1419:"Las Tierras Devastadas",
    1420:"Claros de Tirisfal",1421:"Bosque de Argénteos",1422:"Tierras de la Peste del Oeste",
    1423:"Tierras de la Peste del Este",1424:"Laderas de Trabalomas",1425:"Tierras del Interior",
    1426:"Dun Morogh",1427:"La Garganta de Fuego",1428:"Estepas Ardientes",1429:"Bosque de Elwynn",
    1431:"Bosque del Ocaso",1432:"Loch Modan",1433:"Montañas Crestagrana",1434:"Vega de Tuercespina",
    1435:"Pantano de las Penas",1436:"Páramos de Poniente",1437:"Los Humedales",1438:"Teldrassil",
    1439:"Costa Oscura",1440:"Vallefresno",1441:"Las Mil Agujas",1442:"Sierra Espolón",
    1443:"Desolace",1444:"Feralas",1445:"Marjal Revolcafango",1446:"Tanaris",1447:"Azshara",
    1448:"Frondavil",1449:"Cráter de Un'Goro",1451:"Silithus",1452:"Cuna del Invierno",
    2482:"Monte Hyjal",2521:"Isla Zephras",2548:"Riverglades",2652:"Shen'dralas"}


def source(path):
    raw = path.read_text()
    headers, _, coords = raw.partition("FN.points = {")
    if not coords:
        raise ValueError("missing node data")
    skill = {key: int(n) for key, n in re.findall(r'key = "(\w+)".*?skill = (\d+) \}', headers)}
    points = defaultdict(lambda: defaultdict(list))
    node = None
    for line in coords.splitlines():
        key = re.fullmatch(r"    (\w+) = \{", line)
        row = re.fullmatch(r"        \[(\d+)\]=\{([\d.,-]+)\},", line)
        if key:
            node = key[1]
        elif row and node:
            coords = list(map(float, row[2].split(",")))
            if len(coords) % 2 or not all(math.isfinite(x) and 0 <= x <= 1 for x in coords):
                raise ValueError(f"bad points for {node}")
            points[node][int(row[1])].extend(zip(coords[::2], coords[1::2]))
    return skill, points


def distance(a, b, aspect=1.0):
    return math.hypot((a[0] - b[0]) * aspect, a[1] - b[1])


def nearest_path(nodes, first, aspect):
    """Walk one accessible cluster; never bridge an isolated component."""
    path, remaining = [first], set(nodes) - {first}
    max_hop = 10 * min(1, aspect)
    while remaining and len(path) < 72:
        nxt = min(remaining, key=lambda p: (distance(path[-1], p, aspect), p))
        if distance(path[-1], nxt, aspect) > max_hop:
            break
        path.append(nxt)
        remaining.remove(nxt)
    return path


def shorten(path, aspect):
    """Open-path 2-opt, with the entry point fixed and the same hop ceiling."""
    path = list(path)
    max_hop = 10 * min(1, aspect)
    for _ in range(3):  # bounded work, offline only
        best, best_gain = None, .01
        for i in range(1, len(path) - 1):
            a, b = path[i - 1], path[i]
            for j in range(i + 1, len(path)):
                c = path[j]
                d = path[j + 1] if j + 1 < len(path) else None
                first = distance(a, c, aspect)
                second = distance(b, d, aspect) if d else 0
                if max(first, second) > max_hop:
                    continue
                cost = distance(a, b, aspect) + (distance(c, d, aspect) if d else 0)
                gain = cost - first - second
                if gain > best_gain:
                    best, best_gain = (i, j), gain
        if best is None:
            break
        i, j = best
        path[i:j+1] = reversed(path[i:j+1])
    return path


def dense_circuits(cells):
    """At most four reproducible starts/orders; not a map of walkable terrain."""
    nodes = sorted(cells)
    if len(nodes) < 5:
        return []
    clusters = []
    for anchor in nodes:
        near = sorted(distance(anchor,p) for p in nodes if distance(anchor,p) <= 14)[:14]
        if len(near) >= 5:
            clusters.append((-len(near), sum(near), anchor))
    starts = []
    for _, _, anchor in sorted(clusters):
        if all(distance(anchor, prior) >= 12 for prior in starts):
            starts.append(anchor)
        if len(starts) == 3:
            break
    variants = []
    for i, first in enumerate(starts):
        # The first anchor has alternate order for wide zones. Other
        # anchors represent distinct candidate starting areas.
        for aspect in (1.0, 2.0) if i == 0 else (1.5,):
            path = shorten(nearest_path(nodes, first, aspect), aspect)
            ids = [x*100+y for x,y in path]
            if len(ids) >= 5 and ids not in variants:
                variants.append(ids)
    return variants


def make_rows(skills, points):
    for item, keys in sorted(ITEM_KEYS.items()):
        by_zone = defaultdict(dict)
        for key in keys:
            for zone, pairs in points[key].items():
                if zone not in ZONES:
                    continue
                for x, y in pairs:
                    # Occupied 1%-map cells avoid treating overlapping locations as multiple spawns.
                    cell = (min(99,int(x * 100)), min(99,int(y * 100)))
                    by_zone[zone][cell] = min(by_zone[zone].get(cell, 999), skills[key])
        for zone, grid in sorted(by_zone.items()):
            if len(grid) < 3:
                continue
            counts = []
            for skill in sorted(set(grid.values())):
                cells = [cell for cell, need in grid.items() if need <= skill]
                counts.append((skill, len(cells), dense_circuits(cells)))
            yield item, zone, counts


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("source_sha")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if not re.fullmatch(r"[a-f0-9]{40}", args.source_sha):
        parser.error("expected full source commit SHA")
    skills, points = source(args.source)
    rows = list(make_rows(skills, points))
    if len(rows) < 30 or len({r[0] for r in rows}) != len(ITEM_KEYS):
        raise ValueError("source mismatch or missing required nodes")
    out = ["-- Generated by tools/build-material-nodes.py; see Fuentes-materiales.md and LICENSE-material-nodes.txt.",
        f"-- From Forever Nodes {args.source_sha} (GatherLite Forever).",
        "-- Each row: {item ID, zone map ID, zone name, tiers={skill, cells, first path, optional alternative paths}}.",
        "TuFarmeoForeverMaterialNodeRows = {"]
    for item, zone, counts in rows:
        encoded = []
        for skill, n, paths in counts:
            parts = ["{" + ",".join(map(str, path)) + "}" for path in paths]
            first = parts[0] if parts else "{}"
            more = ",{" + ",".join(parts[1:]) + "}" if len(parts) > 1 else ""
            encoded.append(f"{{{skill},{n},{first}{more}}}")
        vals = ", ".join(encoded)
        out.append(f'    {{{item}, {zone}, "{ZONES[zone]}", {{{vals}}}}},')
    args.output.write_text("\n".join(out + ["}", ""]))


if __name__ == "__main__":
    main()
