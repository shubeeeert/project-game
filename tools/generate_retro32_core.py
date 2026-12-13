# -*- coding: utf-8 -*-
"""Generate retro 32-bit pixel-art sprites for Player, Sword, Environment, Obstacles, and Menu Background.

Preserves the game's dark cyber-neon dungeon theme and purple crystalline hero silhouette,
upgrading everything to crisp 32-bit pixel art with Bayer dithering, hue-shifted shading,
and frame-by-frame sprite sheets.
"""
import math
import os
import random
from PIL import Image, ImageDraw

ROOT = r"E:\ill-try"
SPRITES = os.path.join(ROOT, "sprites")

BAYER4 = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
]


def bayer(x, y):
    return (BAYER4[y & 3][x & 3] + 0.5) / 16.0


def clamp(v, lo=0, hi=255):
    return max(lo, min(hi, int(round(v))))


def lerp_c(c1, c2, t):
    t = max(0.0, min(1.0, t))
    return tuple(clamp(c1[i] + (c2[i] - c1[i]) * t) for i in range(len(c1)))


def dither_c(c1, c2, t, x, y):
    return c2 if t > bayer(x, y) else c1


def px(img, x, y, col):
    if 0 <= x < img.width and 0 <= y < img.height:
        if len(col) == 3:
            col = (col[0], col[1], col[2], 255)
        if col[3] == 255:
            img.putpixel((x, y), col)
        elif col[3] > 0:
            bg = img.getpixel((x, y))
            a = col[3] / 255.0
            ba = bg[3] / 255.0
            oa = a + ba * (1.0 - a)
            if oa > 0:
                r = (col[0] * a + bg[0] * ba * (1.0 - a)) / oa
                g = (col[1] * a + bg[1] * ba * (1.0 - a)) / oa
                b = (col[2] * a + bg[2] * ba * (1.0 - a)) / oa
                img.putpixel((x, y), (clamp(r), clamp(g), clamp(b), clamp(oa * 255)))


def add_outline(img, outline_col, highlight_top=None):
    w, h = img.size
    src = img.copy()
    sp = src.load()
    dp = img.load()
    for y in range(h):
        for x in range(w):
            if sp[x, y][3] > 0:
                continue
            has_n = False
            above_solid = False
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and sp[nx, ny][3] > 180:
                    has_n = True
                    if dy == 1:
                        above_solid = True
            if has_n:
                dp[x, y] = highlight_top if (highlight_top and above_solid) else outline_col


