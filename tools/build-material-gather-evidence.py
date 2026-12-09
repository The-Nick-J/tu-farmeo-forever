#!/usr/bin/env python3
"""Extract observed window hit rates from public Everloot object responses."""
import argparse
import json
from pathlib import Path

SOURCES = {2447:1618, 2449:1619, 2450:1621, 2452:1621, 2775:1733, 765:1617, 785:1620, 3820:2045, 13464:176583,
           2770:1731, 2771:1732, 2772:1735, 3858:2040, 10620:324}

def build(folder):
    out = ["-- Data from Everloot (https://everloot.app), CC BY-SA 4.0.",
           "-- Successful windows / total observed windows, not stack size or respawn.",
           "TuFarmeoForeverGatherEvidence = {"]
    for target, node in sorted(SOURCES.items()):
        file = folder / f"{node}.json"
        if not file.exists():
            continue
        answer = json.loads(file.read_text())["answer"]
        if not answer.get("connected") or answer.get("page",{}).get("objectId") != node:
            continue
        day = answer["dataAsOf"][:10]
        for row in answer["page"].get("drops",[]):
            if row["itemId"] != target:
                continue
            windows, hits, reporters = (row[k] for k in ("kills","drops","reporters"))
            if not (type(windows) is type(hits) is type(reporters) is int and 0 < hits <= windows and reporters > 0):
                continue
            # Rates are only relevant to that object; never pool distinct vein types.
            out.append(f'    [{target}] = {{object={node}, windows={windows}, hits={hits}, reporters={reporters}, date="{day}"}},')
    return "\n".join(out + ["}", ""])

if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("folder",type=Path)
    p.add_argument("output",type=Path)
    a=p.parse_args()
    a.output.write_text(build(a.folder))
