#!/usr/bin/env python3
"""
Pixel-locked, smooth multi-keyframe Hi-Bit animation builder for Mutsumi Wakaba (School).

Fixes two root-cause issues in the original AI-generated frames:
  1. Blink jitter: Original half_blink_1/2 re-rendered the entire uniform/body/guitar
     (19-22% lower-body pixel drift), and avatar_blink shifted the whole head by (+1, -3)px
     and zoomed out ~10%.
     -> Fix: Keep half.png & avatar_neutral.png 100% bit-locked; composite ONLY the artist-drawn
        half-closed/closed eyelids inside a tight feathered eye mask (0.000% body jitter!).
  2. Special action style/pose mismatch: Original half_act_0..4 switched to soft anime
     illustration style with a ~60% body/guitar teleport, and avatar_act_1..2 had out-of-character
     purple lightning & shouting.
     -> Fix: Build a unified Hi-Bit pixel-art 12-keyframe "Quiet 7-String Chord Strum" action
        directly from half.png (frame 0 -> 11 returning seamlessly to half.png):
          - Segmented right strumming hand + pick pivoting cleanly over cleanly inpainted guitar/pickguard
          - Subtle guitar string vibration + diagonal maple fretboard/headstock sheen
          - Gentle travelling acoustic breeze wave strictly on free-hanging left hair strands
          - Serene slow eye close & open using pixel-locked artist eyelids
          - Crisp Hi-Bit pixel soundwave arcs, floating eighth-notes, and sparkles
        And matching 8-keyframe pixel-locked HUD avatar action derived onto avatar_neutral.png.
"""

from collections import deque
from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SCHOOL_DIR = ROOT / "assets" / "characters" / "mutsumi" / "school"
SCRATCH_DIR = Path("/home/xuda/.gemini/antigravity/brain/0ee73cfe-5da5-4193-b0db-54a710ce1ab8/scratch")
ORIG_DIR = SCRATCH_DIR / "mutsumi_school_orig"