# ============================================================
# 1. PLAYER SPRITE SHEET (GlavGeroi.png) — 6 cols x 5 rows of 64x64 (drawn at 32x32 x2)
# Rows: 0=idle(4), 1=walk(6), 2=attack(4), 3=dash(3), 4=hurt(2)
# ============================================================
def draw_player_frame(anim, fi):
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    # Hue-shifted 32-bit violet-indigo cyber cloak palette
    OUT = (14, 8, 28, 255)
    DEEP = (32, 16, 68, 255)
    DARK = (54, 24, 108, 255)
    MID = (86, 42, 158, 255)
    LIGHT = (134, 78, 212, 255)
    RIM = (186, 138, 255, 255)
    CYAN_DIM = (36, 170, 210, 255)
    CYAN = (90, 238, 255, 255)
    WHITE = (244, 252, 255, 255)
    HURT_C = (255, 110, 130, 255)

    bob = 0
    lean_x = 0.0
    squash_x = 1.0
    squash_y = 1.0
    l_foot = (-4, 25)
    r_foot = (4, 25)
    eye_glow = 0.0
    dash_streak = False
    is_hurt = False
    attack_surge = 0.0

    if anim == "idle":
        bobs = [0, -1, -1, 0]
        bob = bobs[fi % 4]
        eye_glow = [0.2, 0.7, 1.0, 0.5][fi % 4]
        l_foot = (-4, 25 + (1 if fi in (1, 2) else 0))
        r_foot = (4, 25 + (1 if fi in (2, 3) else 0))
    elif anim == "walk":
        phase = fi / 6.0 * math.tau
        bob = -1 if fi in (1, 4) else 0
        lean_x = 1.2
        squash_x = 0.94 if fi in (1, 4) else 1.04
        squash_y = 1.05 if fi in (1, 4) else 0.96
        l_foot = (int(round(-4 + math.sin(phase) * 3.2)), int(round(25 - max(0.0, math.cos(phase)) * 2.2)))
        r_foot = (int(round(4 - math.sin(phase) * 3.2)), int(round(25 - max(0.0, -math.cos(phase)) * 2.2)))
        eye_glow = 0.5 + 0.3 * math.sin(phase)
    elif anim == "attack":
        leans = [-1.5, 2.5, 1.8, 0.5]
        lean_x = leans[fi % 4]
        bob = [0, -1, 0, 0][fi % 4]
        squash_x = [0.90, 1.14, 1.06, 1.0][fi % 4]
        squash_y = [1.08, 0.92, 0.96, 1.0][fi % 4]
        attack_surge = [0.3, 1.0, 0.7, 0.2][fi % 4]
        eye_glow = 1.0 if fi in (1, 2) else 0.6
        l_foot = (-5 + int(lean_x), 25)
        r_foot = (4 + int(lean_x), 24 if fi == 1 else 25)
    elif anim == "dash":
        lean_x = 3.0
        squash_x = 1.18
        squash_y = 0.86
        bob = -1
        dash_streak = True
        eye_glow = 1.0
        l_foot = (-6, 24)
        r_foot = (-1, 25)
    elif anim == "hurt":
        lean_x = -2.0 if fi == 0 else -1.0
        squash_x = 1.12 if fi == 0 else 0.96
        squash_y = 0.88 if fi == 0 else 1.04
        is_hurt = (fi == 0)
        eye_glow = 0.2
        l_foot = (-5, 25)
        r_foot = (3, 25)

    cx = 16.0
    cy = 14.0 + bob

    # Dash energy trail pixels behind body
    if dash_streak:
        for ty in range(8, 22, 2):
            length = 5 + ((ty + fi * 3) % 5)
            for dx in range(length):
                col = CYAN if dx < 2 else (CYAN_DIM if dx < 4 else MID)
                px(im, 4 - dx // 2 + (fi % 2), ty, col)

    # Shield/cloak-crystal body silhouette (preserves GlavGeroi iconic inverted-shield shape!)
    for y in range(4, 26):
        # Normalized vertical t: 0 at top, 1 at bottom tip
        ny = (y - (6.0 + bob)) / (17.5 * squash_y)
        if ny < -0.08 or ny > 1.05:
            continue
        if ny < 0.0:
            half_w = 5.5 * math.sqrt(max(0.0, 1.0 - (ny / 0.08) ** 2))
        elif ny < 0.32:
            # Rounded broad shoulders
            u = ny / 0.32
            half_w = (5.5 + 3.7 * math.sin(u * math.pi * 0.5)) * squash_x
        else:
            # Tapering crystal-cloak point
            u = (ny - 0.32) / 0.73
            half_w = 9.2 * squash_x * max(0.0, (1.0 - u ** 1.38))
        row_cx = cx + lean_x * (1.0 - max(0.0, ny) * 0.65)
        x0 = int(math.ceil(row_cx - half_w))
        x1 = int(math.floor(row_cx + half_w))
        for x in range(x0, x1 + 1):
            # Normalized horizontal coord [-1, 1]
            nx = (x - row_cx) / max(1.0, half_w)
            # Lighting from top-left + subtle 32-bit faceted highlight
            light_val = -nx * 0.55 - (ny - 0.3) * 0.45
            if is_hurt:
                col = HURT_C if light_val > 0.1 else (175, 45, 75, 255)
            elif ny < 0.12 and nx < 0.35:
                col = RIM if nx < -0.15 else LIGHT
            elif nx < -0.58 and ny < 0.78:
                # Iconic left glossy rim highlight from original GlavGeroi!
                col = RIM if (nx < -0.72 and ny < 0.55) else LIGHT
            elif attack_surge > 0.5 and abs(nx) > 0.78:
                col = CYAN
            elif light_val > 0.22:
                col = dither_c(MID, LIGHT, (light_val - 0.22) * 2.5, x, y)
            elif light_val > -0.15:
                col = dither_c(DARK, MID, (light_val + 0.15) / 0.37, x, y)
            else:
                col = dither_c(DEEP, DARK, (light_val + 0.65) / 0.5, x, y)
            # Subtle cyber trim accent near shoulder seam
            if abs(ny - 0.22) < 0.04 and abs(nx) > 0.55 and not is_hurt:
                col = CYAN_DIM if attack_surge < 0.4 else CYAN
            px(im, x, y, col)

    # Floating twin crystalline feet (preserves original floating feet!)
    for fx, fy in (l_foot, r_foot):
        fx_abs = int(round(cx + fx))
        for dy in range(-1, 2):
            for dx in range(-2, 3):
                if abs(dx) == 2 and dy == -1:
                    continue
                if abs(dx) == 2 and dy == 1:
                    continue
                c = LIGHT if (dy == -1 and dx <= 0) else (MID if dy == 0 else DEEP)
                px(im, fx_abs + dx, fy + dy, c)

    # Outline pass
    add_outline(im, OUT)

    # Iconic glowing white triangle eye/core in center!
    ex = int(round(cx + lean_x * 0.85))
    ey = int(round(13 + bob))
    tri_h = 5 if anim != "dash" else 4
    for dy in range(-2, tri_h - 2):
        row_t = (dy + 2) / max(1.0, float(tri_h - 1))
        hw = int(round(row_t * 2.2))
        for dx in range(-hw, hw + 1):
            # Glow border around triangle
            if eye_glow > 0.45 and abs(dx) == hw:
                px(im, ex + dx, ey + dy, CYAN if eye_glow > 0.75 else CYAN_DIM)
            else:
                px(im, ex + dx, ey + dy, WHITE)
    # Center bright pixel
    px(im, ex, ey, WHITE)
    px(im, ex, ey + 1, WHITE)
    # Soft cyan halo dots around core when glowing
    if eye_glow > 0.55:
        for gx, gy in ((ex, ey - 3), (ex - 3, ey + 2), (ex + 3, ey + 2)):
            px(im, gx, gy, (80, 235, 255, int(130 * eye_glow)))

    return im.resize((64, 64), Image.Resampling.NEAREST)


def build_player_sheet():
    sheet = Image.new("RGBA", (64 * 6, 64 * 5), (0, 0, 0, 0))
    rows = [("idle", 4), ("walk", 6), ("attack", 4), ("dash", 3), ("hurt", 2)]
    for r_idx, (anim, count) in enumerate(rows):
        for f_idx in range(count):
            frame = draw_player_frame(anim, f_idx)
            sheet.paste(frame, (f_idx * 64, r_idx * 64))
    out = os.path.join(SPRITES, "GlavGeroi.png")
    sheet.save(out)
    print("Saved", out, sheet.size)


# ============================================================
# 2. RETRO 32-BIT CYBER SWORD (Sword.png) — 12x44 crisp pixel art
# ============================================================
def build_sword():
    im = Image.new("RGBA", (12, 44), (0, 0, 0, 0))
    OUT = (12, 16, 28, 255)
    STEEL_D = (42, 58, 82, 255)
    STEEL_M = (94, 124, 158, 255)
    STEEL_L = (182, 214, 240, 255)
    CYAN_D = (28, 165, 215, 255)
    CYAN = (96, 245, 255, 255)
    WHITE = (245, 254, 255, 255)
    GOLD_D = (158, 96, 28, 255)
    GOLD = (245, 198, 72, 255)
    GOLD_L = (255, 240, 168, 255)
    GRIP = (48, 28, 74, 255)
    GRIP_L = (92, 56, 134, 255)

    # Blade (y=2..31)
    for y in range(2, 32):
        if y == 2:
            xs = [5, 6]
        elif y == 3:
            xs = [4, 5, 6, 7]
        elif y == 4:
            xs = [4, 5, 6, 7]
        else:
            xs = [3, 4, 5, 6, 7, 8]
        for x in xs:
            if x in (5, 6):
                col = WHITE if y < 8 or (y % 4 == 0) else CYAN
            elif x == 4:
                col = STEEL_L if y < 26 else CYAN_D
            elif x == 7:
                col = STEEL_M
            elif x == 3:
                col = CYAN if y < 28 else STEEL_M
            else:
                col = STEEL_D
            px(im, x, y, col)

    # Crossguard (y=32..35)
    for y in range(32, 35):
        for x in range(1, 11):
            if y == 32 and x in (1, 10):
                continue
            if y == 34 and x in (1, 2, 9, 10):
                continue
            col = GOLD_L if (y == 32 and x in (4, 5, 6)) else (GOLD if y <= 33 else GOLD_D)
            if x in (5, 6) and y == 33:
                col = CYAN
            px(im, x, y, col)

    # Grip (y=35..40)
    for y in range(35, 40):
        px(im, 5, y, GRIP_L if y % 2 == 0 else GRIP)
        px(im, 6, y, GRIP if y % 2 == 0 else STEEL_D)

    # Pommel (y=40..42)
    for y in range(40, 43):
        for x in range(4, 8):
            if y == 42 and x in (4, 7):
                continue
            px(im, x, y, GOLD_L if (x == 5 and y == 40) else (CYAN if (x in (5, 6) and y == 41) else GOLD_D))

    add_outline(im, OUT)
    out = os.path.join(SPRITES, "Sword.png")
    im.save(out)
    print("Saved", out, im.size)


# ============================================================
# 3. CYBER FLOOR (cyber_floor.png) — 960x576 (15x9 tiles of 64x64, drawn at 32x32 x2)
# ============================================================
def build_cyber_floor():
    tw, th = 32, 32
    cols, rows = 15, 9
    small = Image.new("RGBA", (tw * cols, th * rows), (0, 0, 0, 255))
    rng = random.Random(3201)

    BG_DEEP = (6, 14, 22, 255)
    BG_BASE = (10, 23, 34, 255)
    BG_PLATE = (15, 34, 48, 255)
    BG_HI = (23, 52, 70, 255)
    GROOVE = (4, 9, 15, 255)
    CYAN_DIM = (22, 96, 124, 255)
    CYAN = (46, 198, 228, 255)
    CYAN_HI = (146, 245, 255, 255)
    MAG_DIM = (118, 42, 148, 255)

    for ty in range(rows):
        for tx in range(cols):
            ox, oy = tx * tw, ty * th
            variant = rng.randint(0, 5)
            # Base metallic plate with subtle Bayer dithered gradient
            for y in range(th):
                for x in range(tw):
                    # Outer dark bevel seam
                    if x == 0 or y == 0:
                        col = GROOVE
                    elif x == tw - 1 or y == th - 1:
                        col = BG_DEEP
                    elif x == 1 or y == 1:
                        col = BG_HI
                    elif x == tw - 2 or y == th - 2:
                        col = BG_BASE
                    else:
                        # Subtle diagonal retro sheen
                        t = ((x + y) / 62.0) * 0.45
                        col = dither_c(BG_PLATE, BG_BASE, t, x, y)
                        # Horizontal recessed micro-vent lines in inner band
                        if 6 <= x <= 25 and 6 <= y <= 25 and y % 4 == 0:
                            col = BG_BASE
                    small.putpixel((ox + x, oy + y), col)

            # Inner beveled sub-panel border
            for i in range(4, 28):
                small.putpixel((ox + i, oy + 4), BG_DEEP)
                small.putpixel((ox + i, oy + 27), BG_HI)
                small.putpixel((ox + 4, oy + i), BG_DEEP)
                small.putpixel((ox + 27, oy + i), BG_HI)

            # Corner rivets
            for rx, ry in ((2, 2), (29, 2), (2, 29), (29, 29)):
                small.putpixel((ox + rx, oy + ry), CYAN_DIM)

            # Subtle circuit node at tile intersections (keeps iconic cyan grid!)
            small.putpixel((ox + 0, oy + 0), CYAN)
            small.putpixel((ox + 1, oy + 0), CYAN_DIM)
            small.putpixel((ox + 0, oy + 1), CYAN_DIM)

            # Subtle center core node (iconic dot from original cyber_floor, now 32-bit recessed!)
            for dy in (-2, -1, 0, 1, 2):
                for dx in (-2, -1, 0, 1, 2):
                    d2 = dx * dx + dy * dy
                    if d2 <= 5:
                        if d2 <= 1:
                            c = CYAN if variant == 0 else CYAN_DIM
                            if variant == 1 and dx == 0 and dy == 0:
                                c = MAG_DIM
                        elif d2 <= 2:
                            c = BG_HI
                        else:
                            c = GROOVE
                        small.putpixel((ox + 16 + dx, oy + 16 + dy), c)

            # Occasional crisp circuit trace connecting to border
            if variant == 2:
                for k in range(5, 14):
                    small.putpixel((ox + k, oy + 16), CYAN_DIM)
                small.putpixel((ox + 16, oy + 16), CYAN_HI)
            elif variant == 3:
                for k in range(18, 27):
                    small.putpixel((ox + 16, oy + k), CYAN_DIM)
            elif variant == 4:
                # Tiny industrial scuff pixels
                small.putpixel((ox + 9, oy + 9), BG_HI)
                small.putpixel((ox + 10, oy + 10), BG_HI)

    big = small.resize((960, 576), Image.Resampling.NEAREST)
    out = os.path.join(SPRITES, "cyber_floor.png")
    big.save(out)
    print("Saved", out, big.size)


# ============================================================
# 4. CYBER WALL (cyber_wall.png) — 512x16 crisp 32-bit armored wall
# ============================================================
def build_cyber_wall():
    im = Image.new("RGBA", (512, 16), (0, 0, 0, 255))
    OUT = (5, 11, 18, 255)
    METAL_D = (12, 26, 38, 255)
    METAL_M = (22, 46, 64, 255)
    METAL_L = (40, 78, 102, 255)
    CYAN_D = (28, 138, 168, 255)
    CYAN = (64, 228, 252, 255)
    CYAN_HI = (182, 250, 255, 255)
    MAG = (206, 84, 245, 255)

    for seg in range(8):
        ox = seg * 64
        for y in range(16):
            for x in range(64):
                if y == 0:
                    col = CYAN_HI if (x % 16 in (6, 7, 8, 9)) else CYAN
                elif y == 1:
                    col = CYAN_D
                elif y == 2:
                    col = OUT
                elif y == 15:
                    col = OUT
                elif y == 14:
                    col = CYAN_D if (8 <= x <= 55) else METAL_D
                elif x in (0, 1, 62, 63):
                    col = OUT if x in (0, 63) else METAL_L
                elif y == 3:
                    col = METAL_L
                elif y >= 12:
                    col = METAL_D
                else:
                    col = dither_c(METAL_M, METAL_D, (y - 3) / 10.0, x, y)
                im.putpixel((ox + x, y), col)
        # Beveled armor ribs
        for rx in (12, 51):
            for y in range(4, 13):
                im.putpixel((ox + rx, y), OUT)
                im.putpixel((ox + rx + 1, y), METAL_L)
        # Glowing indicator core in center of each wall module
        led_c = MAG if seg % 4 == 2 else CYAN
        for dy in (-2, -1, 0, 1, 2):
            for dx in (-3, -2, -1, 0, 1, 2, 3):
                if abs(dx) == 3 and abs(dy) == 2:
                    continue
                if abs(dx) <= 1 and abs(dy) <= 1:
                    c = CYAN_HI if (dx == 0 and dy == -1) else led_c
                elif abs(dx) == 2 or abs(dy) == 2:
                    c = OUT
                else:
                    c = CYAN_D
                im.putpixel((ox + 32 + dx, 8 + dy), c)

    out = os.path.join(SPRITES, "cyber_wall.png")
    im.save(out)
    print("Saved", out, im.size)


# ============================================================
# 5. ANIMATED OBSTACLES (4-frame 512x128 sheets, drawn at 64x64 x2 -> each frame 128x128)
# ============================================================
def build_rock_cyber():
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    OUT = (8, 16, 26, 255)
    DARK = (14, 30, 44, 255)
    MID = (24, 54, 74, 255)
    LIGHT = (44, 92, 118, 255)
    CYAN_D = (30, 152, 186, 255)
    CYAN = (76, 236, 255, 255)
    CYAN_HI = (196, 252, 255, 255)
    MAG_D = (146, 38, 178, 255)
    MAG = (224, 88, 255, 255)
    MAG_HI = (255, 194, 255, 255)

    # Octagonal cyber-crystal rock polygon in 64x64 space
    poly = [(22, 8), (44, 10), (54, 24), (52, 46), (40, 56), (18, 54), (10, 38), (12, 20)]
    top_poly = [(22, 8), (44, 10), (46, 26), (30, 30), (14, 22)]
    left_poly = [(12, 20), (30, 30), (26, 52), (18, 54), (10, 38)]
    right_poly = [(46, 26), (54, 24), (52, 46), (40, 56), (26, 52), (30, 30)]

    nodes = [(36, 14), (16, 28), (31, 32), (42, 38), (22, 46)]
    traces = [
        [(16, 28), (24, 24), (31, 32)],
        [(36, 14), (38, 24), (31, 32)],
        [(31, 32), (42, 38), (22, 46)],
    ]

    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Outer cyan energy rim
        d.polygon(poly, fill=CYAN_D)
        # Inner facets
        d.polygon([(int(x * 0.92 + 2.5), int(y * 0.92 + 2.5)) for x, y in poly], fill=DARK)
        d.polygon(top_poly, fill=LIGHT)
        d.polygon(left_poly, fill=MID)
        d.polygon(right_poly, fill=DARK)

        # Dither shading across facets
        for y in range(8, 58):
            for x in range(10, 56):
                c = im.getpixel((x, y))
                if c == LIGHT and bayer(x, y) < (y - 8) / 28.0:
                    im.putpixel((x, y), MID)
                elif c == MID and bayer(x, y) < (y - 24) / 36.0:
                    im.putpixel((x, y), DARK)

        # Beveled ridge highlights
        d.line([(14, 22), (30, 30), (46, 26)], fill=CYAN, width=1)
        d.line([(30, 30), (26, 52)], fill=OUT, width=1)
        d.line([(22, 8), (44, 10)], fill=CYAN_HI, width=1)

        # Glowing circuit traces
        pulse_col = CYAN_HI if fi == 1 else (CYAN if fi in (0, 2) else CYAN_D)
        for tr in traces:
            d.line(tr, fill=pulse_col, width=2)

        # Pulsing magenta energy nodes
        for ni, (nx, ny) in enumerate(nodes):
            hot = (ni + fi) % 4 == 0
            r = 3 if hot else 2
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    if dx * dx + dy * dy <= r * r:
                        c = MAG_HI if (hot and dx * dx + dy * dy <= 1) else (MAG if dx * dx + dy * dy <= 4 else MAG_D)
                        px(im, nx + dx, ny + dy, c)

        add_outline(im, OUT)
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))

    out = os.path.join(SPRITES, "rock_cyber.png")
    sheet.save(out)
    print("Saved", out, sheet.size)


