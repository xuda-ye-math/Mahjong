#!/usr/bin/env python3
"""
Redesigned 64x64 close-up Hi-Bit pixel-art avatar builder for Mutsumi Wakaba (School).

Fixes three visual issues in the previous avatar thumbnails:
  1. Face too small / zoomed out compared to Sakiko, Mio, Rin, Yoi.
     -> Tight 920x920 head-and-upper-collar close-up matching the exact face-to-frame scale
        of the other characters (~60% face area, crisp golden eyes, 2-3px top crown margin).
  2. Harsh jagged neon-purple staircase outline from alpha=0 cutout of high-res rim glow.
     -> Unified opaque #0b1020 midnight-navy background matching all other characters +
        smooth rim-glow taming into a sleek dark-slate Hi-Bit pixel outline (#1c243a).
  3. Blink/action/expression scale & alignment consistency.
     -> Aligns high-res Desktop blink & expression frames to Desktop/avatar_neutral.png,
        composites ONLY the artist-drawn eyelids onto neutral (0.00% head/hair/collar jitter!),
        and builds matching 8-keyframe pixel-locked avatar_act_0..7.png + confident/sweat alts.
"""

from collections import deque
from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SCHOOL_DIR = ROOT / "assets" / "characters" / "mutsumi" / "school"
CHAR_DIR = ROOT / "assets" / "characters"
DESK_DIR = Path("/home/xuda/Desktop/若叶睦-校园")
SCRATCH_DIR = Path("/home/xuda/.gemini/antigravity/brain/0ee73cfe-5da5-4193-b0db-54a710ce1ab8/scratch")

BG_RGB = np.array([11.0, 16.0, 32.0], dtype=np.float32)  # Exact #0b1020 matching Sakiko/Mio/Roxy
CROP_NEUTRAL = (200, 12, 1120, 932)  # 920x920 tight head + upper collar close-up


def save_rgba(path: Path, arr: np.ndarray) -> None:
    Image.fromarray(arr, mode="RGBA").save(path, format="PNG", optimize=True)


def clean_and_tame_rim(rgb_u8: np.ndarray) -> np.ndarray:
    """Replace outer navy bg with exact #0b1020 and tame neon-violet rim glow into sleek dark slate."""
    H, W, _ = rgb_u8.shape
    arr = rgb_u8.astype(np.float32).copy()
    bg_ref = np.median(arr[:20, :20], axis=(0, 1))
    dist = np.abs(arr - bg_ref).max(axis=2)
    near_bg = dist <= 22.0

    bg_mask = np.zeros((H, W), dtype=bool)
    q = deque()
    for x in range(W):
        if near_bg[0, x] and not bg_mask[0, x]:
            bg_mask[0, x] = True
            q.append((0, x))
    for y in range(H):
        for x in (0, W - 1):
            if near_bg[y, x] and not bg_mask[y, x]:
                bg_mask[y, x] = True
                q.append((y, x))
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < H and 0 <= nx < W and not bg_mask[ny, nx] and near_bg[ny, nx]:
                bg_mask[ny, nx] = True
                q.append((ny, nx))

    arr[bg_mask] = BG_RGB

    # Wider outer rim band (36px at 1254px ≈ 2.2px at 64px) to catch crown purple glow cleanly
    band = bg_mask.copy()
    for _ in range(36):
        band |= np.roll(band, 1, 0) | np.roll(band, -1, 0) | np.roll(band, 1, 1) | np.roll(band, -1, 1)
    rim_zone = band & (~bg_mask)

    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    yy = np.mgrid[0:H, 0:W][0]
    # Crown & hair outer rim: any blue/purple excess over green in rim_zone above collar
    bg_excess = b - g
    is_crown = yy < int(H * 0.48)
    is_neon_rim = rim_zone & (yy < int(H * 0.78)) & (
        (is_crown & (bg_excess > 14.0) & (b > 95.0))
        | ((~is_crown) & (bg_excess > 20.0) & (b > 105.0))
    )

    rim_strength = np.clip((bg_excess - 12.0) / 50.0, 0.0, 1.0) * is_neon_rim.astype(np.float32)
    target_outline = np.array([25.0, 33.0, 54.0], dtype=np.float32)  # Clean Hi-Bit dark slate outline
    bright_hair_edge = (g > 152.0) & (r > 140.0) & is_neon_rim

    m3 = rim_strength[:, :, None]
    arr_dark = arr * (1.0 - m3 * 0.88) + target_outline * (m3 * 0.88)
    lum_b = (0.30 * r + 0.55 * g + 0.15 * b)[:, :, None]
    mint_edge = np.concatenate([lum_b * 0.90, lum_b * 1.00, lum_b * 0.95], axis=2)
    arr = np.where(bright_hair_edge[:, :, None], arr * 0.22 + mint_edge * 0.78, arr_dark)
    return np.clip(np.round(arr), 0, 255).astype(np.uint8)


