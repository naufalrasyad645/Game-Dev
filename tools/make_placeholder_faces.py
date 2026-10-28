"""Placeholder faces until the team's real photos arrive: each member's sprite head, scaled to FACE_SIZE.

Usage: python tools/make_placeholder_faces.py
Real faces replace these with: python tools/pixelate_face.py photo.jpg assets/faces/mN.png
"""

import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
FACE_SIZE = 32  # keep in sync with Constants.FACE_SIZE
FRAME = 18
DOWN_IDLE = 3  # MirageSprite.IDLE_FRAMES[DOWN]


def res_path(res: str) -> Path:
    return ROOT / res.removeprefix("res://")


def main() -> None:
    members = json.loads((ROOT / "shared/data/members.json").read_text(encoding="utf-8"))
    for member in members:
        strip = Image.open(res_path(member["sprite"])).convert("RGBA")
        # Top-centre 16x16 of the down-facing idle frame is the head and shoulders.
        head = strip.crop((DOWN_IDLE * FRAME + 1, 0, DOWN_IDLE * FRAME + 17, 16))
        face = Image.new("RGBA", head.size, (28, 24, 20, 255))
        face.alpha_composite(head)
        face.convert("RGB").resize((FACE_SIZE, FACE_SIZE), Image.NEAREST).save(res_path(member["face"]))
        print(member["id"], "->", member["face"])


if __name__ == "__main__":
    main()