def build_pit_cyber():
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    OUT = (4, 8, 16, 255)
    ABYSS = (5, 7, 18, 255)
    ABYSS2 = (11, 16, 34, 255)
    BEVEL_D = (12, 28, 42, 255)
    BEVEL_L = (24, 58, 78, 255)
    CYAN_D = (28, 148, 180, 255)
    CYAN = (76, 236, 255, 255)
    MAG = (224, 92, 255, 255)

    streaks = [
        (18, 14, 7, MAG), (28, 22, 5, MAG), (40, 18, 8, CYAN),
        (22, 34, 6, CYAN), (35, 36, 7, MAG), (44, 30, 5, MAG),
        (20, 44, 6, MAG), (32, 46, 8, CYAN),
    ]

    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        for y in range(4, 60):
            for x in range(4, 60):
                # Outer frame (4..11 / 52..59)
                border = min(x - 4, 59 - x, y - 4, 59 - y)
                if border == 0:
                    col = CYAN
                elif border == 1:
                    col = CYAN_D if (x + y) % 2 == 0 else CYAN
                elif border < 7:
                    # 3D angled bevel inward
                    if y - 4 == border or x - 4 == border:
                        col = BEVEL_D
                    else:
                        col = BEVEL_L
                    # Corner diagonals
                    if abs((x - 4) - (y - 4)) <= 1 or abs((59 - x) - (y - 4)) <= 1:
                        col = CYAN_D
                elif border == 7:
                    col = CYAN_D if (fi % 2 == 0 or (x + y) % 3 != 0) else CYAN
                else:
                    # Deep abyssal shaft with dithered depth rings
                    col = dither_c(ABYSS2, ABYSS, min(1.0, (border - 7) / 14.0), x, y)
                im.putpixel((x, y), col)

        # Falling neon data streaks inside the pit (animated across 4 frames!)
        for sx, sy, slen, scol in streaks:
            y_anim = 13 + ((sy - 13 + fi * 9) % 36)
            for k in range(slen):
                yy = y_anim + k
                if 12 <= yy <= 51:
                    c = (240, 252, 255, 255) if k == slen - 1 else scol
                    px(im, sx, yy, c)
                    if k >= slen - 2:
                        px(im, sx + 1, yy, (scol[0], scol[1], scol[2], 140))

        add_outline(im, OUT)
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))

    out = os.path.join(SPRITES, "pit_cyber.png")
    sheet.save(out)
    print("Saved", out, sheet.size)


