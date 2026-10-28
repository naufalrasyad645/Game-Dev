"""Copy every Mirage Realms sprite strip and icon the game data references into assets/mirage/.

Run from the project root:  python -I tools/sync_assets.py <extracted graphics dir> [Mirage.jar] [--prune]
The extracted dir is mirage-realms/download/mirage-assets/jar-deob/graphics/_split/graphics. Given the jar,
the UI font metrics (ui/defaultfont.fnt, Droid Sans 18; ui/mapfont.fnt, Verdana Bold 11 for name tags) are copied too; its page is the defaultfont region.
Only files the JSON data (or the UI lists below) actually names are copied, so the repo stays small;
--prune also deletes copies nothing references any more (with their .import files).
"""
import json
import re
import shutil
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "shared" / "data"
SPRITES = ROOT / "assets" / "mirage" / "sprites"
ICONS = ROOT / "assets" / "mirage" / "icons"
SKIN = ROOT / "assets" / "mirage" / "ui"
EFFECTS = ROOT / "assets" / "mirage" / "effects"
# Icons the UI draws that no data file names: empty equipment slots, the gold coin.
UI_ICONS = [
    "helmet-slot", "armour-slot", "gloves-slot", "boots-slot", "ring-slot", "necklace-slot", "charm-slot",
    "staff-slot", "shield-slot", "bow-slot", "ammunition-slot", "backpack", "close",
    "melee", "distance", "magic", "defence", "copper", "silver", "gold", "food", "heart", "mana",
]
# The menu skin (client/ui/mirage_skin.gd): 9-patch panes and buttons, tab icons and the font page.
UI_SKIN = [
    "translucent-pane", "more-translucent-pane", "translucent-pane-light", "tooltip-pane", "default-pane",
    "default-pane-white", "default-round", "default-round-down", "default-round-large", "default-scroll",
    "default-slider", "textfield", "square-button", "square-button-selection", "circle-button",
    "circle-button-selection", "backpack", "equipment", "blank-rune", "scroll", "shop", "close", "gold", "level",
    "defaultfont", "skills", "loot", "lootbag-normal", "lootbag-looted", "silver", "copper", "tick", "check-on",
    "check-off", "mapfont", "safe", "combat", "pvp", "pvp-combat", "red-skull-icon", "black-skull-icon", "appearance", "light",
    "town", "arena", "stacked", "food", "drunk", "exhausted", "monster-immunity",
    *["element-%d" % n for n in range(8)],
    *["emote-%d" % n for n in range(17)],
]
SPRITE_RE = re.compile(r"res://assets/mirage/sprites/(sprite-\d+)\.png")


def referenced() -> tuple[set[str], set[str]]:
    sprites: set[str] = set()
    icons: set[str] = set(UI_ICONS)
    for path in DATA.glob("*.json"):
        text = path.read_text(encoding="utf-8")
        sprites.update(SPRITE_RE.findall(text))
        walk(json.loads(text), icons)
    # Appearance sheets (shared/data/outfits.json) are named by sprite number, not by path.
    outfits = json.loads((DATA / "outfits.json").read_text(encoding="utf-8"))
    for slot in ("heads", "bodies", "backs"):
        sprites.update("sprite-%d" % e["sprite"] for e in outfits[slot] if e["sprite"] >= 0)
    sprites.update("sprite-%d" % s for s in outfits["skins"].values())
    return sprites, icons


def walk(node, icons: set[str]) -> None:
    if isinstance(node, dict):
        for key, value in node.items():
            if key == "icon" and isinstance(value, str):
                icons.add(value)
            else:
                walk(value, icons)
    elif isinstance(node, list):
        for value in node:
            walk(value, icons)


def prune(names: set[str], folder: Path) -> list[str]:
    removed = []
    for png in folder.glob("*.png"):
        if png.stem not in names:
            png.unlink()
            png.with_suffix(".png.import").unlink(missing_ok=True)
            removed.append(png.stem)
    return removed


def main() -> int:
    args = [a for a in sys.argv[1:] if a != "--prune"]
    if len(args) not in (1, 2):
        print(__doc__)
        return 1
    source = Path(args[0])
    sprites, icons = referenced()
    SPRITES.mkdir(parents=True, exist_ok=True)
    ICONS.mkdir(parents=True, exist_ok=True)
    missing = []
    for names, target in ((sprites, SPRITES), (icons, ICONS)):
        for name in sorted(names):
            src = source / f"{name}.png"
            if src.exists():
                shutil.copy2(src, target / src.name)
            else:
                missing.append(name)
    SKIN.mkdir(parents=True, exist_ok=True)
    for name in UI_SKIN:
        src = source / f"{name}.png"
        if src.exists():
            shutil.copy2(src, SKIN / src.name)
        else:
            missing.append(name)
    # Combat effects and floor splats (shared/data/fx.json): every sheet the client's effect enum names.
    fx = json.loads((DATA / "fx.json").read_text(encoding="utf-8"))
    EFFECTS.mkdir(parents=True, exist_ok=True)
    effect_names = sorted({"effect-%d" % e["sheet"] for e in fx["effects"].values()} |
                          {"liquid-%d" % n for n in fx["liquid"].values()})
    for name in effect_names:
        src = source / f"{name}.png"
        if src.exists():
            shutil.copy2(src, EFFECTS / src.name)
        else:
            missing.append(name)
    if len(args) == 2:
        with zipfile.ZipFile(args[1]) as jar:
            for font in ("defaultfont", "mapfont"):
                (SKIN / f"{font}.fnt").write_bytes(jar.read(f"ui/{font}.fnt"))
    print(f"sprites {len(sprites)}, icons {len(icons)}, skin {len(UI_SKIN)}, missing {missing or 'none'}")
    if "--prune" in sys.argv:
        removed = prune(sprites, SPRITES) + prune(icons, ICONS)
        print(f"pruned {len(removed)}: {removed}")
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
