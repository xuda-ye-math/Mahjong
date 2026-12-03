#!/usr/bin/env python3
"""
Pixel-locked blink, larger-amplitude 12-keyframe Hi-Bit special actions, and redesigned
64x64 close-up avatars for Mutsumi Wakaba's Stage (Ave Mujica · Mortis) and Collab
(Arknights × Ave Mujica "Somniloquium Serenum") skins.

Key guarantees:
  - half.png remains 100% preserved as keyframe #0 (unified 256x256 square)
  - half_blink_1/2: 0.000% body/outfit jitter (eye-mask composite only)
  - half_act_0..11: larger expressive motion amplitude than School, 100% Hi-Bit pixel art style,
    flicker-free continuous alpha hair breeze (moving blue-violet rim intact!), and seamless
    return to half.png on frame 11
  - avatar_*.png (15 frames per skin): tight head close-up matching School/Sakiko/Mio/Roxy
    face proportions, opaque #0b1020 navy bg, tamed dark-slate outline, 0.00% blink jitter
"""

from collections import deque
from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
CHAR_DIR = ROOT / "assets" / "characters"
MUTSUMI_DIR = CHAR_DIR / "mutsumi"
SCRATCH_DIR = Path("/home/xuda/.gemini/antigravity/brain/0ee73cfe-5da5-4193-b0db-54a710ce1ab8/scratch")
BG_RGB = np.array([11.0, 16.0, 32.0], dtype=np.float32)  # #0b1020