def load_rgba(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGBA"), dtype=np.uint8)


def save_rgba(path: Path, arr: np.ndarray) -> None:
    Image.fromarray(arr, mode="RGBA").save(path, format="PNG", optimize=True)


# ---------------------------------------------------------------------------
# 1. Pixel-locked Eye Compositing (Half-Body & Avatar)
# ---------------------------------------------------------------------------

def build_eye_mask(h0: np.ndarray) -> np.ndarray:
    """Tight smoothstep elliptical mask strictly over Mutsumi's two eyes in 256x256 space."""
    H, W = h0.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    m = np.zeros((H, W), dtype=np.float32)
    # Slightly generous upward reach to cleanly erase open upper lashes while keeping bangs intact
    for (cx, cy, rx, ry) in [(108.5, 68.0, 11.0, 7.6), (138.5, 64.0, 11.6, 7.8)]:
        ang = math.radians(-8.0)
        dx = xx - cx
        dy = yy - cy
        u = dx * math.cos(ang) + dy * math.sin(ang)
        v = -dx * math.sin(ang) + dy * math.cos(ang)
        d = np.sqrt((u / rx) ** 2 + (v / ry) ** 2)
        e = np.clip((1.08 - d) / 0.28, 0.0, 1.0)
        e = e * e * (3.0 - 2.0 * e)
        m = np.maximum(m, e)
    # Never alter hair pixels above the brow line (y < 56) or ear/jaw outline
    m[yy < 55] = 0.0
    m[yy > 78] = 0.0
    m[xx < 96] = 0.0
    m[xx > 151] = 0.0
    return m


def composite_eyes(base_rgba: np.ndarray, eye_src_rgba: np.ndarray, eye_mask: np.ndarray) -> np.ndarray:
    out = base_rgba.astype(np.float32).copy()
    m3 = eye_mask[:, :, None]
    out[:, :, :3] = out[:, :, :3] * (1.0 - m3) + eye_src_rgba[:, :, :3].astype(np.float32) * m3
    out[:, :, 3] = base_rgba[:, :, 3].astype(np.float32)  # 100% locked alpha
    return np.clip(np.round(out), 0, 255).astype(np.uint8)


def project_half_delta_to_avatar(
    av_base: np.ndarray,
    half_base: np.ndarray,
    half_frame: np.ndarray,
    crop_box: tuple = (57, 4, 192, 139),
) -> np.ndarray:
    """Premultiplied area-box delta compositing onto pixel-locked 64x64 avatar_neutral.png."""
    bx0, by0, bx1, by1 = crop_box
    hb_c = half_base[by0:by1, bx0:bx1, :3].astype(np.float32)
    hf_c = half_frame[by0:by1, bx0:bx1, :3].astype(np.float32)
    diff = np.abs(hf_c - hb_c).max(axis=2)
    m = np.clip((diff - 2.0) / 8.0, 0.0, 1.0)

    m64 = np.array(Image.fromarray((m * 255).astype(np.uint8)).resize((64, 64), Image.BOX), dtype=np.float32) / 255.0
    fg64 = np.zeros((64, 64, 3), dtype=np.float32)
    for c in range(3):
        pm = np.clip(hf_c[:, :, c] * m, 0, 255).astype(np.uint8)
        fg64[:, :, c] = np.array(Image.fromarray(pm).resize((64, 64), Image.BOX), dtype=np.float32)

    out = av_base.astype(np.float32).copy()
    nz = m64 > 0.02
    for c in range(3):
        fg_u = np.zeros((64, 64), dtype=np.float32)
        fg_u[nz] = np.clip(fg64[:, :, c][nz] / np.maximum(m64[nz], 1e-4), 0, 255)
        out[:, :, c] = out[:, :, c] * (1.0 - m64) + fg_u * m64
    out[:, :, 3] = av_base[:, :, 3].astype(np.float32)
    return np.clip(np.round(out), 0, 255).astype(np.uint8)


# ---------------------------------------------------------------------------
# 2. Right Hand + Pick Segmentation & Clean Background Inpaint
# ---------------------------------------------------------------------------

def segment_right_hand(h0: np.ndarray) -> np.ndarray:
    H, W = h0.shape[:2]
    r = h0[:, :, 0].astype(np.int32)
    g = h0[:, :, 1].astype(np.int32)
    b = h0[:, :, 2].astype(np.int32)
    a = h0[:, :, 3]
    yy, xx = np.mgrid[0:H, 0:W]

    in_roi = (xx >= 46) & (xx <= 75) & (yy >= 199) & (yy <= 233) & (a > 128)
    is_pink = (r > 125) & ((r - g) > 58) & (g < 105)
    cmax = np.maximum(np.maximum(r, g), b)
    cmin = np.minimum(np.minimum(r, g), b)
    is_pickguard = (r > 145) & (g > 145) & (b > 138) & ((cmax - cmin) < 34) & (xx >= 70)
    is_sleeve = ((b > r + 18) & (r < 140)) | ((yy <= 199) & (r > 170) & (g > 170) & (b > 180))
    is_pickup = (xx >= 60) & (yy >= 229) & (r < 95) & (g < 95) & (b < 115)

    is_skin = in_roi & (r > 165) & (g > 105) & (b > 95) & ((r - b) > 12) & ((r - g) < 80) & (~is_pickguard) & (~is_pink) & (~is_sleeve)
    cand = in_roi & (~is_pink) & (~is_pickguard) & (~is_sleeve) & (~is_pickup)

    dist = np.full((H, W), 99, dtype=np.int32)
    q = deque()
    for y, x in zip(*np.where(is_skin)):
        dist[y, x] = 0
        q.append((y, x))
    while q:
        cy, cx = q.popleft()
        if dist[cy, cx] >= 2:
            continue
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < H and 0 <= nx < W and dist[ny, nx] > dist[cy, cx] + 1 and cand[ny, nx]:
                if ny <= 199:
                    continue
                if ny >= 228 and nx >= 67 and r[ny, nx] < 110 and g[ny, nx] < 110:
                    continue
                if nx >= 72 and ny <= 219:
                    continue
                dist[ny, nx] = dist[cy, cx] + 1
                q.append((ny, nx))

    mask = dist <= 2
    # Include the guitar pick cleanly
    pick_box = (xx >= 65) & (xx <= 72) & (yy >= 218) & (yy <= 226) & (~is_pickguard) & (~is_pink)
    mask |= pick_box
    # Include wrist shadow right under cuff (y=199..201, x=49..60) so pivot stays seamless
    wrist_top = (xx >= 49) & (xx <= 60) & (yy >= 199) & (yy <= 202) & (~is_sleeve) & (~is_pink)
    mask |= wrist_top
    return mask


def inpaint_behind_hand(h0: np.ndarray, hand_mask: np.ndarray) -> np.ndarray:
    """
    Reconstruct the narrow occluded strip of pink guitar body & pearl pickguard behind the right hand.
    Uses iterative harmonic diffusion seeded from the non-hand guitar/pickguard boundary pixels
    (excluding blue sleeve cuff pixels so blue never bleeds down onto the pink guitar!).
    """
    H, W = h0.shape[:2]
    r = h0[:, :, 0].astype(np.int32)
    g = h0[:, :, 1].astype(np.int32)
    b = h0[:, :, 2].astype(np.int32)
    yy, xx = np.mgrid[0:H, 0:W]

    # Slightly dilate hand_mask by 2px for clean boundary color sampling (no peach/outline halo leaking into pink/pickguard!)
    erode_src = hand_mask.copy()
    for _ in range(2):
        step = erode_src.copy()
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            step |= np.roll(np.roll(erode_src, dy, axis=0), dx, axis=1)
        erode_src = step
    # Never erase sleeve cuff or black pickups outside hand
    is_sleeve = ((b > r + 16) & (r < 145)) | (yy <= 200)
    is_pickup = (xx >= 58) & (yy >= 229) & (r < 95) & (g < 95) & (b < 115)
    fill_mask = erode_src & (~is_sleeve) & (~is_pickup)

    bg = h0.astype(np.float32).copy()
    # Initialize fill pixels by nearest valid (non-fill, non-sleeve, non-pickup, opaque) neighbor
    valid = (~fill_mask) & (~is_sleeve) & (~is_pickup) & (h0[:, :, 3] > 200) & (yy >= 198) & (yy <= 246) & (xx >= 36) & (xx <= 90)
    vy, vx = np.where(valid)
    fy, fx = np.where(fill_mask)
    for y, x in zip(fy, fx):
        d2 = (vy - y) ** 2 + (vx - x) ** 2
        idx = int(np.argmin(d2))
        bg[y, x, :3] = h0[vy[idx], vx[idx], :3]
        bg[y, x, 3] = 255.0

    # Smooth harmonic diffusion inside fill_mask so pink body and pearl pickguard transition naturally
    for _ in range(42):
        nb = (
            np.roll(bg[:, :, :3], 1, axis=0)
            + np.roll(bg[:, :, :3], -1, axis=0)
            + np.roll(bg[:, :, :3], 1, axis=1)
            + np.roll(bg[:, :, :3], -1, axis=1)
        ) * 0.25
        bg[fill_mask, :3] = nb[fill_mask]
    return np.clip(np.round(bg), 0, 255).astype(np.uint8)


def render_rotated_hand(
    canvas: np.ndarray,
    bg_clean: np.ndarray,
    h0: np.ndarray,
    hand_mask: np.ndarray,
    angle_deg: float,
    tx: float = 0.0,
    ty: float = 0.0,
    pivot: tuple = (54.5, 198.5),
) -> np.ndarray:
    """
    Smoothly rotate ONLY the right hand + pick around the interior sleeve-cuff wrist pivot.
    Extends wrist pixels 4px upward beneath the sailor cuff so zero seam ever opens at the wrist,
    then re-locks the sailor cuff pixels strictly on top!
    """
    if abs(angle_deg) < 0.05 and abs(tx) < 0.05 and abs(ty) < 0.05:
        return canvas

    out = canvas.copy()
    H, W = h0.shape[:2]
    yy_all, xx_all = np.mgrid[0:H, 0:W]

    # Build extended hand source & mask with 4px wrist extension tucked under the sleeve cuff
    ext_h0 = h0.copy()
    ext_mask = hand_mask.copy()
    for x in range(48, 63):
        ys = np.where(hand_mask[199:208, x])[0]
        if len(ys) > 0:
            y_top = 199 + int(ys[0])
            for y_ext in range(max(194, y_top - 5), y_top):
                ext_h0[y_ext, x] = h0[y_top, x]
                ext_mask[y_ext, x] = True

    # Replace original hand footprint (plus 1px halo outside pickups/cuff) with clean inpainted guitar/pickguard
    r0 = h0[:, :, 0].astype(np.int32)
    g0 = h0[:, :, 1].astype(np.int32)
    b0 = h0[:, :, 2].astype(np.int32)
    cuff_overlay = (yy_all <= 202) & (xx_all >= 38) & (xx_all <= 66) & (
        ((b0 > r0 + 10) & (r0 < 155)) | ((r0 > 165) & (g0 > 165) & (b0 > 175)) | ((r0 < 70) & (g0 < 75) & (b0 < 115))
    )
    is_pickup = (xx_all >= 58) & (yy_all >= 229) & (r0 < 95) & (g0 < 95) & (b0 < 115)
    erase_mask = hand_mask.copy()
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        erase_mask |= np.roll(np.roll(hand_mask, dy, axis=0), dx, axis=1)
    erase_mask &= (~cuff_overlay) & (~is_pickup)
    out[erase_mask] = bg_clean[erase_mask]

    px, py = pivot
    ang = math.radians(angle_deg)
    ca, sa = math.cos(-ang), math.sin(-ang)

    x0, x1 = 40, 88
    y0, y1 = 194, 244
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)

    dx = xx - tx - px
    dy = yy - ty - py
    sx = px + dx * ca - dy * sa
    sy = py + dx * sa + dy * ca

    sx0 = np.floor(sx).astype(np.int32)
    sy0 = np.floor(sy).astype(np.int32)
    fx = sx - sx0
    fy = sy - sy0

    valid = (sx0 >= 0) & (sx0 < W - 1) & (sy0 >= 0) & (sy0 < H - 1)
    sx0c = np.clip(sx0, 0, W - 2)
    sy0c = np.clip(sy0, 0, H - 2)

    m_f = ext_mask.astype(np.float32)
    m00 = m_f[sy0c, sx0c]
    m10 = m_f[sy0c, sx0c + 1]
    m01 = m_f[sy0c + 1, sx0c]
    m11 = m_f[sy0c + 1, sx0c + 1]
    ms = (
        m00 * (1 - fx) * (1 - fy)
        + m10 * fx * (1 - fy)
        + m01 * (1 - fx) * fy
        + m11 * fx * fy
    ) * valid

    sxi = np.clip(np.round(sx).astype(np.int32), 0, W - 1)
    syi = np.clip(np.round(sy).astype(np.int32), 0, H - 1)

    h_f = ext_h0[:, :, :3].astype(np.float32)
    rgb_bi = np.zeros((y1 - y0, x1 - x0, 3), dtype=np.float32)
    for c in range(3):
        v00 = h_f[sy0c, sx0c, c] * m00
        v10 = h_f[sy0c, sx0c + 1, c] * m10
        v01 = h_f[sy0c + 1, sx0c, c] * m01
        v11 = h_f[sy0c + 1, sx0c + 1, c] * m11
        num = v00 * (1 - fx) * (1 - fy) + v10 * fx * (1 - fy) + v01 * (1 - fx) * fy + v11 * fx * fy
        rgb_bi[:, :, c] = np.where(ms > 1e-4, num / np.maximum(ms, 1e-4), 0.0)

    rgb_nn = h_f[syi, sxi]
    alpha_edge = np.clip((ms - 0.38) / 0.28, 0.0, 1.0)
    # Strictly keep the sailor cuff on top of the rotating wrist!
    alpha_edge[cuff_overlay[y0:y1, x0:x1]] = 0.0

    src_rgb = np.where((ext_mask[syi, sxi])[:, :, None], 0.60 * rgb_bi + 0.40 * rgb_nn, rgb_bi)
    dst_slice = out[y0:y1, x0:x1, :3].astype(np.float32)
    comp = dst_slice * (1.0 - alpha_edge[:, :, None]) + src_rgb * alpha_edge[:, :, None]
    out[y0:y1, x0:x1, :3] = np.clip(np.round(comp), 0, 255).astype(np.uint8)
    out[y0:y1, x0:x1, 3] = np.where(alpha_edge > 0.38, 255, out[y0:y1, x0:x1, 3])
    return out


