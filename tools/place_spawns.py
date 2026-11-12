"""Place each map's monster spawns (shared/data/maps.json "npc_spawns") on the imported Mirage world.

Run from the project root:  python -I tools/place_spawns.py [--dry]
Which monsters live where follows the wiki's "Monsters in this zone" lists (docs/reference/wiki). Spawn
points and counts are server data the wiki and the client do not hold, so they are derived: every monster
gets its own spawn point, as in Mirage, scattered evenly over the ground a player can walk to, at one
monster per `cells` reachable tiles. Each map is cut into territories that one kind dominates, so a field
reads as "the troll camp" and "the butterfly meadow" rather than an even mix.
"""
import json
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "shared" / "data"
BLOCKING = (5, 6, 9)  # BLOCKED, LINE_OF_SIGHT_BLOCKED, STAIRS
SAFE = (3, 4)
SEED = 4242
## Tiles of free ground kept between a spawn point and any stairs, warp or safe cell.
CLEARANCE = 4
## Side of a territory in tiles, and how much of it belongs to its dominant kind.
TERRITORY = 20
DOMINANCE = 0.75
## How far a monster may appear from its spawn point.
RADIUS = 1

# map id -> (reachable tiles per monster, [(mob, weight, respawn seconds, most allowed or 0)])
TABLE = {
    "carlislian_fields": (55, [("butterfly", 4, 20, 0), ("troll", 6, 30, 0), ("cyclops", 1, 120, 4)]),
    "emberton_sewers": (70, [("rat", 1, 20, 0)]),
    "carlislian_b1": (70, [("troll", 3, 30, 0), ("rat", 4, 20, 0)]),
    "castle_wolverton": (55, [("troll", 5, 30, 0), ("troll_mage", 2, 45, 0), ("troll_knight", 2, 45, 0),
                              ("troll_ranger", 2, 45, 0), ("spider", 2, 45, 0)]),
    "wolverton_b1": (65, [("troll", 4, 30, 0), ("troll_mage", 2, 45, 0), ("troll_knight", 2, 45, 0),
                          ("troll_ranger", 2, 45, 0)]),
    "wolverton_b2": (65, [("troll", 3, 30, 0), ("troll_knight", 3, 45, 0), ("troll_mage", 3, 45, 0),
                          ("troll_ranger", 3, 45, 0), ("troll_warlord", 0, 120, 1)]),
    "widows_plateau": (60, [("spider", 1, 45, 0)]),
    "widows_plateau_b1": (65, [("spider", 1, 45, 0)]),
    "cyclopian_lands": (75, [("cyclops", 4, 60, 0), ("cyclops_mystic", 1, 90, 0)]),
    "cyclopian_b1": (80, [("cyclops", 3, 60, 0), ("cyclops_hunter", 1, 90, 0)]),
    "mordreds_lair": (70, [("widow", 4, 60, 0), ("recluse", 1, 90, 0)]),
    "jericho": (60, [("wild_soldier", 1, 60, 0), ("thief", 1, 60, 0)]),
    "the_underworld": (75, [("imp", 1, 60, 0)]),
    "the_underworld_b3": (80, [("imp", 4, 60, 0), ("imp_ranger", 2, 60, 0), ("imp_knight", 2, 60, 0),
                               ("imp_mage", 2, 60, 0)]),
    "kolasi": (110, [("harbinger", 1, 90, 0), ("fire_slime", 1, 90, 0), ("minotaur", 1, 90, 0)]),
    "the_abyss": (100, [("demon", 1, 90, 0), ("hellhound", 1, 90, 0), ("sorcerer", 1, 90, 0)]),
    "lowlands": (65, [("slime", 3, 30, 0), ("defiler", 2, 45, 0)]),
    "ghostlands": (60, [("butterfly", 1, 20, 0), ("ghost", 2, 60, 0)]),
    "ghostlands_b1": (90, [("ghost", 1, 60, 0)]),
    "ghostlands_b2": (90, [("revenant", 1, 90, 0)]),
    "ghostlands_b3": (90, [("shadow", 1, 90, 0)]),
    "realm_of_fury": (130, [("flame_fury", 1, 180, 0), ("frost_fury", 1, 180, 0), ("mana_fury", 1, 180, 0)]),
    "realm_of_wrath": (130, [("astral_trueshot", 1, 180, 0), ("void_goliath", 1, 180, 0), ("nether_slime", 1, 180, 0)]),
    "realm_of_loss": (130, [("violator", 1, 180, 0), ("castigator", 1, 180, 0), ("devastator", 1, 180, 0)]),
    "hidden_grove": (40, [("butterfly", 1, 20, 0)]),
    "trollbane": (60, [("spider", 1, 45, 0)]),
    "trollbane_b1": (65, [("spider", 3, 45, 0), ("widow", 1, 60, 0)]),
    "skittering_tunnel": (65, [("spider", 2, 45, 0), ("widow", 1, 60, 0)]),
    "farthing_wood": (70, [("cyclops_hunter", 1, 90, 0)]),
    "kilrathi_wilds": (65, [("defiler", 1, 45, 0)]),
    "giants_deep": (75, [("cyclops_mystic", 4, 90, 0), ("cyclops", 1, 60, 0), ("cyclops_hunter", 1, 90, 0)]),
    "burning_cauldron": (80, [("firewyrm", 1, 60, 0)]),
    "creeping_caverns": (80, [("gastropod", 1, 60, 0)]),
    "forgotten_temple": (85, [("ice_slime", 1, 60, 0)]),
    "gates_of_asterion": (60, [("minotaur", 1, 90, 0)]),
    "pit_of_suffering": (85, [("behemoth", 1, 90, 0)]),
    "orcish_lands": (80, [("orc", 5, 60, 0), ("crab", 1, 60, 0)]),
    "lorule_fortress": (85, [("orc_worker", 3, 90, 0), ("orc_warrior", 3, 90, 0), ("orc_mage", 2, 90, 0),
                             ("berzerker", 1, 90, 0), ("crab", 1, 60, 0)]),
    "braconis": (80, [("wasp", 1, 90, 0)]),
    "outlaw_hideout_b1": (85, [("thief", 1, 90, 0), ("bandit", 1, 90, 0), ("hunter", 1, 90, 0), ("wild_soldier", 1, 90, 0)]),
    "outlaw_hideout_b2": (85, [("thief", 1, 90, 0), ("bandit", 1, 90, 0), ("hunter", 1, 90, 0), ("wild_soldier", 1, 90, 0)]),
    "kings_end": (90, [("berzerker", 3, 90, 0), ("crab", 2, 60, 0), ("orc_mage", 1, 90, 0)]),
    "kings_end_b1": (95, [("berzerker", 1, 90, 0)]),
    "kings_end_b2": (70, [("berzerker", 1, 90, 0)]),
    "caverns_of_spite_b2": (95, [("shambler", 2, 120, 0), ("bloodseeker", 1, 120, 0), ("slimespitter", 1, 120, 0)]),
    "caverns_of_spite_b3": (95, [("shambler", 3, 120, 0), ("bloodseeker", 1, 120, 0), ("slimespitter", 1, 120, 0)]),
    "halls_of_sorrow_b2": (100, [("hero", 1, 120, 0), ("priestess", 1, 120, 0), ("necromancer", 1, 120, 0)]),
    "halls_of_sorrow_b3": (100, [("hero", 1, 120, 0), ("priestess", 1, 120, 0), ("necromancer", 1, 120, 0)]),
    "the_abyss_b5": (100, [("demon", 1, 90, 0), ("hellhound", 1, 90, 0), ("sorcerer", 1, 90, 0)]),
}


