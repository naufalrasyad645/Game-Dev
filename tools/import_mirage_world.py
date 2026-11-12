"""Import areas of the real Mirage Realms world from the client's map cache.

Run from the project root:
    python -I tools/import_mirage_world.py <mirage-cache/live dir> <world resources dir>
The cache dir holds <floor>.map (0 = overworld, -1.. = underground); the resources dir is the client's
assets/world folder (tiles.tsx, tileset/packed.atlas, tileset/packed.png, XOR 0x89 in the jar).

Which areas are cut out is set by "crops" in shared/data/world.json (real map coordinates, y-up, as the
client stores them). Game space puts floor f at x + 1000 * -f and flips y (gy = 999 - y), so every floor
sits side by side in one tile space and stairs link the same x/y one floor apart. A crop's optional "slot"
replaces -f for floors that would not fit the TileMapLayer's int16 cells (The Mirage, floor -100, is
reached by portals, not stairs).

.map format (decompiled client): 14-byte header (int64 version, u16 width, u16 height, u16 draw layers = 5),
then width*height cells of 16 bytes, big-endian: 5 x u16 tile gid (0 = empty, gid - 1 = atlas index),
u8 zone type, f32 speed multiplier, u8 light source.

Writes:
    assets/mirage/world/tiles.png      every world tile on a 64-wide grid, then one strip per animation
    assets/mirage/world/tiles.json     grid size and animation strips for client/world.gd
    assets/mirage/world/layer<N>.bin   Godot TileMapLayer.tile_map_data for draw layer N, all crops
    shared/data/world/<crop>.bin       4 bytes per cell (zone, speed x100, light, stairs) for shared/grid.gd
"""
import io
import json
import re
import struct
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
WORLD_JSON = ROOT / "shared" / "data" / "world.json"
ZONE_DIR = ROOT / "shared" / "data" / "world"
ART_DIR = ROOT / "assets" / "mirage" / "world"
XOR_KEY = 0x89
TILE = 16
HEADER = 14
COLUMNS = 64
FLOOR_STRIDE = 1000
ZONE_BLOCKED = 5
ZONE_LOS_BLOCKED = 6
ZONE_STAIRS = 9
## Tiles are drawn only this close to land, walls or stairs: the widest view (zoom x1, wide screen) shows 43.
KEEP_TILES = 48
STAIRS = ["up-north", "up-east", "up-south", "up-west", "down-north", "down-east", "down-south", "down-west"]


def unxor(data, plain_prefix):
    return data if data.startswith(plain_prefix) else bytes(b ^ XOR_KEY for b in data)


def load_tileset(res_dir):
    atlas = unxor((res_dir / "tileset" / "packed.atlas").read_bytes(), b"\npacked").decode("utf-8")
    page = Image.open(io.BytesIO(unxor((res_dir / "tileset" / "packed.png").read_bytes(), b"\x89PNG"))).convert("RGBA")
    regions = {}
    current = None
    for line in atlas.splitlines():
        if not line.strip():
            current = None
        elif not line.startswith(" ") and ":" not in line:
            current = {"name": line.strip()}
        elif current is not None:
            key, _, value = line.strip().partition(":")
            if key == "xy":
                current["xy"] = tuple(int(n) for n in value.split(","))
            elif key == "index" and current["name"] == "tiles":
                x, y = current["xy"]
                regions[int(value)] = page.crop((x, y, x + TILE, y + TILE))
    tsx = unxor((res_dir / "tiles.tsx").read_bytes(), b"<?xml").decode("utf-8")
    animations = {}
    stairs = {}
    for match in re.finditer(r'<tile id="(\d+)"[^>]*>(.*?)</tile>', tsx, re.S):
        tile_id, body = int(match.group(1)), match.group(2)
        frames = [(int(f), int(d)) for f, d in re.findall(r'<frame tileid="(\d+)" duration="(\d+)"', body)]
        if frames:
            animations[tile_id] = frames
        direction = re.search(r'<property name="stairs" value="([^"]+)"', body)
        if direction and direction.group(1) in STAIRS:
            stairs[tile_id] = STAIRS.index(direction.group(1)) + 1
    return regions, animations, stairs