def load_rgba(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGBA"), dtype=np.uint8)


def save_rgba(path: Path, arr: np.ndarray) -> None:
    Image.fromarray(arr, mode="RGBA").save(path, format="PNG", optimize=True)


# ---------------------------------------------------------------------------
# Shared Half-Body Primitives (Eye Lock, Flicker-Free Hair Breeze, Pixel VFX)
# ---------------------------------------------------------------------------

def make_eye_mask_256(eyes: list[tuple], ang_deg: float = -10.5, y_clamp: tuple = (54, 98), x_clamp: tuple = (104, 162)) -> np.ndarray:
    H, W = 256, 256
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    m = np.zeros((H, W), dtype=np.float32)
    ang = math.radians(ang_deg)
    ca, sa = math.cos(ang), math.sin(ang)
    for (cx, cy, rx, ry) in eyes:
        dx = xx - cx
        dy = yy - cy
        u = dx * ca + dy * sa
        v = -dx * sa + dy * ca
        d = np.sqrt((u / rx) ** 2 + (v / ry) ** 2)
        e = np.clip((1.08 - d) / 0.28, 0.0, 1.0)
        e = e * e * (3.0 - 2.0 * e)
        m = np.maximum(m, e)
    m[(yy < y_clamp[0]) | (yy > y_clamp[1]) | (xx < x_clamp[0]) | (xx > x_clamp[1])] = 0.0
    return m


def composite_eyes(base_rgba: np.ndarray, eye_src: np.ndarray, mask: np.ndarray) -> np.ndarray:
    out = base_rgba.astype(np.float32).copy()
    m3 = mask[:, :, None]
    out[:, :, :3] = out[:, :, :3] * (1.0 - m3) + eye_src[:, :, :3].astype(np.float32) * m3
    out[:, :, 3] = base_rgba[:, :, 3].astype(np.float32)
    return np.clip(np.round(out), 0, 255).astype(np.uint8)


def apply_smooth_hair_warp(
    canvas: np.ndarray,
    h0: np.ndarray,
    w_map: np.ndarray,
    body_lock: np.ndarray,
    amp: float,
    phase: float,
    side_sign: float = -1.0,  # -1.0 drifts left, +1.0 drifts right
    roi: tuple = (0, 80, 256, 240),
    wave_freq: float = 0.030,
) -> np.ndarray:
    """Flicker-free continuous-alpha breeze wave moving both hair and blue-violet rim together."""
    if abs(amp) < 1e-3:
        return canvas
    out = canvas.copy()
    H, W = h0.shape[:2]
    x0, y0, x1, y1 = roi
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    w = w_map[y0:y1, x0:x1]

    wave = np.sin(phase - (yy - float(y0)) * wave_freq)
    disp_x = w * amp * side_sign * (1.75 + 0.95 * wave)
    disp_y = w * amp * (1.05 * np.cos(phase - (yy - float(y0)) * (wave_freq * 0.9)))

    sx = np.clip(xx - disp_x, 0.0, W - 1.001)
    sy = np.clip(yy - disp_y, 0.0, H - 1.001)
    sx0 = np.floor(sx).astype(np.int32)
    sy0 = np.floor(sy).astype(np.int32)
    fx = sx - sx0
    fy = sy - sy0

    src_a = (h0[:, :, 3].astype(np.float32) / 255.0) * (~body_lock).astype(np.float32)
    src_rgb = h0[:, :, :3].astype(np.float32)

    a00 = src_a[sy0, sx0]
    a10 = src_a[sy0, sx0 + 1]
    a01 = src_a[sy0 + 1, sx0]
    a11 = src_a[sy0 + 1, sx0 + 1]
    a_s = a00 * (1 - fx) * (1 - fy) + a10 * fx * (1 - fy) + a01 * (1 - fx) * fy + a11 * fx * fy

    rgb_s = np.zeros((y1 - y0, x1 - x0, 3), dtype=np.float32)
    for c in range(3):
        v00 = src_rgb[sy0, sx0, c] * a00
        v10 = src_rgb[sy0, sx0 + 1, c] * a10
        v01 = src_rgb[sy0 + 1, sx0, c] * a01
        v11 = src_rgb[sy0 + 1, sx0 + 1, c] * a11
        num = v00 * (1 - fx) * (1 - fy) + v10 * fx * (1 - fy) + v01 * (1 - fx) * fy + v11 * fx * fy
        rgb_s[:, :, c] = np.where(a_s > 1e-4, num / np.maximum(a_s, 1e-4), 0.0)

    a_smooth = np.clip((a_s - 0.08) / 0.84, 0.0, 1.0)
    a_smooth = a_smooth * a_smooth * (3.0 - 2.0 * a_smooth)
    new_alpha = np.clip(np.round(a_smooth * 255.0), 0, 255).astype(np.uint8)

    active = (w > 0.005) & (~body_lock[y0:y1, x0:x1])
    sub = out[y0:y1, x0:x1]
    sub_rgb = sub[:, :, :3].copy()
    sub_a = sub[:, :, 3].copy()
    sub_rgb[active] = np.where(
        (new_alpha[active] > 0)[:, None],
        np.clip(np.round(rgb_s[active]), 0, 255).astype(np.uint8),
        0,
    )
    sub_a[active] = new_alpha[active]
    out[y0:y1, x0:x1, :3] = sub_rgb
    out[y0:y1, x0:x1, 3] = sub_a
    return out


def blend_px(img: np.ndarray, x: int, y: int, col: tuple, alpha: float) -> None:
    H, W = img.shape[:2]
    if not (0 <= x < W and 0 <= y < H) or alpha <= 0.01:
        return
    a = min(1.0, max(0.0, alpha))
    dst_a = img[y, x, 3] / 255.0
    out_a = a + dst_a * (1.0 - a)
    if out_a < 1e-4:
        return
    dst_rgb = img[y, x, :3].astype(np.float32)
    src_rgb = np.array(col, dtype=np.float32)
    out_rgb = (src_rgb * a + dst_rgb * dst_a * (1.0 - a)) / out_a
    img[y, x, :3] = np.clip(np.round(out_rgb), 0, 255).astype(np.uint8)
    img[y, x, 3] = int(np.clip(round(out_a * 255.0), 0, 255))


def draw_sparkle(img: np.ndarray, cx: int, cy: int, radius: int, core: tuple, ray: tuple, alpha: float = 1.0) -> None:
    if alpha <= 0.02 or radius < 1:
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
        da = alpha * 0.56
        blend_px(img, cx + 1, cy + 1, ray, da)
        blend_px(img, cx - 1, cy - 1, ray, da)
        blend_px(img, cx + 1, cy - 1, ray, da)
        blend_px(img, cx - 1, cy + 1, ray, da)


def draw_arc(img: np.ndarray, cx: float, cy: float, r: float, a0: float, a1: float, col: tuple, core: tuple, alpha: float, thick: float = 1.3) -> None:
    if alpha <= 0.02 or r < 4.0:
        return
    steps = max(28, int(r * abs(a1 - a0) * 0.045))
    drawn = set()
    for s in range(steps + 1):
        t = s / float(steps)
        fade = math.sin(t * math.pi) ** 0.72
        ang = math.radians(a0 + (a1 - a0) * t)
        px = int(round(cx + math.cos(ang) * r))
        py = int(round(cy + math.sin(ang) * r))
        if (px, py) not in drawn:
            drawn.add((px, py))
            blend_px(img, px, py, core if fade > 0.70 else col, alpha * fade)
            if thick > 1.05 and fade > 0.42:
                px2 = int(round(cx + math.cos(ang) * (r + 1.0)))
                py2 = int(round(cy + math.sin(ang) * (r + 1.0)))
                if (px2, py2) not in drawn:
                    drawn.add((px2, py2))
                    blend_px(img, px2, py2, col, alpha * fade * 0.52)


def draw_rose_petal(img: np.ndarray, cx: int, cy: int, tilt: int, col_main: tuple, col_hi: tuple, col_dark: tuple, alpha: float) -> None:
    """Crisp Hi-Bit pixel crimson rose petal (3 orientation variants for graceful flutter)."""
    if alpha <= 0.02:
        return
    if tilt % 3 == 0:
        pts_m = [(-1, -1), (0, -1), (1, -1), (-2, 0), (-1, 0), (0, 0), (1, 0), (-1, 1), (0, 1)]
        pts_h = [(0, -1), (1, -1), (0, 0)]
        pts_d = [(-2, 0), (-1, 1)]
    elif tilt % 3 == 1:
        pts_m = [(0, -2), (-1, -1), (0, -1), (1, -1), (-1, 0), (0, 0), (1, 0), (0, 1)]
        pts_h = [(0, -2), (1, -1)]
        pts_d = [(-1, 0), (0, 1)]
    else:
        pts_m = [(-2, -1), (-1, -1), (0, -1), (-1, 0), (0, 0), (1, 0), (2, 0), (0, 1), (1, 1)]
        pts_h = [(0, -1), (1, 0), (2, 0)]
        pts_d = [(-2, -1), (-1, 0)]
    for dx, dy in pts_m:
        blend_px(img, cx + dx, cy + dy, col_main, alpha)
    for dx, dy in pts_h:
        blend_px(img, cx + dx, cy + dy, col_hi, alpha * 0.92)
    for dx, dy in pts_d:
        blend_px(img, cx + dx, cy + dy, col_dark, alpha * 0.85)


def add_diagonal_sheen(img: np.ndarray, h0: np.ndarray, box: tuple, sweep: float, width: float, col_hi: tuple, col_mid: tuple, intensity: float, pred=None) -> None:
    """Smooth continuous Gaussian diagonal sheen (zero hard edges or cropped bands)."""
    if intensity <= 0.01:
        return
    x0, y0, x1, y1 = box
    bw = max(1.0, float(x1 - x0))
    bh = max(1.0, float(y1 - y0))
    inv_w = 1.0 / max(0.05, width)
    for y in range(max(0, y0), min(256, y1 + 1)):
        for x in range(max(0, x0), min(256, x1 + 1)):
            if h0[y, x, 3] < 200:
                continue
            r, g, b = int(h0[y, x, 0]), int(h0[y, x, 1]), int(h0[y, x, 2])
            if pred is not None and not pred(r, g, b):
                continue
            diag = (x - x0) / bw * 0.65 + (y - y0) / bh * 0.75
            u = (diag - sweep) * inv_w
            if abs(u) > 2.4:
                continue
            g_w = math.exp(-u * u * 1.45)
            if g_w < 0.03:
                continue
            col = col_hi if g_w > 0.68 else col_mid
            blend_px(img, x, y, col, intensity * g_w)


# ---------------------------------------------------------------------------
# Shared Redesigned 64x64 Close-Up Avatar Builder
# ---------------------------------------------------------------------------

def clean_and_tame_rim(rgb_u8: np.ndarray, crown_y_frac: float = 0.50, rim_band_px: int = 34) -> np.ndarray:
    H, W, _ = rgb_u8.shape
    arr = rgb_u8.astype(np.float32).copy()
    bg_ref = np.median(arr[:18, :18], axis=(0, 1))
    near_bg = np.abs(arr - bg_ref).max(axis=2) <= 22.0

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

    band = bg_mask.copy()
    for _ in range(rim_band_px):
        band |= np.roll(band, 1, 0) | np.roll(band, -1, 0) | np.roll(band, 1, 1) | np.roll(band, -1, 1)
    rim_zone = band & (~bg_mask)

    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    yy = np.mgrid[0:H, 0:W][0]
    bg_excess = b - g
    is_crown = yy < int(H * crown_y_frac)
    is_neon_rim = rim_zone & (yy < int(H * 0.85)) & (
        (is_crown & (bg_excess > 16.0) & (b > 95.0))
        | ((~is_crown) & (bg_excess > 22.0) & (b > 110.0))
    )
    rim_strength = np.clip((bg_excess - 14.0) / 50.0, 0.0, 1.0) * is_neon_rim.astype(np.float32)
    target_outline = np.array([25.0, 32.0, 52.0], dtype=np.float32)
    bright_edge = (g > 148.0) & (r > 136.0) & is_neon_rim

    m3 = rim_strength[:, :, None]
    arr_dark = arr * (1.0 - m3 * 0.85) + target_outline * (m3 * 0.85)
    lum_b = (0.30 * r + 0.55 * g + 0.15 * b)[:, :, None]
    mint_edge = np.concatenate([lum_b * 0.90, lum_b * 1.00, lum_b * 0.95], axis=2)
    arr = np.where(bright_edge[:, :, None], arr * 0.25 + mint_edge * 0.75, arr_dark)
    return np.clip(np.round(arr), 0, 255).astype(np.uint8)


def downsample_closeup_64(crop_rgb: np.ndarray) -> np.ndarray:
    im = Image.fromarray(crop_rgb, mode="RGB")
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


def align_avatar_to_ref(src_rgb: np.ndarray, ref_rgb: np.ndarray, face_box_frac: tuple) -> np.ndarray:
    """Align src_rgb face to ref_rgb (same resolution) using multi-scale lower-face matching."""
    H, W = ref_rgb.shape[:2]
    S = 256
    ref_s = np.array(Image.fromarray(ref_rgb).resize((S, S), Image.BILINEAR), dtype=np.float32)
    fx0, fy0, fx1, fy1 = [int(round(v * S)) for v in face_box_frac]
    patch_ref = ref_s[fy0:fy1, fx0:fx1]

    best = (1e9, 1.0, 0, 0)
    src_im = Image.fromarray(src_rgb)
    for sc in np.linspace(0.92, 1.12, 11):
        sw = int(round(S * sc))
        arr = np.array(src_im.resize((sw, sw), Image.BILINEAR), dtype=np.float32)
        for dy in range(-18, 19, 2):
            for dx in range(-18, 19, 2):
                y0, x0 = fy0 + dy, fx0 + dx
                if y0 < 0 or x0 < 0 or y0 + (fy1 - fy0) > sw or x0 + (fx1 - fx0) > sw:
                    continue
                err = np.abs(arr[y0:y0 + (fy1 - fy0), x0:x0 + (fx1 - fx0)] - patch_ref).mean()
                if err < best[0]:
                    best = (err, float(sc), dx, dy)
    # Refine +/- 2px
    _, bsc, bdx, bdy = best
    for sc in np.linspace(bsc - 0.02, bsc + 0.02, 5):
        sw = int(round(S * sc))
        arr = np.array(src_im.resize((sw, sw), Image.BILINEAR), dtype=np.float32)
        for dy in range(bdy - 3, bdy + 4):
            for dx in range(bdx - 3, bdx + 4):
                y0, x0 = fy0 + dy, fx0 + dx
                if y0 < 0 or x0 < 0 or y0 + (fy1 - fy0) > sw or x0 + (fx1 - fx0) > sw:
                    continue
                err = np.abs(arr[y0:y0 + (fy1 - fy0), x0:x0 + (fx1 - fx0)] - patch_ref).mean()
                if err < best[0]:
                    best = (err, float(sc), dx, dy)

    _, sc, dx_s, dy_s = best
    sw_full = int(round(W * sc))
    resized = src_im.resize((sw_full, sw_full), Image.LANCZOS)
    dx_f = int(round(dx_s * (W / float(S))))
    dy_f = int(round(dy_s * (H / float(S))))
    aligned = Image.new("RGB", (W, H), tuple(BG_RGB.astype(int)))
    aligned.paste(resized, (-dx_f, -dy_f))
    return np.array(aligned, dtype=np.uint8)


def make_hi_eye_mask(size: int, eyes_crop: list[tuple], ang_deg: float = -10.0) -> np.ndarray:
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    m = np.zeros((size, size), dtype=np.float32)
    ang = math.radians(ang_deg)
    ca, sa = math.cos(ang), math.sin(ang)
    for (cx, cy, rx, ry) in eyes_crop:
        dx = xx - cx
        dy = yy - cy
        u = dx * ca + dy * sa
        v = -dx * sa + dy * ca
        d = np.sqrt((u / rx) ** 2 + (v / ry) ** 2)
        e = np.clip((1.08 - d) / 0.28, 0.0, 1.0)
        e = e * e * (3.0 - 2.0 * e)
        m = np.maximum(m, e)
    return m


def blend_px_opaque(img: np.ndarray, x: int, y: int, col: tuple, alpha: float = 1.0) -> None:
    H, W = img.shape[:2]
    if 0 <= x < W and 0 <= y < H and alpha > 0.01:
        a = min(1.0, max(0.0, alpha))
        img[y, x, :3] = np.clip(
            np.round(img[y, x, :3].astype(np.float32) * (1.0 - a) + np.array(col, dtype=np.float32) * a),
            0, 255,
        ).astype(np.uint8)
        img[y, x, 3] = 255


def draw_star_opaque(img: np.ndarray, cx: int, cy: int, radius: int, core: tuple, ray: tuple, alpha: float = 1.0) -> None:
    if radius < 1 or alpha <= 0.02:
        return
    blend_px_opaque(img, cx, cy, core, alpha)
    for d in range(1, radius + 1):
        a = alpha * (1.0 - (d - 1) / max(1.0, float(radius)) * 0.48)
        c = core if d == 1 else ray
        blend_px_opaque(img, cx + d, cy, c, a)
        blend_px_opaque(img, cx - d, cy, c, a)
        blend_px_opaque(img, cx, cy + d, c, a)
        blend_px_opaque(img, cx, cy - d, c, a)
    if radius >= 3:
        da = alpha * 0.58
        blend_px_opaque(img, cx + 1, cy + 1, ray, da)
        blend_px_opaque(img, cx - 1, cy - 1, ray, da)
        blend_px_opaque(img, cx + 1, cy - 1, ray, da)
        blend_px_opaque(img, cx - 1, cy + 1, ray, da)


# ---------------------------------------------------------------------------
# SKIN 1: 若叶睦-演出 (Ave Mujica · Mortis)
# ---------------------------------------------------------------------------

def build_stage() -> None:
    skin_dir = MUTSUMI_DIR / "stage"
    bak_dir = SCRATCH_DIR / "mutsumi_stage_orig"
    desk_dir = Path("/home/xuda/Desktop/若叶睦-演出")

    h0 = load_rgba(bak_dir / "half.png")
    hb1_orig = load_rgba(bak_dir / "half_blink_1.png")
    hb2_orig = load_rgba(bak_dir / "half_blink_2.png")

    eye_m = make_eye_mask_256([(123.5, 74.0, 12.0, 7.8), (150.5, 68.5, 12.5, 8.0)], ang_deg=-11.0, y_clamp=(58, 83), x_clamp=(110, 165))
    hb1 = composite_eyes(h0, hb1_orig, eye_m)
    hb2 = composite_eyes(h0, hb2_orig, eye_m)

    # Dual-side hair breeze masks (left & right free-floating locks, strictly locking capelet/torso!)
    H, W = 256, 256
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)

    # Left hair boundary cleanly hugging left silhouette of black/crimson capelet & puff sleeve:
    # y=80..118: x=96; y=118..164: slopes to x=76; y=164..216: slopes to x=78
    left_body_x = np.where(
        yy <= 118.0,
        96.0,
        np.where(yy <= 164.0, 96.0 - (yy - 118.0) * 0.44, 75.8 + (yy - 164.0) * 0.08),
    )
    lock_L = (xx >= left_body_x) | (yy < 80.0) | (yy > 218.0)
    w_L = np.clip((left_body_x - 2.0 - xx) / 22.0, 0.0, 1.0) * np.clip((yy - 82.0) / 18.0, 0.0, 1.0) * np.clip((218.0 - yy) / 16.0, 0.0, 1.0)
    w_L = w_L * w_L * (3.0 - 2.0 * w_L)
    w_L[lock_L] = 0.0

    # Right hair locks billowing cleanly outside right capelet/sleeve (x > 186..204, y=104..194)
    right_body_x = np.where(
        yy <= 140.0,
        168.0 + (yy - 104.0) * 0.55,
        187.8 + (yy - 140.0) * 0.20,
    )
    lock_R = (xx <= right_body_x) | (yy < 104.0) | (yy > 196.0)
    w_R = np.clip((xx - (right_body_x + 2.0)) / 18.0, 0.0, 1.0) * np.clip((yy - 104.0) / 16.0, 0.0, 1.0) * np.clip((196.0 - yy) / 14.0, 0.0, 1.0)
    w_R = w_R * w_R * (3.0 - 2.0 * w_R)
    w_R[lock_R] = 0.0

    # Palette: Ave Mujica Crimson + Gold + Emerald
    CRIMSON = (224, 72, 90)
    CRIMSON_HI = (255, 166, 182)
    CRIMSON_DK = (145, 28, 48)
    GOLD = (240, 196, 90)
    GOLD_HI = (255, 248, 212)
    EMERALD = (110, 232, 168)

    # Larger amplitude 12-keyframe "Mortis · Masquerade Curtain"
    # (eye_st, hair_amp, hair_ph, sheen_pos, sheen_int, brooch_r, brooch_a, arc_r, arc_a, petal_t)
    kfs = [
        (0, 0.14, 0.25, 0.05, 0.22, 1, 0.25,  0.0, 0.00, 0.00),
        (1, 0.42, 0.70, 0.22, 0.48, 3, 0.58, 26.0, 0.38, 0.08),
        (2, 0.80, 1.25, 0.44, 0.78, 5, 0.92, 42.0, 0.75, 0.18),
        (2, 1.18, 1.85, 0.68, 0.92, 7, 1.00, 58.0, 0.88, 0.30),
        (2, 1.38, 2.50, 0.90, 0.85, 6, 0.94, 74.0, 0.76, 0.42),
        (2, 1.42, 3.15, 1.10, 0.68, 5, 0.82, 88.0, 0.56, 0.54),
        (2, 1.22, 3.75, 1.28, 0.45, 4, 0.65, 98.0, 0.34, 0.66),
        (1, 0.88, 4.30, 1.42, 0.25, 3, 0.45,  0.0, 0.00, 0.78),
        (1, 0.52, 4.78, 1.55, 0.10, 2, 0.26,  0.0, 0.00, 0.88),
        (0, 0.24, 5.15, 1.65, 0.00, 1, 0.12,  0.0, 0.00, 0.96),
        (0, 0.08, 5.42, 1.75, 0.00, 0, 0.00,  0.0, 0.00, -1.0),
        (0, 0.00, 5.60, 1.85, 0.00, 0, 0.00,  0.0, 0.00, -1.0),
    ]

    # 5 crimson rose petals drifting in sweeping theatrical arcs across the frame
    petals_cfg = [
        # (x_start, y_start, vx, vy, sway_amp, phase_off, t_delay)
        (42,  26,  +44, +96, 10.0, 0.0, 0.00),
        (214, 34,  -48, +104, 12.0, 1.4, 0.05),
        (188, 18,  -30, +88, 8.0,  2.7, 0.12),
        (68,  68,  +38, +92, 9.0,  4.0, 0.16),
        (230, 102, -52, +82, 7.0,  5.1, 0.22),
    ]

    # Single continuous full-figure golden sheen on crimson beret, capelet & gold embroidery (strictly skipping skin/hair!)
    is_gold_or_red = lambda r, g, b: (r > 115 and r > b + 32 and g < 126) or (r > 142 and g > 110 and b < 84)

    half_acts = []
    for idx, (eye_st, h_amp, h_ph, sh_p, sh_i, br_r, br_a, arc_r, arc_a, pt) in enumerate(kfs):
        frm = h0.copy() if eye_st == 0 else (hb1.copy() if eye_st == 1 else hb2.copy())

        # Generous dual-side hair breeze (max ~3.4px left, ~3.0px right — visibly larger than School!)
        frm = apply_smooth_hair_warp(frm, h0, w_L, lock_L, h_amp * 1.12, h_ph, side_sign=-1.0, roi=(14, 80, 100, 220), wave_freq=0.028)
        frm = apply_smooth_hair_warp(frm, h0, w_R, lock_R, h_amp * 0.95, h_ph + 0.55, side_sign=+1.0, roi=(164, 102, 242, 198), wave_freq=0.032)

        # Single unbroken full-figure golden stage spotlight sweep (zero horizontal cuts!)
        add_diagonal_sheen(frm, h0, (64, 4, 210, 252), sh_p * 0.92, 0.24, GOLD_HI, GOLD, sh_i * 0.42, pred=is_gold_or_red)

        # Theatrical crimson & gold masquerade arcs framing outside her silhouette (never crossing face!)
        if arc_a > 0.01:
            draw_arc(frm, 136.0, 118.0, max(54.0, arc_r + 22.0), -138.0, -42.0, GOLD, GOLD_HI, arc_a * 0.72, 1.3)
            draw_arc(frm, 136.0, 128.0, max(44.0, arc_r * 0.90), 148.0, 212.0, CRIMSON, CRIMSON_HI, arc_a * 0.78, 1.25)
            draw_arc(frm, 136.0, 128.0, max(44.0, arc_r * 0.90), -32.0, 32.0, CRIMSON, CRIMSON_HI, arc_a * 0.78, 1.25)

        # Radiant emerald & gold starlight burst on Mortis brooch (136, 118) + red beret gleam (146, 14)
        if br_r >= 1 and br_a > 0.02:
            draw_sparkle(frm, 136, 118, br_r, (255, 255, 242), EMERALD, br_a * 0.96)
            if br_r >= 3:
                draw_sparkle(frm, 152, 16, max(2, br_r - 2), GOLD_HI, CRIMSON, br_a * 0.84)
                draw_sparkle(frm, 54, 106, max(2, br_r - 3), GOLD_HI, GOLD, br_a * 0.76)

        # 5 fluttering crimson rose petals drifting across the stage
        if pt >= 0.0:
            for p_idx, (xs, ys, vx, vy, sw, ph, dl) in enumerate(petals_cfg):
                lt = (pt - dl) / max(0.05, 1.0 - dl)
                if 0.0 < lt < 1.0:
                    pa = math.sin(lt * math.pi) * 0.95
                    px = int(round(xs + vx * lt + math.sin(lt * 5.2 + ph) * sw))
                    py = int(round(ys + vy * lt))
                    draw_rose_petal(frm, px, py, idx + p_idx, CRIMSON, CRIMSON_HI, CRIMSON_DK, pa)

        half_acts.append(frm)

    # Save half frames
    save_rgba(skin_dir / "half_blink_1.png", hb1)
    save_rgba(skin_dir / "half_blink_2.png", hb2)
    for i, f in enumerate(half_acts):
        save_rgba(skin_dir / f"half_act_{i}.png", f)

    # --- Redesigned 64x64 Close-Up Avatars for Stage (Desktop 1024x1024) ---
    neu_raw = np.array(Image.open(desk_dir / "avatar_neutral.png").convert("RGB"))
    b1_raw = np.array(Image.open(desk_dir / "avatar_blink_1.png").convert("RGB"))
    b2_raw = np.array(Image.open(desk_dir / "avatar_blink.png").convert("RGB"))
    conf_raw = np.array(Image.open(desk_dir / "avatar_confident.png").convert("RGB"))
    sw_raw = np.array(Image.open(desk_dir / "avatar_sweat.png").convert("RGB"))

    # Tight close-up matching School/Sakiko/Mio/Roxy face scale (beret kisses top cleanly):
    # In 1024x1024 Stage: beret top y~25, eyes y~490, chin y~655, face center x~492
    # Crop 740x740: x in [122..862], y in [42..782] -> face big & crisp, beret frames crown nicely, emerald brooch at bottom!
    cx0, cy0, cx1, cy1 = (122, 42, 862, 782)
    csize = cy1 - cy0

    neu_clean = clean_and_tame_rim(neu_raw, crown_y_frac=0.52, rim_band_px=30)
    neu_crop = neu_clean[cy0:cy1, cx0:cx1]
    av_neu = downsample_closeup_64(neu_crop)

    # Eyes inside 740x740 crop: in 1024px eyes are ~(410, 505) & (575, 475) -> minus (122, 42) = (288, 463) & (453, 433)
    av_eye_m = make_hi_eye_mask(csize, [(288.0, 463.0, 82.0, 56.0), (453.0, 433.0, 84.0, 56.0)], ang_deg=-10.5)[:, :, None]
    b1_al = align_avatar_to_ref(b1_raw, neu_raw, (0.34, 0.50, 0.64, 0.68))
    b2_al = align_avatar_to_ref(b2_raw, neu_raw, (0.34, 0.50, 0.64, 0.68))

    b1_crop = np.clip(np.round(neu_crop.astype(np.float32) * (1.0 - av_eye_m) + b1_al[cy0:cy1, cx0:cx1].astype(np.float32) * av_eye_m), 0, 255).astype(np.uint8)
    b2_crop = np.clip(np.round(neu_crop.astype(np.float32) * (1.0 - av_eye_m) + b2_al[cy0:cy1, cx0:cx1].astype(np.float32) * av_eye_m), 0, 255).astype(np.uint8)

    av_b1 = av_neu.copy()
    av_b1[30:49, 14:52, :3] = downsample_closeup_64(b1_crop)[30:49, 14:52, :3]
    av_b2 = av_neu.copy()
    av_b2[30:49, 14:52, :3] = downsample_closeup_64(b2_crop)[30:49, 14:52, :3]

    conf_clean = clean_and_tame_rim(conf_raw, crown_y_frac=0.52, rim_band_px=30)
    conf_al = align_avatar_to_ref(conf_clean, neu_clean, (0.34, 0.50, 0.64, 0.68))
    av_conf = downsample_closeup_64(conf_al[cy0:cy1, cx0:cx1])

    sw_clean = clean_and_tame_rim(sw_raw, crown_y_frac=0.52, rim_band_px=30)
    sw_al = align_avatar_to_ref(sw_clean, neu_clean, (0.34, 0.50, 0.64, 0.68))
    av_sw = downsample_closeup_64(sw_al[cy0:cy1, cx0:cx1])

    av_conf2 = av_conf.copy()
    draw_star_opaque(av_conf2, 9, 10, 4, GOLD_HI, CRIMSON, 0.95)
    draw_star_opaque(av_conf2, 55, 14, 3, (255, 255, 255), GOLD, 0.90)

    av_sw2 = av_sw.copy()
    blend_px_opaque(av_sw2, 55, 17, (255, 255, 255), 0.95)
    blend_px_opaque(av_sw2, 54, 18, (120, 215, 255), 0.95)
    blend_px_opaque(av_sw2, 53, 28, (100, 200, 255), 0.92)
    blend_px_opaque(av_sw2, 53, 29, (205, 242, 255), 0.92)

    # 8-keyframe pixel-locked Stage HUD avatar action (serene closed eyes + gold starlight + falling crimson rose petal!)
    av_acts = []
    av_spec = [
        (av_neu, 0.00, 1, 0.25, -1),
        (av_b1,  0.35, 2, 0.60,  0),
        (av_b2,  0.82, 4, 0.95,  1),
        (av_b2,  0.98, 5, 1.00,  2),
        (av_b2,  0.88, 4, 0.88,  3),
        (av_b1,  0.52, 2, 0.52,  4),
        (av_neu, 0.20, 1, 0.22,  5),
        (av_neu, 0.00, 0, 0.00, -1),
    ]
    for base_av, pa, sp_r, sp_a, pstep in av_spec:
        af = base_av.copy()
        if sp_r >= 1 and sp_a > 0.02:
            draw_star_opaque(af, 9, 10, sp_r, GOLD_HI, GOLD, sp_a * 0.95)
            if sp_r >= 3:
                draw_star_opaque(af, 33, 61, max(1, sp_r - 2), (255, 255, 245), EMERALD, sp_a * 0.85)
        if pstep >= 0 and pa > 0.05:
            px = 56 - pstep * 2
            py = 8 + pstep * 6
            for dx, dy in [(-1, 0), (0, 0), (1, 0), (0, 1)]:
                blend_px_opaque(af, px + dx, py + dy, CRIMSON_HI if (dx == 0 and dy == 0) else CRIMSON, pa)
        av_acts.append(af)

    save_rgba(skin_dir / "avatar_neutral.png", av_neu)
    save_rgba(skin_dir / "avatar_blink_1.png", av_b1)
    save_rgba(skin_dir / "avatar_blink.png", av_b2)
    save_rgba(skin_dir / "avatar_confident.png", av_conf)
    save_rgba(skin_dir / "avatar_confident_2.png", av_conf2)
    save_rgba(skin_dir / "avatar_sweat.png", av_sw)
    save_rgba(skin_dir / "avatar_sweat_2.png", av_sw2)
    for i, f in enumerate(av_acts):
        save_rgba(skin_dir / f"avatar_act_{i}.png", f)

    print(f"[STAGE] half_blink_1 lower_body={(np.abs(hb1.astype(float)-h0.astype(float)).mean(2)[100:,:]>5).mean()*100:.3f}%, "
          f"half_blink_2 lower_body={(np.abs(hb2.astype(float)-h0.astype(float)).mean(2)[100:,:]>5).mean()*100:.3f}%, "
          f"av_blink_1 top_hair={(np.abs(av_b1.astype(float)-av_neu.astype(float)).mean(2)[:28,:]>5).mean()*100:.2f}%")
    save_skin_qc("stage", h0, hb1, hb2, half_acts, av_neu, av_b1, av_b2, av_acts, av_conf, av_sw)


