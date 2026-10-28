"""Build shared/data/outfits.json from the Mirage Realms client's appearance enums.

Run from the project root:  python -I tools/build_outfits.py <decompiled sources dir>
The sources dir is mirage-realms/sdcard/mirage-jar/sources/uk/co/harveydogs/mirage. A character is four
stacked 11-frame sheets (client CreatureAppearanceComponent): back item, body (tinted), skin, head (hair
or hat, tinted). The enums give each outfit's sprite, gender, vocations and unlock requirements; the
palette class gives the 72 paint colours. Display names follow the wiki's Outfits page where it names them.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "shared" / "data" / "outfits.json"
ENUMS = "shared/VlQcXfgpCFhm0FC60ki4o"
# Platform key constants the decompiler substituted for plain sprite ids and levels.
CONSTANTS = {
    "Input.Keys.NUM_LOCK": 143, "Input.Keys.F7": 137, "Input.Keys.F8": 138, "Input.Keys.F9": 139,
    "Input.Keys.F10": 140, "Input.Keys.F11": 141, "Input.Keys.F12": 142, "Input.Keys.F13": 183,
    "Input.Keys.F14": 184, "Input.Keys.F15": 185,
    **{"Input.Keys.NUMPAD_%d" % n: 144 + n for n in range(10)},
    "Input.Keys.NUMPAD_DIVIDE": 154, "Input.Keys.NUMPAD_MULTIPLY": 155, "Input.Keys.NUMPAD_SUBTRACT": 156,
    "Input.Keys.NUMPAD_ADD": 157, "Input.Keys.NUMPAD_DOT": 158, "Input.Keys.NUMPAD_COMMA": 159,
    "User32.VK_BROWSER_SEARCH": 170, "User32.VK_VOLUME_DOWN": 174, "User32.VK_VOLUME_UP": 175,
    "User32.VK_MEDIA_NEXT_TRACK": 176, "User32.VK_MEDIA_PREV_TRACK": 177, "User32.VK_MEDIA_STOP": 178,
    "User32.VK_MEDIA_PLAY_PAUSE": 179, "User32.VK_LAUNCH_MAIL": 180, "User32.VK_LAUNCH_MEDIA_SELECT": 181,
    "User32.VK_LAUNCH_APP1": 182, "CoreGraphics.kCGErrorFailure": 1000,
}
# Wiki Outfits names for the client's numbered hair entries; other names come from the enum.
NAMES = {
    "MALE_DEFAULT": "Default", "MALE_ONE": "Medium Length", "MALE_TWO": "Long", "MALE_THREE": "Spiky",
    "MALE_FOUR": "Smooth Mohawk", "MALE_FIVE": "Bearded Default", "MALE_SIX": "Bearded Smooth Mohawk",
    "MALE_SEVEN": "Bald Beard", "MALE_EIGHT": "Funeral for a friend", "MALE_NINE": "Bald",
    "MESSY_MALE_HAIR": "Messy", "MOHAWK_BEARD": "Bearded Spiky Mohawk",
    "FEMALE_DEFAULT": "Default", "FEMALE_ONE": "Long Puffy Hair", "FEMALE_TWO": "Long Sideburns",
    "FEMALE_THREE": "Cowlicks", "FEMALE_FOUR": "Straight Hair", "FEMALE_FIVE": "Cowlick Ponytail",
    "FEMALE_SIX": "Short Pigtails", "FEMALE_SEVEN": "Braids", "FEMALE_EIGHT": "Medium Puffy Hair",
    "FEMALE_NINE": "Plain Ponytail", "SQUIDBOY_GIRL_HAIR": "Side Ponytail", "LONG_DOUBLE_PIGTAILS": "Long Double Pigtails",
    "UWU_EARS": "\"UWU Ears\"", "PUMPKIN": "Pumpkin Hat", "KNIGHT_SQUID_HELMET": "Full Hood", "SKULL_HORNS": "Broken Revenant Skull",
    "SHAMAN_HAT": "Turban", "RANGER_HAT": "Ranger Helm", "MAGE_HAT": "Wizard Hat", "LOKI_HELMET": "Loki",
    "MALE_KNIGHT": "Knight", "MALE_MAGE": "Mage", "MALE_RANGER": "Ranger", "MALE_SHAMAN": "Shaman",
    "SECOND_MAGE": "Alternate Mage Garb", "DEFENCE_100": "Wooden Shield", "SMALL_GOLD_SHIELD": "Golden Shield",
    "SRUSH_SWORD": "Red Golden Sword", "MELEE_100": "Dual Swords", "DISTANCE_50": "Curved Bow",
    "DISTANCE_100": "Diamond Bow", "SRUSH_STAFF": "Lava Staff", "MAGIC_100": "Fairy Blade", "FIRE_STAFF": "Ruby Staff",
}
ENTRY = re.compile(r"^\s*([A-Z_0-9]+)\((.*)\)[,;]\s*$", re.M)


def value(token):
    token = token.strip()
    if re.fullmatch(r"-?\d+", token):
        return int(token)
    if token in CONSTANTS:
        return CONSTANTS[token]
    raise ValueError("unknown constant %s" % token)


def classes(text):
    names = re.findall(r"bMIYEXV4Gxh0g9DwLw\.([A-Z]+)", text)
    return [] if names == ["NONE"] else [n.lower() for n in names]


def gender(token):
    g = token.split(".")[-1].strip().lower()
    return "any" if g == "none" else g


def title(enum_name):
    return NAMES.get(enum_name, enum_name.replace("_", " ").title())


def entries(path):
    return [(m.group(1), m.group(2)) for m in ENTRY.finditer(path.read_text(encoding="utf-8"))]


def main(argv):
    if len(argv) != 1:
        print(__doc__)
        return 1
    src = Path(argv[0])
    enums = src / ENUMS / "yY8x1yOsuoav"
    heads = []
    for name, args in entries(enums / "D4yZmsobaWAL.java"):
        sprite, sex, rest = args.split(",", 2)
        level = int(rest.rsplit(",", 1)[1])
        heads.append({"id": name.lower(), "name": title(name), "sprite": value(sprite), "gender": gender(sex),
                      "classes": classes(rest), "level": level})
    bodies = []
    for name, args in entries(enums / "hX8vspdxxdgMyMJ28.java"):
        sprite, _, voc = args.split(",")
        bodies.append({"id": name.lower(), "name": title(name), "sprite": value(sprite), "classes": classes(voc)})
    backs = []
    for name, args in entries(enums / "NT6CLfh1EFZKAgt882tQ6RNRZLmx.java"):
        if name in ("NONE", "PAINT_BRUSH"):
            continue  # NONE is "no back item"; the Paint Brush needs level 1000 or a developer whitelist
        sprite, rest = args.split(",", 1)
        voc, numbers = rest.rsplit("}", 1)
        level, melee, distance, magic, defence = (value(n) for n in numbers.strip(", ").split(","))
        backs.append({"id": name.lower(), "name": title(name), "sprite": value(sprite), "classes": classes(voc),
                      "level": level, "melee": melee, "distance": distance, "magic": magic, "defence": defence})
    palette = re.findall(r'add\("([0-9a-f]{6})"\)', (src / ENUMS / "c491C1DcOuQrIS.java").read_text(encoding="utf-8"))
    skins = {name.lower(): int(arg) for name, arg in entries(enums / "cRp2wNrbVttjbgiAAOCCjsdcdE5d.java")}
    vocations = {}
    for name, args in entries(src / ENUMS / "bMIYEXV4Gxh0g9DwLw.java"):
        colour = args.rsplit(",", 1)[1].strip().strip('"').lstrip("#").lower()
        vocations[name.lower()] = colour
    out = {
        "_source": "Mirage Realms client appearance enums (tools/build_outfits.py). A character is back, body (tinted), "
                   "skin and head (tinted) sheets sharing one frame; the back item draws on top only when facing north.",
        "colours": palette,
        "skins": skins,
        "default_heads": {"male": 4, "female": 81, "shaman_male": 11, "shaman_female": 88},
        "class_colours": {k: v for k, v in vocations.items() if k in ("knight", "mage", "ranger", "shaman")},
        "heads": heads,
        "bodies": bodies,
        "backs": backs,
    }
    OUT.write_text(json.dumps(out, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("%d heads, %d bodies, %d backs, %d colours, skins %s" % (len(heads), len(bodies), len(backs), len(palette), skins))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