# ---------------------------------------------------------------------------
# 3. Gentle Acoustic Breeze Ripple on Free-Hanging Left Hair Strands
# ---------------------------------------------------------------------------

def build_left_hair_weight(h0: np.ndarray) -> tuple:
    """
    Smooth spatial weight map strictly for the free-floating left mint-green hair strands
    (INCLUDING their neon-blue/violet outer rim lighting so tips never shred or flicker!).
    Returns (weight_map, body_lock_mask) so uniform/collar/sleeve/guitar pixels are 100% protected.
    """
    H, W = h0.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)

    # Exact geometric left silhouette of her blue sailor sleeve & torso:
    #   y <= 146 : sleeve/body starts at x >= 76 (everything x < 74 is 100% free hair + rim!)
    #   y = 146..196 : sleeve slopes smoothly down-left from (74, 146) to (46, 196)
    sleeve_x = np.where(
        yy <= 146.0,
        75.0 - (yy - 92.0) * 0.04,
        72.8 - (yy - 146.0) * 0.56,
    )

    # Lock strictly to the body/sleeve side (NEVER color-threshold free hair tips,
    # because the hair's pixel-art outer rim is blue-violet!)
    body_lock = (xx >= sleeve_x) | (yy < 90.0) | (yy > 196.0)

    # Smooth spatial envelope anchored strictly to 0 along the sleeve boundary and top/bottom
    wx = np.clip((sleeve_x - 2.0 - xx) / 22.0, 0.0, 1.0)
    wy = np.clip((yy - 92.0) / 18.0, 0.0, 1.0) * np.clip((196.0 - yy) / 14.0, 0.0, 1.0)
    w = wx * wy
    w = w * w * (3.0 - 2.0 * w)
    w[body_lock] = 0.0
    return w, body_lock