# ---------------------------------------------------------------------------
# SKIN 2: 若叶睦-联动 (Arknights × Ave Mujica "无忧梦呓")
# ---------------------------------------------------------------------------

def render_collab_raised_hand(
    canvas: np.ndarray,
    h0: np.ndarray,
    angle_deg: float,
    pivot: tuple = (204.0, 146.0),
) -> np.ndarray:
    """
    Smoothly pivot Mutsumi-Collab's raised right gloved hand & fingers (x >= 189, y in [106..147])
    around the ruffled white lace wrist cuff (204, 146).
    Strictly preserves the cream bunny-ear ribbon (x <= 189) and composites the ruffled white
    lace cuff cleanly ON TOP of the rotating gloved wrist -> zero seam, zero horizontal cut!
    """
    if abs(angle_deg) < 0.05:
        return canvas
    H, W = h0.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    r0 = h0[:, :, 0].astype(np.int32)
    g0 = h0[:, :, 1].astype(np.int32)
    b0 = h0[:, :, 2].astype(np.int32)

    # White ruffled lace wrist cuff below the dark gloved wrist (y >= 142, bright lavender-white)
    is_lace_cuff = (yy >= 141) & (xx >= 186) & (xx <= 226) & (h0[:, :, 3] > 20) & (
        ((r0 > 155) & (g0 > 140) & (b0 > 165)) | (yy >= 150)
    )
    # Raised hand & fingers strictly to the right of the cream bunny-ear ribbon (x >= 189)
    # Allow index fingertip at (189..190, 122..127) where it's warm peach skin (r > 180 and r - b > 20)
    is_peach_tip = (xx >= 188) & (xx <= 191) & (yy >= 121) & (yy <= 128) & (r0 > 170) & ((r0 - b0) > 12)
    hand_mask = (
        ((xx >= 190) & (xx <= 216) & (yy >= 106) & (yy <= 149) & (h0[:, :, 3] > 20) & (~is_lace_cuff))
        | is_peach_tip
    )
    # Exclude lower-left bunny-ear edge if any stray pale pixel touches x=190 at y=128..139
    hand_mask &= ~((xx <= 191) & (yy >= 128) & (yy <= 139) & (g0 > 165))

    out = canvas.copy()
    out[hand_mask] = 0

    # Extend dark gloved wrist 5px downward underneath the white lace cuff so rotation never exposes a gap
    ext_h0 = h0.copy()
    ext_m = hand_mask.copy()
    for x in range(195, 211):
        ys = np.where(hand_mask[138:150, x])[0]
        if len(ys) > 0:
            y_bot = 138 + int(ys[-1])
            for y_ext in range(y_bot + 1, min(155, y_bot + 6)):
                ext_h0[y_ext, x] = h0[y_bot, x]
                ext_m[y_ext, x] = True

    px, py = pivot
    ang = math.radians(angle_deg)
    ca, sa = math.cos(-ang), math.sin(-ang)

    x0, x1 = 178, 232
    y0, y1 = 98, 156
    gy, gx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    dx = gx - px
    dy = gy - py
    sx = px + dx * ca - dy * sa
    sy = py + dx * sa + dy * ca

    sx0 = np.floor(sx).astype(np.int32)
    sy0 = np.floor(sy).astype(np.int32)
    fx = sx - sx0
    fy = sy - sy0
    valid = (sx0 >= 0) & (sx0 < W - 1) & (sy0 >= 0) & (sy0 < H - 1)
    sx0c = np.clip(sx0, 0, W - 2)
    sy0c = np.clip(sy0, 0, H - 2)

    m_f = ext_m.astype(np.float32)
    m00 = m_f[sy0c, sx0c]
    m10 = m_f[sy0c, sx0c + 1]
    m01 = m_f[sy0c + 1, sx0c]
    m11 = m_f[sy0c + 1, sx0c + 1]
    ms = (m00 * (1 - fx) * (1 - fy) + m10 * fx * (1 - fy) + m01 * (1 - fx) * fy + m11 * fx * fy) * valid

    h_f = ext_h0[:, :, :3].astype(np.float32)
    rgb_bi = np.zeros((y1 - y0, x1 - x0, 3), dtype=np.float32)
    for c in range(3):
        v00 = h_f[sy0c, sx0c, c] * m00
        v10 = h_f[sy0c, sx0c + 1, c] * m10
        v01 = h_f[sy0c + 1, sx0c, c] * m01
        v11 = h_f[sy0c + 1, sx0c + 1, c] * m11
        num = v00 * (1 - fx) * (1 - fy) + v10 * fx * (1 - fy) + v01 * (1 - fx) * fy + v11 * fx * fy
        rgb_bi[:, :, c] = np.where(ms > 1e-4, num / np.maximum(ms, 1e-4), 0.0)

    a_smooth = np.clip((ms - 0.14) / 0.76, 0.0, 1.0)
    a_smooth = a_smooth * a_smooth * (3.0 - 2.0 * a_smooth)
    # Keep the ruffled white lace cuff strictly ON TOP of the rotating wrist!
    a_smooth[is_lace_cuff[y0:y1, x0:x1]] = 0.0

    dst = out[y0:y1, x0:x1].astype(np.float32)
    dst_a = dst[:, :, 3] / 255.0
    out_a = a_smooth + dst_a * (1.0 - a_smooth)
    nz = out_a > 1e-4
    comp_rgb = dst[:, :, :3].copy()
    for c in range(3):
        comp_rgb[:, :, c] = np.where(
            nz,
            (rgb_bi[:, :, c] * a_smooth + dst[:, :, c] * dst_a * (1.0 - a_smooth)) / np.maximum(out_a, 1e-4),
            0.0,
        )
    out[y0:y1, x0:x1, :3] = np.clip(np.round(comp_rgb), 0, 255).astype(np.uint8)
    out[y0:y1, x0:x1, 3] = np.clip(np.round(out_a * 255.0), 0, 255).astype(np.uint8)
    return out