def downsample_closeup_64(cleaned_crop_rgb: np.ndarray) -> np.ndarray:
    """Two-stage crisp Hi-Bit downsample to 64x64 opaque RGBA with balanced detail contrast."""
    im = Image.fromarray(cleaned_crop_rgb, mode="RGB")
    mid = im.resize((128, 128), Image.LANCZOS)
    mid = mid.filter(ImageFilter.UnsharpMask(radius=0.8, percent=58, threshold=2))
    small = mid.resize((64, 64), Image.LANCZOS)
    small = ImageEnhance.Contrast(small).enhance(1.06)
    small = ImageEnhance.Color(small).enhance(1.05)
    arr = np.array(small, dtype=np.uint8)
    dist_bg = np.abs(arr.astype(np.int32) - BG_RGB.astype(np.int32)).max(axis=2)
    arr[dist_bg <= 6] = BG_RGB.astype(np.uint8)
    out = np.zeros((64, 64, 4), dtype=np.uint8)
    out[:, :, :3] = arr
    out[:, :, 3] = 255
    return out


def align_source_to_neutral(src_rgb: np.ndarray, ref_rgb: np.ndarray) -> np.ndarray:
    """Find optimal (scale, dx, dy) mapping src_rgb face onto ref_rgb (1254x1254) and warp src_rgb."""
    H, W = ref_rgb.shape[:2]
    ref_s = np.array(Image.fromarray(ref_rgb).resize((314, 314), Image.BILINEAR), dtype=np.float32)
    patch_ref = ref_s[165:220, 120:210]

    best = (1e9, 1.0, 0, 0)
    src_im = Image.fromarray(src_rgb)
    for sc in np.linspace(1.00, 1.14, 15):
        sw = int(round(314 * sc))
        arr = np.array(src_im.resize((sw, sw), Image.BILINEAR), dtype=np.float32)
        for dy in range(-12, 13, 1):
            for dx in range(6, 28, 1):
                y0 = 165 + dy
                x0 = 120 + dx
                if y0 < 0 or x0 < 0 or y0 + 55 > sw or x0 + 90 > sw:
                    continue
                err = np.abs(arr[y0:y0 + 55, x0:x0 + 90] - patch_ref).mean()
                if err < best[0]:
                    best = (err, float(sc), dx, dy)

    _, sc, dx_s, dy_s = best
    # Map back to full 1254x1254
    sw_full = int(round(W * sc))
    resized = src_im.resize((sw_full, sw_full), Image.LANCZOS)
    dx_f = int(round(dx_s * (W / 314.0)))
    dy_f = int(round(dy_s * (H / 314.0)))
    aligned = Image.new("RGB", (W, H), tuple(BG_RGB.astype(int)))
    aligned.paste(resized, (-dx_f, -dy_f))
    return np.array(aligned, dtype=np.uint8)


