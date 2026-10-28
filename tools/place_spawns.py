"""Place each map's monster spawns (shared/data/maps.json "npc_spawns") on the imported Mirage world.

Run from the project root:  python -I tools/place_spawns.py
Which monsters live where follows the wiki's "Monsters in this zone" lists (docs/reference/wiki); the wiki
gives no spawn points, so anchors are spread out over open, non-safe ground of each map (farthest-point
sampling, fixed seed), each with room around it for the spawn radius.
"""
import json
import random
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "shared" / "data"
BLOCKING = (5, 6, 9)  # BLOCKED, LINE_OF_SIGHT_BLOCKED, STAIRS
SAFE = (3, 4)
# map id -> [(mob, anchors, count per anchor, respawn seconds, radius)]
TABLE = {
    "carlislian_fields": [("butterfly", 3, 4, 20, 6), ("troll", 4, 4, 30, 5), ("cyclops", 2, 1, 120, 3)],
    "emberton_sewers": [("rat", 5, 4, 20, 6)],
    "carlislian_b1": [("troll", 2, 3, 30, 4), ("rat", 2, 4, 20, 5)],
    "castle_wolverton": [("troll", 2, 3, 30, 4), ("troll_mage", 2, 2, 45, 3), ("troll_knight", 2, 2, 45, 3),
                         ("troll_ranger", 2, 2, 45, 3), ("spider", 2, 2, 45, 3)],
    "wolverton_b1": [("troll", 2, 3, 30, 4), ("troll_mage", 1, 2, 45, 3), ("troll_knight", 1, 2, 45, 3),
                     ("troll_ranger", 1, 2, 45, 3)],
    "wolverton_b2": [("troll", 2, 3, 30, 4), ("troll_knight", 2, 2, 45, 3), ("troll_mage", 2, 2, 45, 3), ("troll_ranger", 2, 2, 45, 3),
                     ("troll_warlord", 1, 1, 120, 1)],
    "widows_plateau": [("spider", 4, 3, 45, 4)],
    "widows_plateau_b1": [("spider", 2, 3, 45, 4)],
    "cyclopian_lands": [("cyclops", 3, 2, 120, 4), ("cyclops_mystic", 2, 1, 120, 3)],
    "cyclopian_b1": [("cyclops", 2, 2, 120, 4), ("cyclops_hunter", 2, 1, 120, 3)],
    "mordreds_lair": [("widow", 3, 2, 60, 4), ("recluse", 2, 1, 90, 3)],
    "jericho": [("wild_soldier", 3, 2, 60, 4), ("thief", 3, 2, 60, 4)],
    "the_underworld": [("imp", 3, 2, 60, 4)],
    "the_underworld_b3": [("imp", 3, 2, 60, 4), ("imp_ranger", 2, 2, 60, 3), ("imp_knight", 2, 2, 60, 3),
                          ("imp_mage", 2, 2, 60, 3)],
    "kolasi": [("harbinger", 3, 2, 90, 4), ("fire_slime", 3, 2, 90, 4), ("minotaur", 3, 2, 90, 4)],
    "the_abyss": [("demon", 3, 2, 90, 4), ("hellhound", 3, 2, 90, 4), ("sorcerer", 3, 2, 90, 4)],
    "lowlands": [("slime", 4, 3, 30, 5), ("defiler", 3, 2, 45, 4)],
    "ghostlands": [("butterfly", 2, 3, 20, 5), ("ghost", 3, 2, 60, 4)],
    "ghostlands_b1": [("ghost", 4, 2, 60, 4)],
    "ghostlands_b2": [("revenant", 4, 2, 90, 4)],
    "ghostlands_b3": [("shadow", 4, 2, 90, 4)],
    "realm_of_fury": [("flame_fury", 3, 1, 180, 4), ("frost_fury", 3, 1, 180, 4), ("mana_fury", 3, 1, 180, 4)],
    "realm_of_wrath": [("astral_trueshot", 3, 1, 180, 4), ("void_goliath", 3, 1, 180, 4), ("nether_slime", 3, 1, 180, 4)],
    "realm_of_loss": [("violator", 3, 1, 180, 4), ("castigator", 3, 1, 180, 4), ("devastator", 3, 1, 180, 4)],
}


def main():
    world = json.loads((DATA / "world.json").read_text(encoding="utf-8"))
    maps = json.loads((DATA / "maps.json").read_text(encoding="utf-8"))
    mobs = json.loads((DATA / "mobs.json").read_text(encoding="utf-8"))
    crops = [(c["rect"], (DATA / "world" / ("%s.bin" % c["id"])).read_bytes()) for c in world["crops"]]

    def zone(x, y):
        for (rx, ry, w, h), data in crops:
            if rx <= x < rx + w and ry <= y < ry + h:
                return data[((y - ry) * w + (x - rx)) * 4]
        return 5

    def map_of(x, y):
        for m in maps:
            rx, ry, w, h = m["rect"]
            if rx <= x < rx + w and ry <= y < ry + h:
                return m["id"]

    # Underground rock between tunnels is sealed off by LOS-blocked walls rather than flagged itself, so
    # only cells reachable on foot from a stairs cell, a map spawn, a warp or a ferry landing may hold an anchor.
    reachable = set()
    npcs = json.loads((DATA / "npcs.json").read_text(encoding="utf-8"))
    people = [n for k, n in npcs.items() if not k.startswith("_")]
    seeds = [tuple(m["spawn"]) for m in maps] + [tuple(n["cell"]) for n in people]
    seeds += [tuple(w["to_cell"]) for m in maps for w in m["warps"]]
    seeds += [tuple(r["cell"]) for n in people for r in n.get("ferry", {}).values()]
    for (rx, ry, w, h), data in crops:
        seeds += [(rx + (i // 4) % w, ry + (i // 4) // w) for i in range(0, len(data), 4) if data[i + 3]]
    stack = [s for s in seeds]
    while stack:
        x, y = stack.pop()
        if (x, y) in reachable or zone(x, y) in (5, 6) or map_of(x, y) is None:
            continue
        reachable.add((x, y))
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]

    rng = random.Random(4242)
    for m in maps:
        rows = TABLE.get(m["id"], [])
        rx, ry, w, h = m["rect"]
        candidates = [(x, y) for y in range(ry + 2, ry + h - 2) for x in range(rx + 2, rx + w - 2)
                      if (x, y) in reachable and map_of(x, y) == m["id"] and all(
                          zone(x + dx, y + dy) not in BLOCKING + SAFE for dx in (-2, 0, 2) for dy in (-2, 0, 2))]
        rng.shuffle(candidates)
        taken = []
        spawns = []
        for mob, anchors, count, respawn, radius in rows:
            assert mob in mobs, mob
            for _ in range(anchors):
                if not candidates:
                    break
                pool = candidates[:400]
                best = max(pool, key=lambda c: min((abs(c[0] - t[0]) + abs(c[1] - t[1]) for t in taken), default=0))
                taken.append(best)
                candidates.remove(best)
                spawns.append({"mob": mob, "count": count, "respawn_sec": respawn, "anchor": list(best), "radius": radius})
        m["npc_spawns"] = spawns
        if rows:
            print("%-18s %d anchors from %d open cells" % (m["id"], len(spawns), len(candidates) + len(taken)))
    lines = ",\n".join("\t" + json.dumps(m, ensure_ascii=False) for m in maps)
    (DATA / "maps.json").write_text("[\n" + lines + "\n]\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