def draw_marionette_thread(img: np.ndarray, x0: float, y0: float, x1: float, y1: float, col: tuple, hi: tuple, alpha: float, bead_t: float = -1.0) -> None:
    if alpha <= 0.02:
        return
    steps = max(20, int(math.hypot(x1 - x0, y1 - y0) * 1.4))
    for s in range(steps + 1):
        t = s / float(steps)
        # Fade gently at top sky entry, crisp near fingertips
        fade = min(1.0, t * 2.4) * (1.0 - max(0.0, (t - 0.92) / 0.08) * 0.35)
        px = int(round(x0 + (x1 - x0) * t))
        py = int(round(y0 + (y1 - y0) * t))
        blend_px(img, px, py, hi if abs(t - bead_t) < 0.08 else col, alpha * fade * (0.95 if abs(t - bead_t) < 0.08 else 0.62))
    if 0.05 < bead_t < 0.95:
        bx = int(round(x0 + (x1 - x0) * bead_t))
        by = int(round(y0 + (y1 - y0) * bead_t))
        draw_sparkle(img, bx, by, 2, (255, 255, 255), hi, alpha * 0.95)


def build_collab() -> None:
    skin_dir = MUTSUMI_DIR / "collab"
    bak_dir = SCRATCH_DIR / "mutsumi_collab_orig"
    desk_dir = Path("/home/xuda/Desktop/若叶睦-联动")

    h0 = load_rgba(bak_dir / "half.png")
    hb1_orig = load_rgba(bak_dir / "half_blink_1.png")
    hb2_orig = load_rgba(bak_dir / "half_blink_2.png")

    eye_m = make_eye_mask_256([(121.0, 91.0, 11.5, 7.5), (144.5, 86.0, 12.0, 7.8)], ang_deg=-11.0, y_clamp=(76, 100), x_clamp=(108, 159))
    hb1 = composite_eyes(h0, hb1_orig, eye_m)
    hb2 = composite_eyes(h0, hb2_orig, eye_m)

    # Left flowing hair + bunny-ear ribbon breeze mask (strictly locking purple gothic gown & bodice!)
    H, W = 256, 256
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    # Left boundary hugging the purple ruffled sleeve/dress silhouette:
    # y=96..132: x=96; y=132..216: slopes cleanly to x=62
    left_body_x = np.where(
        yy <= 130.0,
        96.0,
        96.0 - (yy - 130.0) * 0.42,
    )
    lock_L = (xx >= left_body_x) | (yy < 96.0) | (yy > 224.0)
    w_L = np.clip((left_body_x - 2.0 - xx) / 22.0, 0.0, 1.0) * np.clip((yy - 96.0) / 18.0, 0.0, 1.0) * np.clip((224.0 - yy) / 16.0, 0.0, 1.0)
    w_L = w_L * w_L * (3.0 - 2.0 * w_L)
    w_L[lock_L] = 0.0

    VIOLET = (180, 122, 255)
    VIOLET_HI = (238, 220, 255)
    MINT_C = (107, 229, 194)
    MINT_HI = (228, 255, 246)
    GOLD_HI = (255, 246, 214)

    # Larger amplitude 12-keyframe "Somniloquium · Twin-Moon Puppeteer"
    # Raised hand gestures gracefully: +6° slight draw -> -12° expressive lift/beckon -> settle to 0°!
    # (eye_st, hand_ang, hair_amp, hair_ph, thread_a, bead_t, arc_r, arc_a, sheen_p, sheen_i, motes_t)
    kfs = [
        (0,  +2.8, 0.14, 0.25, 0.12, 0.15,  0.0, 0.00, 0.05, 0.18, 0.00),
        (1,  +5.8, 0.44, 0.72, 0.42, 0.30, 18.0, 0.42, 0.22, 0.45, 0.08),
        (2,  -1.5, 0.85, 1.28, 0.82, 0.48, 32.0, 0.78, 0.45, 0.76, 0.18),
        (2,  -9.5, 1.24, 1.90, 1.00, 0.65, 48.0, 0.92, 0.68, 0.88, 0.30),
        (2, -13.2, 1.44, 2.55, 0.96, 0.80, 62.0, 0.80, 0.90, 0.78, 0.42),
        (2, -11.5, 1.40, 3.20, 0.82, 0.92, 75.0, 0.58, 1.10, 0.60, 0.54),
        (2,  -8.2, 1.18, 3.80, 0.60, 0.55, 86.0, 0.34, 1.28, 0.38, 0.66),
        (1,  -5.0, 0.82, 4.32, 0.36, 0.72,  0.0, 0.00, 1.42, 0.18, 0.78),
        (1,  -2.6, 0.48, 4.78, 0.18, 0.85,  0.0, 0.00, 1.55, 0.06, 0.88),
        (0,  -1.0, 0.20, 5.15, 0.06, 0.95,  0.0, 0.00, 1.65, 0.00, 0.96),
        (0,  -0.3, 0.06, 5.42, 0.00, 0.00,  0.0, 0.00, 1.75, 0.00, -1.0),
        (0,   0.0, 0.00, 5.60, 0.00, 0.00,  0.0, 0.00, 1.85, 0.00, -1.0),
    ]

    # Single continuous full-figure moonlit sheen strictly on gothic purple bonnet/dress/choker & teal ribbon
    # (naturally excludes peach face skin & pale mint hair with ZERO top/bottom box cutoff!)
    is_purple_or_lace = lambda r, g, b: (b > g + 8 and r < 195 and g < 165) or (g > r + 14 and b > 105 and r < 140)

    half_acts = []
    for idx, (eye_st, h_ang, h_amp, h_ph, th_a, bead_t, arc_r, arc_a, sh_p, sh_i, mt) in enumerate(kfs):
        frm = h0.copy() if eye_st == 0 else (hb1.copy() if eye_st == 1 else hb2.copy())

        # 1. Generous dream-breeze wave on left hair & bunny ribbon (max ~3.4px!)
        frm = apply_smooth_hair_warp(frm, h0, w_L, lock_L, h_amp * 1.15, h_ph, side_sign=-1.0, roi=(6, 94, 100, 226), wave_freq=0.028)

        # 2. Single continuous silky Gaussian moonlit sheen sweeping smoothly across full bonnet & gown
        add_diagonal_sheen(frm, h0, (24, 4, 224, 252), sh_p * 0.90, 0.26, VIOLET_HI, VIOLET, sh_i * 0.28, pred=is_purple_or_lace)

        # 3. Expressive raised gloved hand puppeteer gesture!
        frm = render_collab_raised_hand(frm, h0, h_ang)

        # Compute animated fingertip anchor points for marionette silk threads!
        rad = math.radians(h_ang)
        ca, sa = math.cos(rad), math.sin(rad)
        px_p, py_p = 204.0, 146.0
        def rot_pt(x, y):
            dx, dy = x - px_p, y - py_p
            return px_p + dx * ca - dy * sa, py_p + dx * sa + dy * ca

        tip1 = rot_pt(192.0, 110.0)
        tip2 = rot_pt(199.0, 118.0)
        tip3 = rot_pt(205.0, 126.0)

        # 4. Luminous Arknights Dollkeeper puppet threads glinting from above to her raised fingertips
        if th_a > 0.02:
            draw_marionette_thread(frm, tip1[0] - 10, 12, tip1[0], tip1[1], VIOLET, VIOLET_HI, th_a * 0.88, bead_t)
            draw_marionette_thread(frm, tip2[0] + 6,   8, tip2[0], tip2[1], MINT_C, MINT_HI,   th_a * 0.84, max(0.0, bead_t - 0.14))
            draw_marionette_thread(frm, tip3[0] + 18, 18, tip3[0], tip3[1], VIOLET, VIOLET_HI, th_a * 0.72, max(0.0, bead_t - 0.28))
            # Delicate moonlit spark right at her raised fingertips
            draw_sparkle(frm, int(round(tip1[0])), int(round(tip1[1])), 4 if th_a > 0.7 else 2, (255, 255, 255), MINT_C, th_a * 0.95)

        # 5. Twin-Moon expanding lavender & mint dreamlight halo arcs around raised hand & bonnet
        if arc_a > 0.01:
            draw_arc(frm, tip1[0], tip1[1] + 6.0, arc_r * 0.70, -145.0, -25.0, VIOLET, VIOLET_HI, arc_a * 0.82, 1.3)
            draw_arc(frm, tip1[0], tip1[1] + 6.0, arc_r * 0.54, 15.0, 105.0, MINT_C, MINT_HI, arc_a * 0.74, 1.15)
            draw_arc(frm, 126.0, 60.0, arc_r * 0.82, -160.0, -95.0, VIOLET, VIOLET_HI, arc_a * 0.52, 1.1)

        # 6. Floating Twin-Moon dreamlight motes rising softly
        if mt >= 0.0:
            motes = [
                (38,  104, -10, -48, 0.00, MINT_C, 3),
                (224, 96,  +12, -46, 0.08, VIOLET, 4),
                (58,  56,  -8,  -34, 0.16, VIOLET, 2),
                (234, 154, +6,  -50, 0.22, MINT_C, 3),
                (26,  166, -6,  -42, 0.12, GOLD_HI, 2),
            ]
            for mx, my, vx, vy, dl, col, rmax in motes:
                lt = (mt - dl) / max(0.05, 1.0 - dl)
                if 0.0 < lt < 1.0:
                    ma = math.sin(lt * math.pi)
                    sx = int(round(mx + vx * lt + math.sin(lt * 4.5 + mx) * 3.5))
                    sy = int(round(my + vy * lt))
                    draw_sparkle(frm, sx, sy, max(1, int(round(rmax * ma))), (255, 255, 255), col, ma * 0.92)

        half_acts.append(frm)

    save_rgba(skin_dir / "half_blink_1.png", hb1)
    save_rgba(skin_dir / "half_blink_2.png", hb2)
    for i, f in enumerate(half_acts):
        save_rgba(skin_dir / f"half_act_{i}.png", f)

    # --- Redesigned 64x64 Close-Up Avatars for Collab (Desktop 1254x1254) ---
    neu_raw = np.array(Image.open(desk_dir / "avatar_neutral.png").convert("RGB"))
    b1_raw = np.array(Image.open(desk_dir / "avatar_blink_1.png").convert("RGB"))
    b2_raw = np.array(Image.open(desk_dir / "avatar_blink.png").convert("RGB"))
    conf_raw = np.array(Image.open(desk_dir / "avatar_confident.png").convert("RGB"))
    sw_raw = np.array(Image.open(desk_dir / "avatar_sweat.png").convert("RGB"))

    # Tight close-up matching School/Stage/Sakiko/Mio/Roxy face proportions!
    # Measured directly on 100px grid of Desktop/若叶睦-联动/avatar_neutral.png:
    #   Left eye=(540, 560), Right eye=(740, 520), Chin=(665, 765)
    #   Crop 840x840 at (205, 95, 1045, 935) -> eyes sit cleanly at (335, 465) & (535, 425) (~y=34/64)
    #   And Desktop/avatar_blink_1/blink have eyes at (540, 610) & (730, 570), chin (665, 810) -> exact dy=+48px shift!
    cx0, cy0, cx1, cy1 = (205, 95, 1045, 935)
    csize = cy1 - cy0

    neu_clean = clean_and_tame_rim(neu_raw, crown_y_frac=0.60, rim_band_px=34)
    neu_crop = neu_clean[cy0:cy1, cx0:cx1]
    av_neu = downsample_closeup_64(neu_crop)

    # Shift Desktop blink_1 & blink UP by -48px (and clean slight +4px x fine match) to lock exact eye coordinates!
    def shift_img_rgb(src_rgb: np.ndarray, dx: int, dy: int) -> np.ndarray:
        H, W = src_rgb.shape[:2]
        out = Image.new("RGB", (W, H), tuple(BG_RGB.astype(int)))
        out.paste(Image.fromarray(src_rgb), (dx, dy))
        return np.array(out, dtype=np.uint8)

    b1_al = shift_img_rgb(b1_raw, +4, -48)
    b2_al = shift_img_rgb(b2_raw, +4, -48)

    av_eye_m = make_hi_eye_mask(csize, [(335.0, 465.0, 96.0, 64.0), (535.0, 425.0, 96.0, 64.0)], ang_deg=-11.0)[:, :, None]

    b1_crop = np.clip(np.round(neu_crop.astype(np.float32) * (1.0 - av_eye_m) + b1_al[cy0:cy1, cx0:cx1].astype(np.float32) * av_eye_m), 0, 255).astype(np.uint8)
    b2_crop = np.clip(np.round(neu_crop.astype(np.float32) * (1.0 - av_eye_m) + b2_al[cy0:cy1, cx0:cx1].astype(np.float32) * av_eye_m), 0, 255).astype(np.uint8)

    av_b1 = av_neu.copy()
    av_b1[26:44, 15:52, :3] = downsample_closeup_64(b1_crop)[26:44, 15:52, :3]
    av_b2 = av_neu.copy()
    av_b2[26:44, 15:52, :3] = downsample_closeup_64(b2_crop)[26:44, 15:52, :3]

    # Confident & Sweat in Desktop/若叶睦-联动 also sit ~48px lower -> shift cleanly to match neutral's face!
    conf_clean = clean_and_tame_rim(conf_raw, crown_y_frac=0.60, rim_band_px=34)
    conf_al = shift_img_rgb(conf_clean, +2, -48)
    av_conf = downsample_closeup_64(conf_al[cy0:cy1, cx0:cx1])

    sw_clean = clean_and_tame_rim(sw_raw, crown_y_frac=0.60, rim_band_px=34)
    sw_al = shift_img_rgb(sw_clean, +4, -48)
    av_sw = downsample_closeup_64(sw_al[cy0:cy1, cx0:cx1])

    av_conf2 = av_conf.copy()
    draw_star_opaque(av_conf2, 8, 12, 4, (255, 255, 255), VIOLET, 0.95)
    draw_star_opaque(av_conf2, 56, 14, 3, MINT_HI, MINT_C, 0.90)

    av_sw2 = av_sw.copy()
    blend_px_opaque(av_sw2, 55, 17, (255, 255, 255), 0.95)
    blend_px_opaque(av_sw2, 54, 18, (120, 215, 255), 0.95)
    blend_px_opaque(av_sw2, 53, 28, (100, 200, 255), 0.92)
    blend_px_opaque(av_sw2, 53, 29, (205, 242, 255), 0.92)

    # 8-keyframe pixel-locked Collab HUD avatar action (serene dream close + twin-moon violet/mint sparkles + thread glint)
    av_acts = []
    av_spec = [
        (av_neu, 1, 0.28, 0.00),
        (av_b1,  2, 0.62, 0.35),
        (av_b2,  4, 0.95, 0.85),
        (av_b2,  5, 1.00, 1.00),
        (av_b2,  4, 0.88, 0.82),
        (av_b1,  2, 0.52, 0.45),
        (av_neu, 1, 0.22, 0.16),
        (av_neu, 0, 0.00, 0.00),
    ]
    for base_av, sp_r, sp_a, ta in av_spec:
        af = base_av.copy()
        if ta > 0.02:
            # Subtle twin vertical puppet-silk glints on top corners
            for y in range(2, 22):
                f = (1.0 - (y - 2) / 20.0) * ta * 0.55
                blend_px_opaque(af, 7, y, VIOLET_HI, f)
                blend_px_opaque(af, 57, y, MINT_HI, f * 0.85)
        if sp_r >= 1 and sp_a > 0.02:
            draw_star_opaque(af, 7, 14, sp_r, (255, 255, 255), VIOLET, sp_a * 0.95)
            if sp_r >= 3:
                draw_star_opaque(af, 57, 16, max(2, sp_r - 1), MINT_HI, MINT_C, sp_a * 0.90)
        av_acts.append(af)

    save_rgba(skin_dir / "avatar_neutral.png", av_neu)
    save_rgba(skin_dir / "avatar_blink_1.png", av_b1)
    save_rgba(skin_dir / "avatar_blink.png", av_b2)
    save_rgba(skin_dir / "avatar_confident.png", av_conf)
    save_rgba(skin_dir / "avatar_confident_2.png", av_conf2)
    save_rgba(skin_dir / "avatar_sweat.png", av_sw)
    save_rgba(skin_dir / "avatar_sweat_2.png", av_sw2)
    for i, f in enumerate(av_acts):
        save_rgba(skin_dir / f"avatar_act_{i}.png", f)

    print(f"[COLLAB] half_blink_1 lower_body={(np.abs(hb1.astype(float)-h0.astype(float)).mean(2)[105:,:]>5).mean()*100:.3f}%, "
          f"half_blink_2 lower_body={(np.abs(hb2.astype(float)-h0.astype(float)).mean(2)[105:,:]>5).mean()*100:.3f}%, "
          f"av_blink_1 top_hair={(np.abs(av_b1.astype(float)-av_neu.astype(float)).mean(2)[:26,:]>5).mean()*100:.2f}%")
    save_skin_qc("collab", h0, hb1, hb2, half_acts, av_neu, av_b1, av_b2, av_acts, av_conf, av_sw)