def main():
    dry = "--dry" in sys.argv
    world = json.loads((DATA / "world.json").read_text(encoding="utf-8"))
    maps = json.loads((DATA / "maps.json").read_text(encoding="utf-8"))
    mobs = json.loads((DATA / "mobs.json").read_text(encoding="utf-8"))
    npcs = json.loads((DATA / "npcs.json").read_text(encoding="utf-8"))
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
    # only cells reachable on foot from a stairs cell, a map spawn, a warp or a ferry landing count.
    people = [n for k, n in npcs.items() if not k.startswith("_")]
    seeds = [tuple(m["spawn"]) for m in maps] + [tuple(n["cell"]) for n in people]
    seeds += [tuple(w["to_cell"]) for m in maps for w in m["warps"]]
    seeds += [tuple(r["cell"]) for n in people for r in n.get("ferry", {}).values()]
    keep_clear = {tuple(w["cell"]) for m in maps for w in m["warps"]}
    for (rx, ry, w, h), data in crops:
        stairs = [(rx + (i // 4) % w, ry + (i // 4) // w) for i in range(0, len(data), 4) if data[i + 3]]
        seeds += stairs
        keep_clear.update(stairs)
    reachable = {}
    stack = list(seeds)
    while stack:
        x, y = stack.pop()
        if (x, y) in reachable or zone(x, y) in (5, 6):
            continue
        owner = map_of(x, y)
        if owner is None:
            continue
        reachable[(x, y)] = owner
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]

    # Monsters stay off safe ground and away from the cells players arrive on.
    barred = set()
    for (x, y) in reachable:
        if zone(x, y) in SAFE or (x, y) in keep_clear:
            for dy in range(-CLEARANCE, CLEARANCE + 1):
                for dx in range(-CLEARANCE, CLEARANCE + 1):
                    barred.add((x + dx, y + dy))

    def open_ground(x, y):
        # Not wedged into a dead end: at least two of the four neighbours can be walked to.
        return sum((x + dx, y + dy) in reachable for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))) >= 2

    total = 0
    for m in maps:
        # One stream per map: retuning a region leaves every other region where it was.
        rng = random.Random("%d:%s" % (SEED, m["id"]))
        cells_per_mob, rows = TABLE.get(m["id"], (0, []))
        if not rows:
            m["npc_spawns"] = []
            continue
        for mob, *_ in rows:
            assert mob in mobs, mob
        ground = sorted(c for c, owner in reachable.items() if owner == m["id"])
        candidates = [c for c in ground if c not in barred and zone(*c) not in BLOCKING and open_ground(*c)]
        # One point per block of `cells_per_mob` tiles, jittered inside the block: even cover, no grid look.
        side = max(2, round(cells_per_mob ** 0.5))
        blocks = {}
        for (x, y) in candidates:
            blocks.setdefault((x // side, y // side), []).append((x, y))
        points = []
        for key in sorted(blocks):
            cells = blocks[key]
            # A block that is mostly wall holds proportionally fewer monsters.
            if rng.random() < len(cells) / float(side * side) * (side * side / float(cells_per_mob)):
                points.append(rng.choice(cells))
        ordinary = [(mob, weight, respawn, cap) for mob, weight, respawn, cap in rows if weight > 0]
        placed = {}
        lords = {}
        spawns = []
        for (x, y) in points:
            territory = (x // TERRITORY, y // TERRITORY)
            if territory not in lords:
                lords[territory] = _pick(rng, ordinary, placed)
            choice = lords[territory] if rng.random() < DOMINANCE else _pick(rng, ordinary, placed)
            if choice is None or (choice[3] and placed.get(choice[0], 0) >= choice[3]):
                choice = _pick(rng, ordinary, placed)
            if choice is None:
                continue
            placed[choice[0]] = placed.get(choice[0], 0) + 1
            spawns.append({"mob": choice[0], "count": 1, "respawn_sec": choice[2], "anchor": [x, y], "radius": RADIUS})
        # Bosses (weight 0) stand alone, as deep into the map as the ground goes from any way in.
        for mob, weight, respawn, cap in rows:
            if weight == 0 and candidates:
                entries = [c for c in ground if c in keep_clear] or [tuple(m["spawn"])]
                for _ in range(cap):
                    far = max(candidates, key=lambda c: min(abs(c[0] - e[0]) + abs(c[1] - e[1]) for e in entries))
                    spawns.append({"mob": mob, "count": 1, "respawn_sec": respawn, "anchor": list(far), "radius": RADIUS})
                    entries.append(far)
                    placed[mob] = placed.get(mob, 0) + 1
        m["npc_spawns"] = spawns
        total += len(spawns)
        mix = ", ".join("%s %d" % kv for kv in sorted(placed.items()))
        print("%-18s %4d monsters on %6d reachable tiles (%s)" % (m["id"], len(spawns), len(ground), mix))
    print("total %d monsters" % total)
    if dry:
        return
    lines = ",\n".join("\t" + json.dumps(m, ensure_ascii=False) for m in maps)
    (DATA / "maps.json").write_text("[\n" + lines + "\n]\n", encoding="utf-8", newline="\n")


def _pick(rng, rows, placed):
    """A weighted kind that has not reached its cap, or None when every kind has."""
    free = [r for r in rows if not r[3] or placed.get(r[0], 0) < r[3]]
    if not free:
        return None
    return rng.choices(free, weights=[r[1] for r in free])[0]


if __name__ == "__main__":
    main()