def build_spike_cyber():
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    OUT = (8, 12, 22, 255)
    BASE_D = (16, 30, 44, 255)
    BASE_L = (36, 68, 90, 255)
    HAZARD = (246, 168, 52, 255)
    HAZARD_D = (178, 96, 24, 255)
    CYAN = (72, 234, 255, 255)
    CYAN_D = (28, 146, 178, 255)
    CORE_D = (196, 64, 48, 255)
    CORE = (255, 118, 72, 255)
    TIP = (255, 222, 92, 255)
    WHITE = (255, 250, 220, 255)

    # 5 spikes (x_center, tip_y)
    spikes = [(11, 16), (22, 9), (32, 13), (43, 8), (53, 18)]

    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        # Hazard metallic base (y=46..58)
        for y in range(46, 58):
            for x in range(4, 60):
                if y in (46, 57) or x in (4, 59):
                    col = CYAN
                elif y == 47:
                    col = BASE_L
                else:
                    stripe = ((x + y) // 6) % 2 == 0
                    col = (HAZARD if y < 53 else HAZARD_D) if stripe else BASE_D
                im.putpixel((x, y), col)

        # 5 cyber spikes with pulsing plasma tips
        for si, (sx, tip_y) in enumerate(spikes):
            pulse = (fi + si) % 4
            base_y = 46
            h = base_y - tip_y
            for y in range(tip_y, base_y):
                t = (y - tip_y) / max(1.0, float(h))
                hw = max(1, int(round(t * 4.5)))
                for dx in range(-hw, hw + 1):
                    if abs(dx) == hw:
                        col = CYAN if t < 0.7 else CYAN_D
                    elif abs(dx) == hw - 1 and hw >= 2:
                        col = BASE_D
                    else:
                        if pulse == 0 and t < 0.35:
                            col = TIP
                        elif t < 0.45:
                            col = CORE
                        else:
                            col = CORE_D
                    px(im, sx + dx, y, col)
            # Glowing plasma orb at tip (pulsing per frame!)
            orb_r = 2 if pulse in (0, 1) else 1
            for dy in range(-orb_r, orb_r + 1):
                for dx in range(-orb_r, orb_r + 1):
                    if dx * dx + dy * dy <= orb_r * orb_r:
                        c = WHITE if (pulse == 0 and dx == 0 and dy == 0) else (TIP if dx * dx + dy * dy <= 1 else CORE)
                        px(im, sx + dx, tip_y - 1 + dy, c)

        add_outline(im, OUT)
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))

    out = os.path.join(SPRITES, "spike_cyber.png")
    sheet.save(out)
    print("Saved", out, sheet.size)


