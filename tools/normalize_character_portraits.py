#!/usr/bin/env python3
"""
Normalize all character half-body portrait & animation PNGs under assets/characters/
to a unified 256x256 (1:1 square) RGBA canvas, bottom-flush and visually centered.

Every frame (half.png, half_blink_*.png, half_act_*.png) within a character/skin folder
receives the EXACT same integer pixel offset so animations remain 100.0% pixel-locked
with zero inter-frame drift or resampling blur.
"""

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
CHAR_DIR = ROOT / "assets" / "characters"
SCRATCH_DIR = Path("/home/xuda/.gemini/antigravity/brain/0ee73cfe-5da5-4193-b0db-54a710ce1ab8/scratch")
TARGET = 256

# Optional fine horizontal centering tweaks (applied only when canvas is currently non-256 or shifted)
# Value is desired final x-center of the alpha bounding box of half.png (default: 128).
CENTER_OVERRIDES = {
    "sakiko/uniform": 132,  # Keeps face/torso closer to center despite right-held mahjong tile
    "mutsumi/school": None, # Already 256x256 and head centered at x=128 (guitar headstock extends right)
}


def compute_shift(rel_key: str, half_paths: list[Path]) -> tuple[int, int]:
    """Compute a safe integer (dx, dy) placing all frames cleanly inside 256x256."""
    base_im = Image.open(half_paths[0].parent / "half.png").convert("RGBA")
    w, h = base_im.size
    arr = np.array(base_im)
    ys, xs = np.where(arr[:, :, 3] > 20)
    bx0, by0, bx1, by1 = int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())

    # Union bounding box across all half*.png in this folder so no animation frame ever clips!
    ux0, uy0, ux1, uy1 = bx0, by0, bx1, by1
    for p in half_paths:
        a = np.array(Image.open(p).convert("RGBA"))[:, :, 3]
        py, px = np.where(a > 20)
        if len(px):
            ux0 = min(ux0, int(px.min()))
            uy0 = min(uy0, int(py.min()))
            ux1 = max(ux1, int(px.max()))
            uy1 = max(uy1, int(py.max()))

    # Vertical: keep bottom flush at y = TARGET - 1 (255)
    dy = (TARGET - 1) - by1
    # Guard against clipping top of any frame
    if uy0 + dy < 0:
        dy = -uy0

    # Horizontal
    if rel_key in CENTER_OVERRIDES and CENTER_OVERRIDES[rel_key] is None:
        dx = (TARGET - w) // 2
    else:
        desired_cx = CENTER_OVERRIDES.get(rel_key, 128)
        cur_cx = (bx0 + bx1) / 2.0
        dx = int(round(desired_cx - cur_cx))
        # Clamp dx so union bbox of all animation frames stays safely within [0, TARGET - 1]
        dx = max(-ux0, min((TARGET - 1) - ux1, dx))

    return dx, dy


def normalize_folder(folder: Path) -> None:
    rel_key = str(folder.relative_to(CHAR_DIR))
    half_paths = sorted(folder.glob("half*.png"))
    if not half_paths:
        return

    dx, dy = compute_shift(rel_key, half_paths)
    changed = 0
    for p in half_paths:
        im = Image.open(p).convert("RGBA")
        w, h = im.size
        if w == TARGET and h == TARGET and dx == 0 and dy == 0:
            continue
        canvas = Image.new("RGBA", (TARGET, TARGET), (0, 0, 0, 0))
        canvas.paste(im, (dx, dy))
        canvas.save(p, format="PNG", optimize=True)
        changed += 1

    # Verify result on half.png
    im_after = Image.open(folder / "half.png").convert("RGBA")
    arr = np.array(im_after)
    ys, xs = np.where(arr[:, :, 3] > 20)
    cx = (xs.min() + xs.max()) / 2.0
    print(
        f"{rel_key:20s}: shift=({dx:+3d}, {dy:+3d}) updated={changed:2d}/{len(half_paths):2d} "
        f"-> size={im_after.size}, bbox=({xs.min()},{ys.min()})..({xs.max()},{ys.max()}), cx={cx:.1f}"
    )


def render_audit_sheet() -> None:
    dirs = sorted({p.parent for p in CHAR_DIR.rglob("half.png")})
    cols = 5
    rows = (len(dirs) + cols - 1) // cols
    cell = TARGET
    sheet = Image.new("RGB", (cols * cell, rows * (cell + 26)), (18, 22, 32))
    draw = ImageDraw.Draw(sheet)
    for idx, d in enumerate(dirs):
        r, c = divmod(idx, cols)
        ox, oy = c * cell, r * (cell + 26) + 22
        im = Image.open(d / "half.png").convert("RGBA")
        arr = np.array(im)
        ys, xs = np.where(arr[:, :, 3] > 20)
        cx = (xs.min() + xs.max()) / 2.0
        draw.rectangle([ox, oy, ox + cell - 1, oy + cell - 1], outline=(85, 165, 130), width=1)
        draw.line([(ox + 128, oy), (ox + 128, oy + cell - 1)], fill=(45, 55, 75), width=1)
        sheet.paste(im, (ox, oy), im)
        rel = str(d.relative_to(CHAR_DIR))
        draw.text((ox + 4, oy - 18), f"{rel} {im.size[0]}x{im.size[1]} cx={cx:.0f} y={ys.min()}..{ys.max()}", fill=(215, 245, 230))
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)
    sheet.save(SCRATCH_DIR / "all_chars_half_normalized.png")


def main() -> None:
    dirs = sorted({p.parent for p in CHAR_DIR.rglob("half.png")})
    for d in dirs:
        normalize_folder(d)
    render_audit_sheet()
    print("Saved audit sheet -> all_chars_half_normalized.png")


if __name__ == "__main__":
    main()