def build_hi_eye_mask(crop_size: int = 920) -> np.ndarray:
    """
    Tight smoothstep elliptical eye mask strictly covering Mutsumi's two eyes inside
    the 920x920 CROP_NEUTRAL=(200, 12, 1120, 932) frame.
    """
    yy, xx = np.mgrid[0:crop_size, 0:crop_size].astype(np.float32)
    m = np.zeros((crop_size, crop_size), dtype=np.float32)
    # In 1254px Desktop/avatar_neutral: viewer-left eye ~(522, 650), viewer-right eye ~(795, 610)
    # Subtract crop origin (200, 12): ~(322, 638) and ~(595, 598)
    for (cx, cy, rx, ry) in [(324.0, 634.0, 108.0, 74.0), (596.0, 594.0, 114.0, 76.0)]:
        ang = math.radians(-8.0)
        dx = xx - cx
        dy = yy - cy
        u = dx * math.cos(ang) + dy * math.sin(ang)
        v = -dx * math.sin(ang) + dy * math.cos(ang)
        d = np.sqrt((u / rx) ** 2 + (v / ry) ** 2)
        e = np.clip((1.08 - d) / 0.28, 0.0, 1.0)
        e = e * e * (3.0 - 2.0 * e)
        m = np.maximum(m, e)
    return m


def blend_px(img: np.ndarray, x: int, y: int, col: tuple, alpha: float = 1.0) -> None:
    H, W = img.shape[:2]
    if 0 <= x < W and 0 <= y < H and alpha > 0.01:
        a = min(1.0, max(0.0, alpha))
        img[y, x, :3] = np.clip(
            np.round(img[y, x, :3].astype(np.float32) * (1.0 - a) + np.array(col, dtype=np.float32) * a),
            0, 255,
        ).astype(np.uint8)
        img[y, x, 3] = 255


def draw_star(img: np.ndarray, cx: int, cy: int, radius: int, core: tuple, ray: tuple, alpha: float = 1.0) -> None:
    if radius < 1 or alpha <= 0.02:
        return
    blend_px(img, cx, cy, core, alpha)
    for d in range(1, radius + 1):
        a = alpha * (1.0 - (d - 1) / max(1.0, float(radius)) * 0.48)
        c = core if d == 1 else ray
        blend_px(img, cx + d, cy, c, a)
        blend_px(img, cx - d, cy, c, a)
        blend_px(img, cx, cy + d, c, a)
        blend_px(img, cx, cy - d, c, a)
    if radius >= 3:
        da = alpha * 0.58
        blend_px(img, cx + 1, cy + 1, ray, da)
        blend_px(img, cx - 1, cy - 1, ray, da)
        blend_px(img, cx + 1, cy - 1, ray, da)
        blend_px(img, cx - 1, cy + 1, ray, da)