# ============================================================
# 6. RETRO SHADOW & ENTITY GLOW (shadow.png, entity_glow.png)
# ============================================================
def build_shadow_and_glow():
    # Crisp dithered retro 32-bit elliptical shadow (64x32 -> 128x64)
    sh = Image.new("RGBA", (64, 32), (0, 0, 0, 0))
    for y in range(32):
        for x in range(64):
            dx = (x - 31.5) / 28.0
            dy = (y - 15.5) / 12.0
            d = math.sqrt(dx * dx + dy * dy)
            if d < 0.62:
                sh.putpixel((x, y), (4, 6, 14, 215))
            elif d < 0.84:
                a = 150 if bayer(x, y) > (d - 0.62) / 0.22 else 75
                sh.putpixel((x, y), (4, 6, 14, a))
            elif d < 1.0:
                if bayer(x, y) > (d - 0.84) / 0.16:
                    sh.putpixel((x, y), (4, 6, 14, 70))
    sh.resize((128, 64), Image.Resampling.NEAREST).save(os.path.join(SPRITES, "shadow.png"))

    # Stepped 32-bit radial neon glow (64x64 -> 128x128)
    gl = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    for y in range(64):
        for x in range(64):
            dx = (x - 31.5) / 30.0
            dy = (y - 31.5) / 30.0
            d = math.sqrt(dx * dx + dy * dy)
            if d < 1.0:
                fall = (1.0 - d) ** 2.1
                # Subtle retro banding
                stepped = round(fall * 6.0) / 6.0
                a = clamp(stepped * 220)
                if a > 0:
                    gl.putpixel((x, y), (255, 255, 255, a))
    gl.resize((128, 128), Image.Resampling.NEAREST).save(os.path.join(SPRITES, "entity_glow.png"))
    print("Saved shadow.png and entity_glow.png")