def save_skin_qc(skin: str, h0, hb1, hb2, half_acts, av_neu, av_b1, av_b2, av_acts, av_conf, av_sw) -> None:
    bg_col = np.array([24, 30, 44], dtype=np.float32)
    w, h = 256, 256
    sheet = Image.new("RGB", (6 * w, 2 * (h + 24)), (20, 24, 34))
    draw = ImageDraw.Draw(sheet)
    for i, frm in enumerate(half_acts):
        r, c = divmod(i, 6)
        arr = frm.astype(np.float32)
        a = arr[:, :, 3:4] / 255.0
        comp = (arr[:, :, :3] * a + bg_col * (1.0 - a)).astype(np.uint8)
        sheet.paste(Image.fromarray(comp), (c * w, r * (h + 24) + 20))
        draw.text((c * w + 6, r * (h + 24) + 4), f"{skin}/half_act_{i}", fill=(225, 240, 235))
    sheet.save(SCRATCH_DIR / f"mutsumi_{skin}_act12_qc.png")

    # Avatar comparison row right next to Sakiko, Mio, Roxy, Mutsumi-School
    refs = [
        ("sakiko", CHAR_DIR / "sakiko/uniform/avatar_neutral.png"),
        ("roxy", CHAR_DIR / "roxy/avatar_neutral.png"),
        ("school", MUTSUMI_DIR / "school/avatar_neutral.png"),
    ]
    items = [(lbl, load_rgba(p)) for lbl, p in refs] + [
        (f"{skin} NEW", av_neu),
        ("blink_1", av_b1),
        ("blink", av_b2),
        ("act_3", av_acts[3]),
        ("confident", av_conf),
        ("sweat", av_sw),
    ]
    asheet = Image.new("RGB", (len(items) * 136, 136 + 68 + 24), (16, 24, 43))
    adraw = ImageDraw.Draw(asheet)
    for i, (lbl, arr) in enumerate(items):
        im = Image.fromarray(arr, mode="RGBA")
        ox = i * 136 + 4
        asheet.paste(im.resize((128, 128), Image.NEAREST), (ox, 22))
        adraw.rectangle([ox, 22, ox + 127, 149], outline=(80, 120, 145))
        asheet.paste(im.resize((52, 52), Image.NEAREST), (ox + 38, 160))
        adraw.rectangle([ox + 38, 160, ox + 89, 211], outline=(95, 165, 130))
        adraw.text((ox + 2, 4), lbl, fill=(225, 245, 240))
    asheet.save(SCRATCH_DIR / f"mutsumi_{skin}_avatars_qc.png")


if __name__ == "__main__":
    build_stage()
    build_collab()