def apply_hair_breeze(canvas: np.ndarray, h0: np.ndarray, hair_w: np.ndarray, body_lock: np.ndarray, amp: float, phase: float) -> np.ndarray:
    """
    Apply a silky, coherent low-frequency breeze sway strictly to the free left hair locks.
    Moves both mint-green hair and its blue-violet rim together cleanly, with smooth continuous
    alpha resampling so 1-2px hair tips glide without binary alpha popping or pixel flicker!
    """
    if abs(amp) < 1e-3:
        return canvas

    out = canvas.copy()
    H, W = h0.shape[:2]
    x0, x1 = 4, 82
    y0, y1 = 90, 198
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    w = hair_w[y0:y1, x0:x1]

    # Gentle, low-spatial-frequency coherent wave so entire hair tips move intact without shearing
    wave = np.sin(phase - (yy - 104.0) * 0.032)
    # Smooth outward-left & gentle float sway (max ~1.9px at very farthest tips)
    disp_x = w * amp * (-1.25 - 0.55 * wave)
    disp_y = w * amp * (0.65 * np.cos(phase - (yy - 104.0) * 0.028))

    sx = np.clip(xx - disp_x, 0.0, W - 1.001)
    sy = np.clip(yy - disp_y, 0.0, H - 1.001)

    sx0 = np.floor(sx).astype(np.int32)
    sy0 = np.floor(sy).astype(np.int32)
    fx = sx - sx0
    fy = sy - sy0

    # Sample premultiplied RGBA from h0 (including the full blue-violet hair rim!)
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

    # Smooth continuous alpha (zero binary pop/flicker on 1px hair tips!), gently tightened
    # so opaque cores stay 100% solid while subpixel edges glide smoothly.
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


# ---------------------------------------------------------------------------
# 4. Hi-Bit Pixel Musical Effects (Strings Shimmer, Gleam, Soundwaves, Notes)
# ---------------------------------------------------------------------------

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


def draw_pixel_sparkle(img: np.ndarray, cx: int, cy: int, radius: int, core: tuple, ray: tuple, alpha: float = 1.0) -> None:
    if alpha <= 0.02 or radius < 1:
        return
    blend_px(img, cx, cy, core, alpha)
    for d in range(1, radius + 1):
        a = alpha * (1.0 - (d - 1) / max(1.0, float(radius)) * 0.50)
        c = core if d == 1 else ray
        blend_px(img, cx + d, cy, c, a)
        blend_px(img, cx - d, cy, c, a)
        blend_px(img, cx, cy + d, c, a)
        blend_px(img, cx, cy - d, c, a)
    if radius >= 3:
        da = alpha * 0.55
        blend_px(img, cx + 1, cy + 1, ray, da)
        blend_px(img, cx - 1, cy - 1, ray, da)
        blend_px(img, cx + 1, cy - 1, ray, da)
        blend_px(img, cx - 1, cy + 1, ray, da)


def draw_pixel_note(img: np.ndarray, x: int, y: int, col_main: tuple, col_hi: tuple, alpha: float, double: bool = False) -> None:
    """Draw a crisp Hi-Bit pixel eighth-note (single or beamed pair) with subtle dark outline."""
    if alpha <= 0.02:
        return
    if not double:
        # 6x9 crisp single eighth note
        pts_main = [
            (0, 6), (1, 6), (2, 6), (0, 7), (1, 7), (2, 7),  # note head
            (2, 5), (2, 4), (2, 3), (2, 2), (2, 1), (2, 0),  # stem
            (3, 0), (4, 1), (5, 2), (4, 2), (3, 1),          # flag
        ]
        pts_hi = [(1, 6), (2, 1), (3, 0)]
    else:
        # 10x9 crisp beamed sixteenth/eighth pair
        pts_main = [
            (0, 6), (1, 6), (2, 6), (0, 7), (1, 7), (2, 7),  # left head
            (2, 5), (2, 4), (2, 3), (2, 2), (2, 1),          # left stem
            (6, 5), (7, 5), (8, 5), (6, 6), (7, 6), (8, 6),  # right head
            (8, 4), (8, 3), (8, 2), (8, 1), (8, 0),          # right stem
            (3, 1), (4, 1), (5, 0), (6, 0), (7, 0),          # beam
            (3, 2), (4, 2), (5, 1), (6, 1), (7, 1),
        ]
        pts_hi = [(1, 6), (7, 5), (5, 0), (6, 0)]

    main_set = set(pts_main)
    # Soft 1px dark-plum contrast outline so note reads crisply over both light & dark backgrounds
    outline_col = (24, 26, 44)
    for px, py in pts_main:
        for ox, oy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            if (px + ox, py + oy) not in main_set:
                blend_px(img, x + px + ox, y + py + oy, outline_col, alpha * 0.58)
    for px, py in pts_main:
        blend_px(img, x + px, y + py, col_main, alpha)
    for px, py in pts_hi:
        blend_px(img, x + px, y + py, col_hi, alpha * 0.92)


