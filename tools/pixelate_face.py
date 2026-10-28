"""Turn a face photo into the pixelated portrait the brief asks for.

Usage: python tools/pixelate_face.py photo.jpg assets/faces/m1.png [--size 32] [--colors 24]

Crops the centre square, downsamples to --size px and reduces the palette so it reads as pixel art.
Godot scales it up with nearest filtering, so keep the output small.
"""

import argparse

from PIL import Image


def pixelate(src: str, dst: str, size: int, colors: int) -> None:
    image = Image.open(src).convert("RGB")
    side = min(image.size)
    left = (image.width - side) // 2
    top = (image.height - side) // 2
    square = image.crop((left, top, left + side, top + side))
    small = square.resize((size, size), Image.LANCZOS)
    small.quantize(colors=colors, method=Image.Quantize.MEDIANCUT).convert("RGB").save(dst)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("src")
    parser.add_argument("dst")
    parser.add_argument("--size", type=int, default=32)
    parser.add_argument("--colors", type=int, default=24)
    args = parser.parse_args()
    pixelate(args.src, args.dst, args.size, args.colors)
    print(f"{args.src} -> {args.dst} ({args.size}px, {args.colors} colours)")


if __name__ == "__main__":
    main()
