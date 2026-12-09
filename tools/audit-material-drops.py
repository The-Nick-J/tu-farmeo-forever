#!/usr/bin/env python3
"""Audit corpus coverage and sensitivity to leaving out one NPC per route."""
import argparse
import json
import statistics
from collections import defaultdict
from pathlib import Path
from importlib.util import spec_from_file_location, module_from_spec

spec = spec_from_file_location("build_material_drops", Path(__file__).with_name("build-material-drops.py"))
generator = module_from_spec(spec)
spec.loader.exec_module(generator)


def profiles(database, items, routes):
    for route, zone, pace, npcs in routes:
        profile = generator.make_profile(database, items, zone, npcs)
        if profile:
            yield route, zone, pace, npcs, profile


def variants(database, items, zone, npcs, item_id):
    out = []
    for removed in npcs:
        variant = generator.make_profile(database, items, zone, [n for n in npcs if n != removed])
        if variant and variant[0] >= 10:
            out.append(next((x[1] for x in variant[-1] if x[0] == item_id), 0))
    return out


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("db", type=Path)
    p.add_argument("manifest", type=Path)
    p.add_argument("--item", type=int, default=4306)
    args=p.parse_args()
    db=json.loads(args.db.read_text())["mobs"]
    items,routes,_=generator.parse_routes(args.manifest)
    summaries=defaultdict(list)
    worst=[]
    print("Route | N kills | opened/lootable | item windows | units/kill | leave-one-NPC-out")
    for route, zone, pace, ids, (kills, lootable, opened, used, drops) in profiles(db, items, routes):
        for item_id, units, chance, hits in drops:
            assert units >= chance > 0 and chance <= 1 and 0 < hits <= opened <= lootable <= kills
            summaries[item_id].append((kills,units))
            if units >= .025 and item_id == args.item:
                vs=variants(db, items, zone, list(map(str,used)), item_id)
                interval=f"{min(vs):.3f}–{max(vs):.3f}" if vs else "single source or too few kills"
                print(f"{route:28} {kills:4}   {opened/lootable:.0%}   {hits:4}   {units:.3f}   {interval}")
                if len(vs) > 1:
                    worst.append(((max(vs)-min(vs))/units,route,units))
    print("coverage for all materials:", {k:len(v) for k,v in sorted(summaries.items())})
    if worst:
        print("relative spread median/max:", statistics.median(x[0] for x in worst), max(worst))
    print("Intervals are route composition sensitivity, not confidence intervals or yield promises.")


if __name__ == "__main__":
    main()