def draw_acoustic_arc(
    img: np.ndarray,
    cx: float, cy: float,
    radius: float,
    ang0_deg: float, ang1_deg: float,
    col: tuple, core_col: tuple,
    alpha: float,
    thickness: float = 1.3,
) -> None:
    """Draw a delicate crisp pixel acoustic ripple arc radiating from the guitar strings."""
    if alpha <= 0.02 or radius < 4.0:
        return
    steps = max(24, int(radius * abs(ang1_deg - ang0_deg) * 0.04))
    drawn = set()
    for s in range(steps + 1):
        t = s / float(steps)
        # Taper opacity smoothly at both ends of the arc
        end_fade = math.sin(t * math.pi) ** 0.7
        ang = math.radians(ang0_deg + (ang1_deg - ang0_deg) * t)
        px = int(round(cx + math.cos(ang) * radius))
        py = int(round(cy + math.sin(ang) * radius))
        if (px, py) not in drawn:
            drawn.add((px, py))
            blend_px(img, px, py, core_col if end_fade > 0.72 else col, alpha * end_fade)
            if thickness > 1.05 and end_fade > 0.45:
                px2 = int(round(cx + math.cos(ang) * (radius + 1.0)))
                py2 = int(round(cy + math.sin(ang) * (radius + 1.0)))
                if (px2, py2) not in drawn:
                    drawn.add((px2, py2))
                    blend_px(img, px2, py2, col, alpha * end_fade * 0.48)


def add_guitar_string_shimmer(
    img: np.ndarray,
    h0: np.ndarray,
    intensity: float,
    sweep_pos: float,
    vib_phase: float,
) -> None:
    """
    Subtle vibrating string glints & warm fretboard metallic sweep along Mutsumi's 7-string neck.
    Strictly stays on opaque guitar pixels (bridge -> pickups -> maple fretboard -> headstock).
    """
    if intensity <= 0.01:
        return
    # Guitar string axis: from bridge (62, 245) to nut (194, 138)
    p0 = np.array([62.0, 245.0])
    p1 = np.array([194.0, 138.0])
    vec = p1 - p0
    length = float(np.linalg.norm(vec))
    u = vec / length
    n = np.array([-u[1], u[0]])  # perpendicular normal

    # 1. Subtle 4-string micro-vibration shimmer between pickups and fretting hand (t in [0.10 .. 0.72])
    string_offsets = [-5.5, -2.5, 0.5, 3.5, 6.2]
    for s_idx, off in enumerate(string_offsets):
        # Standing wave envelope peaking between pickups and fretboard
        vib_amp = 0.85 * math.sin(vib_phase + s_idx * 1.15)
        steps = 85
        for k in range(steps):
            t = 0.08 + 0.66 * (k / float(steps))
            env = math.sin(((t - 0.08) / 0.66) * math.pi)
            # Local sweep boost along the strings
            sweep_boost = math.exp(-((t - sweep_pos) / 0.16) ** 2)
            a = intensity * (0.20 * env + 0.55 * sweep_boost)
            if a < 0.05:
                continue
            pt = p0 + u * (t * length) + n * (off + vib_amp * env)
            px, py = int(round(pt[0])), int(round(pt[1]))
            if 0 <= px < 256 and 0 <= py < 256 and h0[py, px, 3] > 200:
                # Don't draw over her peach skin fingers (fretting or strumming hand)
                r, g, b = int(h0[py, px, 0]), int(h0[py, px, 1]), int(h0[py, px, 2])
                if r > 195 and g > 135 and b > 125 and (r - b) > 20 and (r - g) < 75:
                    continue
                col = (255, 254, 240) if sweep_boost > 0.45 else (165, 242, 198)
                blend_px(img, px, py, col, min(0.78, a))

    # 2. Diagonal metallic gleam sweeping cleanly up the maple neck & tuning pegs
    if 0.0 <= sweep_pos <= 1.25:
        H, W = img.shape[:2]
        # Bounding box covering guitar neck & headstock
        for y in range(106, 250):
            for x in range(60, 248):
                if h0[y, x, 3] < 200:
                    continue
                # Project onto guitar neck axis
                rel = np.array([x - p0[0], y - p0[1]])
                along = float(np.dot(rel, u)) / length
                perp = abs(float(np.dot(rel, n)))
                if perp > 13.5 or along < 0.05 or along > 1.28:
                    continue
                dist = abs(along - sweep_pos)
                if dist > 0.11:
                    continue
                r, g, b = int(h0[y, x, 0]), int(h0[y, x, 1]), int(h0[y, x, 2])
                # Restrict gleam to maple neck (warm gold-tan) or silver tuning pegs or white pickguard
                is_maple = (r > 155) and (g > 115) and (b < 135) and ((r - b) > 45)
                is_metal = (along > 0.95) and (r > 120) and (g > 125) and (b > 135)
                if not (is_maple or is_metal):
                    continue
                ga = intensity * (1.0 - dist / 0.11) * (0.48 if is_maple else 0.72)
                blend_px(img, x, y, (255, 252, 230), ga)


# ---------------------------------------------------------------------------
# 5. Main Pipeline: Build Blink + 12-Keyframe Half Action + 8-Keyframe Avatar Action
# ---------------------------------------------------------------------------