# ============================================================
# 7. RETRO 32-BIT MENU BACKGROUND (menu_background.png) — 480x270 x4 -> 1920x1080
# Preserves exact cyber corridor, magenta/cyan rails, server bays, and 4 elemental emblems!
# ============================================================
def build_menu_background():
    W, H = 480, 270
    im = Image.new("RGBA", (W, H), (4, 10, 18, 255))
    d = ImageDraw.Draw(im)

    BG_TOP = (3, 9, 17, 255)
    BG_MID = (7, 22, 34, 255)
    WALL_D = (8, 24, 36, 255)
    WALL_L = (14, 40, 56, 255)
    GRID_D = (14, 68, 90, 255)
    CYAN = (58, 228, 252, 255)
    CYAN_HI = (176, 250, 255, 255)
    MAG = (224, 72, 255, 255)
    MAG_D = (118, 30, 152, 255)

    # Sky/ceiling + atmospheric Bayer gradient
    for y in range(H):
        t = y / float(H)
        for x in range(W):
            col = dither_c(BG_TOP, BG_MID, min(1.0, abs(t - 0.55) * 1.4), x, y)
            # Subtle 32-bit scanline depth every 3px
            if y % 3 == 0:
                col = (max(0, col[0] - 2), max(0, col[1] - 3), max(0, col[2] - 4), 255)
            im.putpixel((x, y), col)

    # Perspective corridor walls (left & right server racks)
    vp_x, vp_y = 240, 138
    # Left wall trapezoid
    d.polygon([(0, 0), (144, 66), (144, 198), (0, 270)], fill=WALL_D)
    # Right wall trapezoid
    d.polygon([(W - 1, 0), (336, 66), (336, 198), (W - 1, 270)], fill=WALL_D)

    # Server bay ribs & LED vents on both walls
    for i in range(6):
        t = i / 5.0
        lx = int(16 + t * 124)
        rx = W - 1 - lx
        top_y = int(t * 64)
        bot_y = int(H - 1 - t * 72)
        d.line([(lx, top_y), (lx, bot_y)], fill=GRID_D, width=1)
        d.line([(rx, top_y), (rx, bot_y)], fill=GRID_D, width=1)
        if i < 5:
            mid_lx = lx + int((140 - lx) * 0.14)
            mid_rx = W - 1 - mid_lx
            for vent in range(3):
                vy = 114 + vent * 5
                vw = max(3, 12 - i * 2)
                d.line([(mid_lx - vw // 2, vy), (mid_lx + vw // 2, vy)], fill=WALL_L, width=1)
                d.line([(mid_rx - vw // 2, vy), (mid_rx + vw // 2, vy)], fill=WALL_L, width=1)
            # Glowing server LED dot
            led_c = CYAN if i % 2 == 0 else MAG
            d.rectangle([mid_lx - 1, 134, mid_lx + 1, 136], fill=led_c)
            d.rectangle([mid_rx - 1, 134, mid_rx + 1, 136], fill=led_c)

    # Ceiling conduit lines
    for cy in (8, 18, 28, 38):
        d.line([(0, cy), (W - 1, cy)], fill=GRID_D, width=1)

    # Perspective floor grid
    for gy in (200, 210, 222, 236, 252, 266):
        d.line([(0, gy), (W - 1, gy)], fill=GRID_D, width=1)
    for gx in range(-220, 260, 44):
        d.line([(vp_x + gx // 3, 198), (vp_x + gx, H - 1)], fill=GRID_D, width=1)

    # Iconic neon magenta (left) & cyan (right) floor power rails!
    d.line([(142, 198), (74, H - 1)], fill=MAG_D, width=3)
    d.line([(142, 198), (74, H - 1)], fill=MAG, width=1)
    d.line([(338, 198), (406, H - 1)], fill=GRID_D, width=3)
    d.line([(338, 198), (406, H - 1)], fill=CYAN, width=1)

    # Vertical hanging energy cables for emblems
    d.line([(58, 0), (58, 92)], fill=CYAN, width=1)
    d.line([(422, 0), (422, 92)], fill=CYAN, width=1)

    # 4 Elemental Emblems (pixel-art glowing cyber runes!)
    # 1. Fire (top-left orange triangle)
    fx, fy = 58, 114
    d.polygon([(fx, fy - 14), (fx + 13, fy + 10), (fx - 13, fy + 10)], outline=(255, 136, 44, 255), fill=(72, 26, 12, 255))
    d.polygon([(fx, fy - 8), (fx + 7, fy + 6), (fx - 7, fy + 6)], fill=(230, 96, 28, 255))
    d.polygon([(fx, fy - 3), (fx + 3, fy + 4), (fx - 3, fy + 4)], fill=(255, 208, 96, 255))

    # 2. Wind (bottom-left mint concentric arcs)
    wx, wy = 58, 188
    for r, col in ((14, (58, 224, 168, 255)), (10, (124, 255, 208, 255)), (6, (58, 224, 168, 255))):
        for a_deg in range(-120, 155, 4):
            a = math.radians(a_deg)
            px(im, int(round(wx + math.cos(a) * r)), int(round(wy + math.sin(a) * r)), col)

    # 3. Ice (top-right cyan hexagon with crystal cross)
    ix, iy = 422, 114
    hex_pts = [(int(round(ix + math.cos(math.radians(60 * k - 30)) * 14)),
                int(round(iy + math.sin(math.radians(60 * k - 30)) * 14))) for k in range(6)]
    d.polygon(hex_pts, fill=(14, 48, 72, 255), outline=(112, 224, 255, 255))
    d.line([(ix - 8, iy), (ix + 8, iy)], fill=CYAN_HI, width=1)
    d.line([(ix, iy - 8), (ix, iy + 8)], fill=CYAN_HI, width=1)
    d.rectangle([ix - 1, iy - 1, ix + 1, iy + 1], fill=(240, 252, 255, 255))

    # 4. Earth (bottom-right emerald diamond)
    ex, ey = 422, 188
    d.polygon([(ex, ey - 14), (ex + 12, ey), (ex, ey + 14), (ex - 12, ey)],
              fill=(18, 56, 36, 255), outline=(112, 232, 112, 255))
    d.polygon([(ex, ey - 8), (ex + 6, ey), (ex, ey + 8), (ex - 6, ey)],
              fill=(54, 152, 78, 255))
    d.line([(ex - 5, ey), (ex + 5, ey)], fill=(190, 255, 168, 255), width=1)

    # Central dark holographic display bezel with retro corner brackets
    bx0, by0, bx1, by1 = 144, 30, 336, 238
    d.rectangle([bx0, by0, bx1, by1], fill=(5, 13, 21, 255), outline=(28, 128, 154, 255))
    # Subtle scanlines inside center display
    for y in range(by0 + 2, by1, 4):
        d.line([(bx0 + 2, y), (bx1 - 2, y)], fill=(8, 18, 28, 255), width=1)
    # Glowing L-shaped corner brackets
    bl = 16
    for (cx0, cy0, dx, dy) in ((bx0, by0, 1, 1), (bx1, by0, -1, 1), (bx0, by1, 1, -1), (bx1, by1, -1, -1)):
        d.line([(cx0, cy0), (cx0 + dx * bl, cy0)], fill=CYAN_HI, width=2)
        d.line([(cx0, cy0), (cx0, cy0 + dy * bl)], fill=CYAN_HI, width=2)

    # Pixel dust motes
    rng = random.Random(77)
    for _ in range(42):
        mx = rng.randint(10, W - 11)
        my = rng.randint(10, H - 11)
        if bx0 < mx < bx1 and by0 < my < by1:
            continue
        px(im, mx, my, CYAN if rng.random() < 0.7 else MAG)

    big = im.resize((1920, 1080), Image.Resampling.NEAREST)
    out = os.path.join(SPRITES, "menu_background.png")
    big.save(out)
    print("Saved", out, big.size)


if __name__ == "__main__":
    build_player_sheet()
    build_sword()
    build_cyber_floor()
    build_cyber_wall()
    build_rock_cyber()
    build_pit_cyber()
    build_spike_cyber()
    build_shadow_and_glow()
    build_menu_background()
    print("ALL CORE RETRO 32-BIT SPRITES GENERATED!")