def build_sheet(regions, animations):
    """Base tiles at (i % 64, i // 64); each animation gets its frames side by side on rows below."""
    count = max(regions) + 1
    base_rows = -(-count // COLUMNS)
    coords = {i: (i % COLUMNS, i // COLUMNS) for i in regions}
    strips = []
    x, y = 0, base_rows
    for tile_id in sorted(animations):
        frames = animations[tile_id]
        if x + len(frames) > COLUMNS:
            x, y = 0, y + 1
        strips.append({"coord": [x, y], "frames": [f for f, _ in frames], "durations": [d / 1000.0 for _, d in frames]})
        coords[tile_id] = (x, y)
        x += len(frames)
    sheet = Image.new("RGBA", (COLUMNS * TILE, (y + 1) * TILE), (0, 0, 0, 0))
    for i, img in regions.items():
        sheet.paste(img, ((i % COLUMNS) * TILE, (i // COLUMNS) * TILE))
    for strip in strips:
        sx, sy = strip["coord"]
        for n, frame in enumerate(strip["frames"]):
            if frame in regions:
                sheet.paste(regions[frame], ((sx + n) * TILE, sy * TILE))
    return sheet, coords, [{"coord": s["coord"], "durations": s["durations"]} for s in strips]


class MapFloor:
    def __init__(self, path):
        self.data = path.read_bytes()
        _, self.width, self.height, self.layers = struct.unpack(">qHHH", self.data[:HEADER])
        self.cell_size = self.layers * 2 + 6
        self._tiles = struct.Struct(">%dH" % self.layers)

    def cell(self, x, y):
        o = HEADER + (y * self.width + x) * self.cell_size
        tiles = self._tiles.unpack_from(self.data, o)
        o += self.layers * 2
        zone = self.data[o]
        speed = struct.unpack_from(">f", self.data, o + 1)[0]
        light = self.data[o + 5]
        return tiles, zone, speed, light


    def zone(self, x, y):
        return self.data[HEADER + (y * self.width + x) * self.cell_size + self.layers * 2]

    def near_content(self, x0, y0, w, h):
        """Per cell of the area (rows bottom-up), whether anything a player can stand next to lies within
        KEEP_TILES. A floor is one area per crop, so most of it is open sea or solid rock nobody can see:
        those tiles are left out of the art. On a floor of sea or lava the content is the land; on a floor
        of rock (walkable in the data, sealed off by walls) it is the walls, water and stairs of the caves."""
        void = self.zone(0, 0) == ZONE_BLOCKED
        rows = []
        for y in range(y0, y0 + h):
            if void:
                seeds = [self.zone(x, y) != ZONE_BLOCKED for x in range(x0, x0 + w)]
            else:
                seeds = [self.zone(x, y) in (ZONE_BLOCKED, ZONE_LOS_BLOCKED, ZONE_STAIRS) for x in range(x0, x0 + w)]
            rows.append(_spread(seeds))
        return [_spread(column) for column in zip(*rows)]


def _spread(seeds):
    """Marks every position within KEEP_TILES of a set one."""
    out = [False] * len(seeds)
    for sweep in (range(len(seeds)), range(len(seeds) - 1, -1, -1)):
        left = 0
        for i in sweep:
            left = KEEP_TILES + 1 if seeds[i] else left - 1
            if left > 0:
                out[i] = True
    return out


def game_cell(slot, x, y):
    return x + FLOOR_STRIDE * slot, FLOOR_STRIDE - 1 - y


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 1
    cache_dir, res_dir = Path(argv[0]), Path(argv[1])
    world = json.loads(WORLD_JSON.read_text(encoding="utf-8"))
    regions, animations, stair_tiles = load_tileset(res_dir)
    sheet, coords, strips = build_sheet(regions, animations)
    ART_DIR.mkdir(parents=True, exist_ok=True)
    ZONE_DIR.mkdir(parents=True, exist_ok=True)
    sheet.save(ART_DIR / "tiles.png")
    (ART_DIR / "tiles.json").write_text(json.dumps({"columns": COLUMNS, "tile": TILE, "animations": strips}, indent=1) + "\n", encoding="utf-8")

    layers = None
    floors = {}
    for crop in world["crops"]:
        floor = int(crop["floor"])
        if floor not in floors:
            floors[floor] = MapFloor(cache_dir / ("%d.map" % floor))
        m = floors[floor]
        if layers is None:
            layers = [bytearray(struct.pack("<H", 0)) for _ in range(m.layers)]
        x0, y0, w, h = crop["real"]
        gx0, gy0 = game_cell(int(crop.get("slot", -floor)), x0, y0 + h - 1)
        crop["rect"] = [gx0, gy0, w, h]
        zones = bytearray()
        unknown_stairs = 0
        stairs_count = 0
        # near[col][y - y0]: the two spreads leave the area column by column.
        near = m.near_content(x0, y0, w, h)
        for row in range(h):
            y = y0 + h - 1 - row
            for col in range(w):
                x = x0 + col
                tiles, zone, speed, light = m.cell(x, y)
                stairs = 0
                drawn = near[col][y - y0]
                for layer, gid in enumerate(tiles):
                    if gid == 0:
                        continue
                    local = gid - 1
                    stairs = stairs or stair_tiles.get(local, 0)
                    if not drawn:
                        continue
                    ax, ay = coords.get(local, (0, 0))
                    layers[layer] += struct.pack("<hhHHHH", gx0 + col, gy0 + row, 0, ax, ay, 0)
                if zone == ZONE_STAIRS:
                    stairs_count += 1
                    unknown_stairs += stairs == 0
                zones += bytes((zone, max(0, min(255, round(speed * 100))), light, stairs))
        (ZONE_DIR / ("%s.bin" % crop["id"])).write_bytes(bytes(zones))
        print("%s: floor %d, %dx%d at %s, %d stairs (%d without direction)" % (crop["id"], floor, w, h, crop["rect"][:2], stairs_count, unknown_stairs))
    for n, blob in enumerate(layers):
        (ART_DIR / ("layer%d.bin" % n)).write_bytes(bytes(blob))
        print("layer%d: %d cells" % (n, (len(blob) - 2) // 12))
    WORLD_JSON.write_text(json.dumps(world, indent="\t") + "\n", encoding="utf-8")
    print("tiles.png %dx%d, %d animations" % (sheet.width, sheet.height, len(strips)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