def build_all(write_to_project: bool = True) -> None:
    h0 = load_rgba(ORIG_DIR / "half.png")
    hb1_orig = load_rgba(ORIG_DIR / "half_blink_1.png")
    hb2_orig = load_rgba(ORIG_DIR / "half_blink_2.png")
    av0 = load_rgba(ORIG_DIR / "avatar_neutral.png")

    eye_mask = build_eye_mask(h0)
    hb1 = composite_eyes(h0, hb1_orig, eye_mask)
    hb2 = composite_eyes(h0, hb2_orig, eye_mask)

    # Pixel-locked avatar blink derived cleanly onto avatar_neutral.png
    av_crop = (57, 4, 192, 139)
    avb1 = project_half_delta_to_avatar(av0, h0, hb1, av_crop)
    avb2 = project_half_delta_to_avatar(av0, h0, hb2, av_crop)

    # Precompute right-hand mask, clean occluded guitar background, and left-hair breeze mask
    hand_mask = segment_right_hand(h0)
    bg_clean = inpaint_behind_hand(h0, hand_mask)
    hair_w, body_lock = build_left_hair_weight(h0)

    # 12 smooth keyframes for "Quiet 7-String Chord Strum"
    # Note: In image coords (Y down), +angle pivots hand left/up (draw-back), -angle sweeps hand right across strings!
    # Keep tx=0, ty=0 so the wrist pivots seamlessly inside the sailor cuff with zero gap!
    # Tuple: (eye_state, hand_angle_deg, hand_tx, hand_ty, hair_amp, hair_phase,
    #         str_int, sweep_pos, vib_phase, arc1_r, arc1_a, arc2_r, arc2_a, notes_t, peg_spark_r, peg_spark_a)
    keyframes = [
        # f0: Gentle anticipation begin (pick draws slightly back)
        (0, +2.4, 0.0, 0.0, 0.08, 0.20, 0.14, 0.05, 0.0,   0.0, 0.00,  0.0, 0.00, -1.0, 0, 0.00),
        # f1: Anticipation peak (pick poised above strings, eyes soften half-lidded)
        (1, +5.2, 0.0, 0.0, 0.18, 0.55, 0.26, 0.12, 0.6,   0.0, 0.00,  0.0, 0.00, -1.0, 0, 0.00),
        # f2: Downstroke attack across upper strings (eyes close peacefully)
        (2, -1.8, 0.0, 0.0, 0.36, 1.05, 0.65, 0.22, 1.8,  13.0, 0.54,  0.0, 0.00,  0.0, 0, 0.00),
        # f3: Strum impact! Pick sweeps across pickups, 1st mint arc blossoms
        (2, -8.2, 0.0, 0.0, 0.64, 1.65, 0.96, 0.40, 3.3,  21.0, 0.86, 11.5, 0.52,  0.16, 0, 0.00),
        # f4: Strum follow-through peak, 2nd rose arc echoes, gleam mid-neck, notes emerge
        (2, -10.8, 0.0, 0.0, 0.90, 2.30, 0.90, 0.62, 4.9, 30.0, 0.72, 19.5, 0.76,  0.34, 2, 0.35),
        # f5: Chord sustain peak — hair breeze crests, gleam reaches headstock, notes rise
        (2, -9.2, 0.0, 0.0, 1.00, 2.95, 0.78, 0.86, 6.4,  39.0, 0.48, 27.5, 0.62,  0.52, 4, 0.85),
        # f6: Warm sustain — headstock sparkle peaks, outer arc dissolves, hair wave rolls
        (2, -6.4, 0.0, 0.0, 0.88, 3.60, 0.58, 1.06, 7.8,  47.0, 0.22, 35.5, 0.38,  0.70, 5, 1.00),
        # f7: Gentle release — eyes softly half-open, notes float higher & soften
        (1, -3.8, 0.0, 0.0, 0.58, 4.20, 0.35, 1.18, 9.0,   0.0, 0.00, 42.0, 0.16,  0.86, 3, 0.68),
        # f8: Settling smoothly
        (1, -2.0, 0.0, 0.0, 0.32, 4.70, 0.18, 1.24, 9.9,   0.0, 0.00,  0.0, 0.00,  0.98, 2, 0.35),
        # f9: Eyes reopen calmly
        (0, -0.8, 0.0, 0.0, 0.14, 5.10, 0.07, 1.30, 10.6,  0.0, 0.00,  0.0, 0.00, -1.0, 1, 0.14),
        # f10: Nearly back to keyframe 0
        (0, -0.2, 0.0, 0.0, 0.05, 5.35, 0.00, 1.40, 11.0,  0.0, 0.00,  0.0, 0.00, -1.0, 0, 0.00),
        # f11: Exact return to half.png for invisible IDLE transition
        (0,  0.0, 0.0, 0.0, 0.00, 5.50, 0.00, 1.50, 11.2,  0.0, 0.00,  0.0, 0.00, -1.0, 0, 0.00),
    ]

    half_acts = []
    MINT = (125, 224, 162)
    MINT_HI = (232, 255, 240)
    ROSE = (240, 118, 158)
    ROSE_HI = (255, 228, 240)
    GOLD_HI = (255, 248, 214)

    for idx, kf in enumerate(keyframes):
        (eye_st, h_ang, h_tx, h_ty, hair_amp, hair_ph,
         str_int, sweep_p, vib_ph, arc1_r, arc1_a, arc2_r, arc2_a, notes_t, sp_r, sp_a) = kf

        # Start from exact eye-locked base
        if eye_st == 0:
            frm = h0.copy()
        elif eye_st == 1:
            frm = hb1.copy()
        else:
            frm = hb2.copy()

        # 1. Gentle left-hair acoustic breeze ripple (zero body/uniform movement!)
        frm = apply_hair_breeze(frm, h0, hair_w, body_lock, hair_amp, hair_ph)

        # 2. Guitar string shimmer & maple neck/headstock metallic gleam (under hand!)
        add_guitar_string_shimmer(frm, h0, str_int, sweep_p, vib_ph)

        # 3. Smoothly pivoted right strumming hand + pick
        frm = render_rotated_hand(frm, bg_clean, h0, hand_mask, h_ang, h_tx, h_ty)

        # 4. Crisp acoustic chord soundwave arcs radiating softly from guitar pickups/neck
        if arc1_a > 0.01:
            draw_acoustic_arc(frm, 84.0, 224.0, arc1_r, -122.0, -32.0, MINT, MINT_HI, arc1_a * 0.85, 1.3)
            draw_acoustic_arc(frm, 84.0, 224.0, arc1_r * 0.92, 10.0, 56.0, MINT, MINT_HI, arc1_a * 0.55, 1.0)
        if arc2_a > 0.01:
            draw_acoustic_arc(frm, 84.0, 224.0, arc2_r, -116.0, -38.0, ROSE, ROSE_HI, arc2_a * 0.80, 1.2)

        # 5. Floating crisp Hi-Bit pixel music notes & delicate sparkles rising smoothly
        if notes_t >= 0.0:
            nt = notes_t
            # Note 1: mint single eighth-note rising from right side of guitar neck up into open air
            a1 = math.sin(min(1.0, nt * 1.15) * math.pi)
            nx1 = int(round(196 + math.sin(nt * 4.5) * 4.0 + nt * 12.0))
            ny1 = int(round(112 - nt * 42.0))
            draw_pixel_note(frm, nx1, ny1, MINT, MINT_HI, a1 * 0.95, double=False)

            # Note 2: rose beamed eighth-note rising gracefully on upper-left open air above flowing hair
            nt2 = max(0.0, (nt - 0.12) / 0.88)
            if nt2 > 0.0:
                a2 = math.sin(min(1.0, nt2) * math.pi)
                nx2 = int(round(44 - math.sin(nt2 * 3.8) * 4.5 - nt2 * 6.0))
                ny2 = int(round(92 - nt2 * 38.0))
                draw_pixel_note(frm, nx2, ny2, ROSE, ROSE_HI, a2 * 0.88, double=True)

            # Tiny floating mint sparkle near upper-right chord trail
            nt3 = max(0.0, (nt - 0.20) / 0.80)
            if nt3 > 0.0:
                a3 = math.sin(min(1.0, nt3) * math.pi)
                sx3 = int(round(218 + nt3 * 8.0))
                sy3 = int(round(88 - nt3 * 22.0))
                draw_pixel_sparkle(frm, sx3, sy3, 3 if a3 > 0.6 else 2, (255, 255, 255), MINT, a3 * 0.9)

        # 6. Delicate 4-point pixel sparkle on the top tuning peg of the headstock
        if sp_r >= 1 and sp_a > 0.02:
            draw_pixel_sparkle(frm, 236, 108, sp_r, GOLD_HI, MINT, sp_a)
            if sp_r >= 3:
                draw_pixel_sparkle(frm, 152, 166, max(1, sp_r - 2), (255, 255, 255), ROSE, sp_a * 0.72)

        half_acts.append(frm)

    # 8-keyframe pixel-locked HUD Avatar action directly onto avatar_neutral.png!
    # Calm serene eyes closing + gentle rising pixel eighth-note & mint/gold sparkle (ZERO head jump!)
    av_spec = [
        # (eye_frame, note_y_off, note_a, sp_r, sp_a)
        (av0,   0, 0.00, 1, 0.30),  # avatar_act_0 (lead_in)
        (avb1,  0, 0.25, 2, 0.55),  # avatar_act_1
        (avb2, -2, 0.78, 3, 0.90),  # avatar_act_2
        (avb2, -5, 0.95, 4, 1.00),  # avatar_act_3
        (avb2, -8, 0.85, 3, 0.85),  # avatar_act_4
        (avb1, -11, 0.50, 2, 0.50), # avatar_act_5
        (av0,  -13, 0.18, 1, 0.22), # avatar_act_6
        (av0,  -14, 0.00, 0, 0.00), # avatar_act_7 (lead_out)
    ]
    av_acts = []
    for base_av, ny_off, na, sp_r, sp_a in av_spec:
        af = base_av.copy()
        if na > 0.02:
            # Tiny 4x6 pixel note floating in upper-right empty space of 64x64 avatar
            nx, ny = 52, 24 + ny_off
            pts = [(0, 4), (1, 4), (1, 3), (1, 2), (1, 1), (1, 0), (2, 0), (3, 1)]
            pset = set(pts)
            for px, py in pts:
                for ox, oy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    if (px + ox, py + oy) not in pset:
                        blend_px(af, nx + px + ox, ny + py + oy, (20, 22, 38), na * 0.55)
            for px, py in pts:
                blend_px(af, nx + px, ny + py, MINT_HI if py == 0 else MINT, na)
        if sp_r >= 1 and sp_a > 0.02:
            draw_pixel_sparkle(af, 10, 14, sp_r, (255, 255, 255), MINT, sp_a * 0.92)
            if sp_r >= 3:
                draw_pixel_sparkle(af, 54, 46, max(1, sp_r - 2), GOLD_HI, ROSE, sp_a * 0.75)
        av_acts.append(af)

    # Save diagnostic sheets & animated GIF previews in scratch/
    save_qc_assets(h0, hb1, hb2, half_acts, av0, avb1, avb2, av_acts)

    # Print quantitative jitter metrics
    print("=== Mutsumi School NEW Blink & Action Metrics vs half.png ===")
    for lbl, arr in [("half_blink_1", hb1), ("half_blink_2", hb2)] + [(f"half_act_{i}", f) for i, f in enumerate(half_acts)]:
        diff = np.abs(arr.astype(np.float32) - h0.astype(np.float32)).mean(axis=2)
        # Uniform collar/ribbon/skirt region: x in [90..170], y in [100..240] (strictly torso/uniform!)
        torso_diff = (diff[100:180, 92:168] > 5.0).mean() * 100.0
        print(f"{lbl:14s}: mean_diff={diff.mean():5.2f}, changed(>5)={(diff>5).mean()*100:5.2f}%, torso_uniform_changed={torso_diff:5.3f}%")

    print("\n=== Mutsumi School NEW Avatar Metrics vs avatar_neutral.png ===")
    for lbl, arr in [("avatar_blink_1", avb1), ("avatar_blink", avb2)] + [(f"avatar_act_{i}", f) for i, f in enumerate(av_acts)]:
        diff = np.abs(arr.astype(np.float32) - av0.astype(np.float32)).mean(axis=2)
        print(f"{lbl:14s}: mean_diff={diff.mean():5.2f}, changed(>5)={(diff>5).mean()*100:5.2f}%")

    if write_to_project:
        save_rgba(SCHOOL_DIR / "half_blink_1.png", hb1)
        save_rgba(SCHOOL_DIR / "half_blink_2.png", hb2)
        for i, frm in enumerate(half_acts):
            save_rgba(SCHOOL_DIR / f"half_act_{i}.png", frm)
        save_rgba(SCHOOL_DIR / "avatar_blink_1.png", avb1)
        save_rgba(SCHOOL_DIR / "avatar_blink.png", avb2)
        for i, af in enumerate(av_acts):
            save_rgba(SCHOOL_DIR / f"avatar_act_{i}.png", af)
        print(f"\nWrote 2 half_blink + {len(half_acts)} half_act + 2 avatar_blink + {len(av_acts)} avatar_act PNGs to {SCHOOL_DIR}")