def build_all() -> None:
    x0, y0, x1, y1 = CROP_NEUTRAL

    neu_raw = np.array(Image.open(DESK_DIR / "avatar_neutral.png").convert("RGB"))
    b1_raw = np.array(Image.open(DESK_DIR / "avatar_blink_1.png").convert("RGB"))
    b2_raw = np.array(Image.open(DESK_DIR / "avatar_blink.png").convert("RGB"))
    conf_raw = np.array(Image.open(DESK_DIR / "avatar_confident.png").convert("RGB"))
    sw_raw = np.array(Image.open(DESK_DIR / "avatar_sweat.png").convert("RGB"))

    neu_clean = clean_and_tame_rim(neu_raw)
    neu_crop = neu_clean[y0:y1, x0:x1]
    av_neutral = downsample_closeup_64(neu_crop)

    # Align high-res blink frames to neutral, composite strictly inside eye mask -> 0.00% jitter!
    eye_m = build_hi_eye_mask(y1 - y0)[:, :, None]
    b1_aligned = align_source_to_neutral(b1_raw, neu_raw)
    b2_aligned = align_source_to_neutral(b2_raw, neu_raw)

    b1_crop = np.clip(np.round(neu_crop.astype(np.float32) * (1.0 - eye_m) + b1_aligned[y0:y1, x0:x1].astype(np.float32) * eye_m), 0, 255).astype(np.uint8)
    b2_crop = np.clip(np.round(neu_crop.astype(np.float32) * (1.0 - eye_m) + b2_aligned[y0:y1, x0:x1].astype(np.float32) * eye_m), 0, 255).astype(np.uint8)

    av_b1_raw = downsample_closeup_64(b1_crop)
    av_b2_raw = downsample_closeup_64(b2_crop)

    # Hard pixel-lock outside eye bounding box (x in [14..52], y in [26..48]) in 64x64 space
    # so UnsharpMask never perturbs a single pixel outside the eyes!
    def lock_eyes_64(base64: np.ndarray, src64: np.ndarray) -> np.ndarray:
        out = base64.copy()
        out[26:49, 13:52, :3] = src64[26:49, 13:52, :3]
        return out

    av_blink_1 = lock_eyes_64(av_neutral, av_b1_raw)
    av_blink = lock_eyes_64(av_neutral, av_b2_raw)

    # Align confident & sweat cleanly to neutral's exact face scale & headroom!
    conf_clean = clean_and_tame_rim(conf_raw)
    conf_aligned = align_source_to_neutral(conf_clean, neu_clean)
    av_confident = downsample_closeup_64(conf_aligned[y0:y1, x0:x1])

    sw_clean = clean_and_tame_rim(sw_raw)
    sw_aligned = align_source_to_neutral(sw_clean, neu_clean)
    av_sweat = downsample_closeup_64(sw_aligned[y0:y1, x0:x1])

    # Expression alt frames (matching Sakiko/Mio/Roxy style)
    MINT = (125, 216, 156)
    MINT_HI = (232, 255, 240)
    ROSE = (232, 93, 138)
    GOLD_HI = (255, 248, 214)

    av_confident_2 = av_confident.copy()
    draw_star(av_confident_2, 8, 10, 4, (255, 255, 255), MINT, 0.95)
    draw_star(av_confident_2, 56, 14, 3, GOLD_HI, ROSE, 0.85)

    av_sweat_2 = av_sweat.copy()
    blend_px(av_sweat_2, 56, 16, (255, 255, 255), 0.95)
    blend_px(av_sweat_2, 55, 17, (120, 215, 255), 0.95)
    blend_px(av_sweat_2, 56, 17, (170, 235, 255), 0.90)
    blend_px(av_sweat_2, 53, 27, (100, 200, 255), 0.90)
    blend_px(av_sweat_2, 53, 28, (205, 242, 255), 0.92)

    # 8-keyframe pixel-locked HUD Avatar special action on the redesigned close-up neutral!
    av_spec = [
        (av_neutral,  0, 0.00, 1, 0.30),
        (av_blink_1,  0, 0.30, 2, 0.60),
        (av_blink,   -2, 0.82, 3, 0.92),
        (av_blink,   -4, 0.98, 4, 1.00),
        (av_blink,   -7, 0.88, 3, 0.85),
        (av_blink_1, -9, 0.52, 2, 0.52),
        (av_neutral, -11, 0.20, 1, 0.22),
        (av_neutral, -12, 0.00, 0, 0.00),
    ]
    av_acts = []
    for base_av, ny_off, na, sp_r, sp_a in av_spec:
        af = base_av.copy()
        if na > 0.02:
            nx, ny = 54, 19 + ny_off
            pts = [(0, 4), (1, 4), (1, 3), (1, 2), (1, 1), (1, 0), (2, 0), (3, 1)]
            pset = set(pts)
            for px, py in pts:
                for ox, oy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    if (px + ox, py + oy) not in pset:
                        blend_px(af, nx + px + ox, ny + py + oy, (14, 18, 34), na * 0.65)
            for px, py in pts:
                blend_px(af, nx + px, ny + py, MINT_HI if py == 0 else MINT, na)
        if sp_r >= 1 and sp_a > 0.02:
            draw_star(af, 8, 10, sp_r, (255, 255, 255), MINT, sp_a * 0.95)
            if sp_r >= 3:
                draw_star(af, 55, 42, max(1, sp_r - 2), GOLD_HI, ROSE, sp_a * 0.78)
        av_acts.append(af)

    # Write all 15 avatar PNGs to assets/characters/mutsumi/school/
    save_rgba(SCHOOL_DIR / "avatar_neutral.png", av_neutral)
    save_rgba(SCHOOL_DIR / "avatar_blink_1.png", av_blink_1)
    save_rgba(SCHOOL_DIR / "avatar_blink.png", av_blink)
    save_rgba(SCHOOL_DIR / "avatar_confident.png", av_confident)
    save_rgba(SCHOOL_DIR / "avatar_confident_2.png", av_confident_2)
    save_rgba(SCHOOL_DIR / "avatar_sweat.png", av_sweat)
    save_rgba(SCHOOL_DIR / "avatar_sweat_2.png", av_sweat_2)
    for i, af in enumerate(av_acts):
        save_rgba(SCHOOL_DIR / f"avatar_act_{i}.png", af)

    # Metrics check
    for lbl, arr in [("avatar_blink_1", av_blink_1), ("avatar_blink", av_blink)] + [(f"avatar_act_{i}", f) for i, f in enumerate(av_acts)]:
        diff = np.abs(arr.astype(np.float32) - av_neutral.astype(np.float32)).mean(axis=2)
        outer_diff = (diff[:24, :] > 5.0).mean() * 100.0
        print(f"{lbl:14s}: mean_diff={diff.mean():5.2f}, changed(>5)={(diff>5).mean()*100:5.2f}%, top_hair_changed={outer_diff:5.2f}%")

    # Save QC comparison sheet: all characters' neutral avatars + Mutsumi full expression/blink/action strip!
    refs = [
        ("rin", CHAR_DIR / "rin/avatar_neutral.png"),
        ("yoi", CHAR_DIR / "yoi/avatar_neutral.png"),
        ("roxy", CHAR_DIR / "roxy/avatar_neutral.png"),
        ("mio", CHAR_DIR / "mio/avatar_neutral.png"),
        ("neco_arc", CHAR_DIR / "neco_arc/avatar_neutral.png"),
        ("sakiko", CHAR_DIR / "sakiko/uniform/avatar_neutral.png"),
        ("mutsumi NEW", SCHOOL_DIR / "avatar_neutral.png"),
        ("blink_1", SCHOOL_DIR / "avatar_blink_1.png"),
        ("blink", SCHOOL_DIR / "avatar_blink.png"),
        ("act_3", SCHOOL_DIR / "avatar_act_3.png"),
        ("confident", SCHOOL_DIR / "avatar_confident.png"),
        ("sweat", SCHOOL_DIR / "avatar_sweat.png"),
    ]
    sheet = Image.new("RGB", (len(refs) * 136, 136 + 68 + 24), (16, 24, 43))
    draw = ImageDraw.Draw(sheet)
    for i, (lbl, p) in enumerate(refs):
        im = Image.open(p).convert("RGBA")
        ox = i * 136 + 4
        sheet.paste(im.resize((128, 128), Image.NEAREST), (ox, 22))
        draw.rectangle([ox, 22, ox + 127, 149], outline=(80, 120, 145))
        sheet.paste(im.resize((52, 52), Image.NEAREST), (ox + 38, 160))
        draw.rectangle([ox + 38, 160, ox + 89, 211], outline=(95, 165, 130))
        draw.text((ox + 2, 4), lbl, fill=(225, 245, 240))
    sheet.save(SCRATCH_DIR / "mutsumi_avatars_final_qc.png")
    print("Saved all 15 redesigned avatars and QC sheet -> mutsumi_avatars_final_qc.png")


if __name__ == "__main__":
    build_all()