def save_qc_assets(h0, hb1, hb2, half_acts, av0, avb1, avb2, av_acts) -> None:
    # 1. 12-frame contact sheet on dark tavern-like background (2 rows x 6 cols)
    w, h = 256, 256
    bg_col = np.array([28, 34, 48], dtype=np.float32)
    sheet = Image.new("RGB", (6 * w, 2 * (h + 24)), (22, 26, 36))
    draw = ImageDraw.Draw(sheet)
    for i, frm in enumerate(half_acts):
        r, c = divmod(i, 6)
        arr = frm.astype(np.float32)
        a = arr[:, :, 3:4] / 255.0
        comp = (arr[:, :, :3] * a + bg_col * (1.0 - a)).astype(np.uint8)
        sheet.paste(Image.fromarray(comp), (c * w, r * (h + 24) + 20))
        draw.text((c * w + 6, r * (h + 24) + 4), f"half_act_{i}", fill=(225, 240, 235))
    sheet.save(SCRATCH_DIR / "mutsumi_school_act12_sheet.png")

    # 2. Zoomed 4x close-up strip of the right hand strumming across f0, f1, f2, f3, f4, f6, f8, f11
    sel = [0, 1, 2, 3, 4, 6, 8, 11]
    hs = Image.new("RGB", (len(sel) * 240, 240 + 24), (22, 26, 36))
    hdraw = ImageDraw.Draw(hs)
    for k, idx in enumerate(sel):
        crop = Image.fromarray(half_acts[idx]).crop((36, 188, 96, 248)).resize((240, 240), Image.NEAREST)
        hs.paste(crop, (k * 240, 20), crop)
        hdraw.text((k * 240 + 6, 4), f"hand f{idx}", fill=(220, 240, 230))
    hs.save(SCRATCH_DIR / "mutsumi_school_hand_strum_qc.png")

    # 3. Avatar 8-frame strip (zoomed 3x)
    av_all = [("neutral", av0), ("blink_1", avb1), ("blink", avb2)] + [(f"act_{i}", f) for i, f in enumerate(av_acts)]
    asheet = Image.new("RGB", (len(av_all) * 192, 192 + 24), (22, 26, 36))
    adraw = ImageDraw.Draw(asheet)
    for k, (lbl, arr) in enumerate(av_all):
        big = Image.fromarray(arr).resize((192, 192), Image.NEAREST)
        asheet.paste(big, (k * 192, 20), big)
        adraw.text((k * 192 + 6, 4), lbl, fill=(220, 240, 230))
    asheet.save(SCRATCH_DIR / "mutsumi_school_avatar_all_qc.png")

    # 4. Animated GIF preview of Blink + Action (at 2x = 512x512 on dark background) for motion inspection
    def to_rgb(arr):
        a = arr[:, :, 3:4].astype(np.float32) / 255.0
        comp = (arr[:, :, :3].astype(np.float32) * a + bg_col * (1.0 - a)).astype(np.uint8)
        return Image.fromarray(comp).resize((512, 512), Image.NEAREST)

    gif_frames = (
        [to_rgb(h0), to_rgb(hb1), to_rgb(hb2), to_rgb(hb1), to_rgb(h0)]
        + [to_rgb(f) for f in half_acts]
        + [to_rgb(h0)]
    )
    gif_durs = [500, 60, 90, 60, 400] + [65, 65, 60, 65, 75, 85, 85, 75, 70, 65, 60, 55] + [450]
    gif_frames[0].save(
        SCRATCH_DIR / "mutsumi_school_preview.gif",
        save_all=True,
        append_images=gif_frames[1:],
        duration=gif_durs,
        loop=0,
    )


if __name__ == "__main__":
    build_all(write_to_project=True)
