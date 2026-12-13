# -*- coding: utf-8 -*-
"""Generate retro 32-bit sprites for Player 2:
  - sprites/GlavGeroi2.png (384x320, 5 animation rows x up to 6 frames of 64x64):
      Row 0: idle (4)
      Row 1: walk (6)
      Row 2: attack (4)
      Row 3: dash (3)
      Row 4: hurt (2)
    Red armored cyber-square hero with a glowing energy hole in the center.
  - sprites/Axe.png (20x44):
    Retro 32-bit cyber battle-axe matching Sword.png's 44px height and handle alignment.
"""
import math
import os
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


def dither_c(c1, c2, t, x, y):
    return c2 if t > bayer(x, y) else c1


def px(im, x, y, col):
    x, y = int(round(x)), int(round(y))
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), col)


def fill_rect(im, x0, y0, x1, y1, col):
    for y in range(int(round(y0)), int(round(y1))):
        for x in range(int(round(x0)), int(round(x1))):
            px(im, x, y, col)


def add_outline(im, col=(24, 8, 14, 255)):
    w, h = im.size
    src = im.copy()
    sp = src.load()
    dp = im.load()
    for y in range(h):
        for x in range(w):
            if sp[x, y][3] > 0:
                continue
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and sp[nx, ny][3] > 180:
                    dp[x, y] = col
                    break


def draw_player2_frame(anim, fi):
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))

    # Animation motion parameters matching Player 1
    bob = 0.0
    lean_x = 0.0
    sq_x = 1.0
    sq_y = 1.0
    l_leg = 0.0
    r_leg = 0.0
    glow_boost = 0.65

    if anim == "idle":
        t = fi * (math.tau / 4.0)
        bob = -0.8 * math.sin(t)
        glow_boost = 0.65 + 0.25 * math.sin(t)
    elif anim == "walk":
        t = fi * (math.tau / 6.0)
        bob = -1.4 * abs(math.sin(t))
        l_leg = 2.0 * math.sin(t)
        r_leg = -2.0 * math.sin(t)
        sq_x = 1.0 + 0.05 * math.cos(t * 2.0)
        sq_y = 1.0 - 0.05 * math.cos(t * 2.0)
    elif anim == "attack":
        lean_x = (-1.5, 2.5, 1.5, 0.0)[fi]
        sq_x = (0.92, 1.12, 1.06, 1.0)[fi]
        sq_y = (1.06, 0.90, 0.96, 1.0)[fi]
        glow_boost = (0.8, 1.0, 0.9, 0.7)[fi]
    elif anim == "dash":
        lean_x = 2.5
        sq_x = 1.18
        sq_y = 0.84
        glow_boost = 1.0
    elif anim == "hurt":
        lean_x = -2.0 if fi == 0 else 1.5
        sq_x = 0.88
        sq_y = 1.12
        glow_boost = 0.4

    cx = 16.0 + lean_x
    cy = 15.0 + bob

    # Ground shadow
    for dx in range(-7, 8):
        px(im, 16 + dx, 29, (10, 6, 12, 95))

    # Animated cyber boots underneath
    lx = int(round(cx - 4 + l_leg * 0.5))
    ly = int(round(24 + max(0.0, l_leg)))
    rx = int(round(cx + 2 + r_leg * 0.5))
    ry = int(round(24 + max(0.0, r_leg)))
    fill_rect(im, lx, ly, lx + 3, ly + 4, (74, 24, 34, 255))
    fill_rect(im, lx, ly, lx + 3, ly + 1, (148, 48, 60, 255))
    fill_rect(im, rx, ry, rx + 3, ry + 4, (74, 24, 34, 255))
    fill_rect(im, rx, ry, rx + 3, ry + 1, (148, 48, 60, 255))

    # Red cyber-square torso body with beveled corners & Bayer dithering
    hw = int(round(8.5 * sq_x))
    hh = int(round(8.5 * sq_y))
    x0 = int(round(cx - hw))
    x1 = int(round(cx + hw))
    y0 = int(round(cy - hh))
    y1 = int(round(cy + hh))

    RED_DEEP = (102, 16, 28, 255)
    RED_DARK = (158, 24, 42, 255)
    RED_MID = (218, 38, 56, 255)
    RED_LIGHT = (252, 92, 96, 255)
    GOLD = (248, 198, 64, 255)
    GOLD_D = (164, 102, 24, 255)

    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            # Cut 1px chamfer on the 4 outer corners for sleek 32-bit silhouette
            if (x == x0 or x == x1) and (y == y0 or y == y1):
                continue
            u = (x - x0) / max(1.0, float(x1 - x0))
            v = (y - y0) / max(1.0, float(y1 - y0))
            if y <= y0 + 1 or x <= x0 + 1:
                col = RED_LIGHT
            elif y >= y1 - 1 or x >= x1 - 1:
                col = RED_DEEP
            elif u + v < 0.85:
                col = dither_c(RED_MID, RED_LIGHT, max(0.0, 0.85 - (u + v)), x, y)
            elif u + v < 1.35:
                col = dither_c(RED_DARK, RED_MID, 1.35 - (u + v), x, y)
            else:
                col = dither_c(RED_DEEP, RED_DARK, max(0.0, 1.85 - (u + v)), x, y)
            px(im, x, y, col)

    # Golden armored shoulder corner brackets
    px(im, x0 + 1, y0 + 1, GOLD)
    px(im, x0 + 2, y0 + 1, GOLD)
    px(im, x0 + 1, y0 + 2, GOLD_D)
    px(im, x1 - 1, y0 + 1, GOLD)
    px(im, x1 - 2, y0 + 1, GOLD)
    px(im, x1 - 1, y0 + 2, GOLD_D)

    # Dash afterimage sparks
    if anim == "dash":
        for dy in (-4, 0, 4):
            px(im, x0 - 2 - (fi % 2), int(cy) + dy, (255, 168, 64, 210))
            px(im, x0 - 4, int(cy) + dy, (255, 86, 64, 140))

    add_outline(im, (28, 8, 14, 255))

    # Glowing hole in the exact center of the red square!
    hcx = int(round(cx))
    hcy = int(round(cy))
    # Dark inner rim of the square hole
    fill_rect(im, hcx - 3, hcy - 3, hcx + 4, hcy + 4, (36, 10, 18, 255))
    # Radiant glowing amber/gold/white core inside the hole
    rim_col = (255, 162, 48, 255) if glow_boost < 0.85 else (255, 224, 96, 255)
    fill_rect(im, hcx - 2, hcy - 2, hcx + 3, hcy + 3, rim_col)
    fill_rect(im, hcx - 1, hcy - 1, hcx + 2, hcy + 2, (255, 252, 226, 255))
    px(im, hcx, hcy, (255, 255, 255, 255))

    return im.resize((64, 64), Image.NEAREST)


def build_player2_sheet():
    sheet = Image.new("RGBA", (64 * 6, 64 * 5), (0, 0, 0, 0))
    rows = [("idle", 4), ("walk", 6), ("attack", 4), ("dash", 3), ("hurt", 2)]
    for r_idx, (anim, count) in enumerate(rows):
        for f_idx in range(count):
            frame = draw_player2_frame(anim, f_idx)
            sheet.paste(frame, (f_idx * 64, r_idx * 64))
    out = os.path.join(SPRITES, "GlavGeroi2.png")
    sheet.save(out)
    print(f"Saved {out} {sheet.size}")


def build_axe_sprite():
    """Retro 32-bit cyber battle-axe (20x44, vertical with handle at bottom)."""
    im = Image.new("RGBA", (20, 44), (0, 0, 0, 0))
    # Wooden/dark-steel shaft running vertically at x = 8..11
    fill_rect(im, 8, 8, 12, 42, (86, 46, 36, 255))
    fill_rect(im, 9, 8, 11, 42, (134, 76, 54, 255))
    # Pommel cap & grip wraps
    fill_rect(im, 7, 39, 13, 43, (238, 186, 52, 255))
    fill_rect(im, 8, 40, 11, 42, (255, 238, 146, 255))
    for gy in (28, 32, 36):
        fill_rect(im, 8, gy, 12, gy + 2, (48, 26, 26, 255))

    # Top spear-spike finial
    d = ImageDraw.Draw(im)
    d.polygon([(10, 2), (13, 8), (7, 8)], fill=(214, 228, 242, 255))
    px(im, 10, 4, (255, 255, 255, 255))

    # Double-bit cyber battle-axe blades (left and right of shaft, y = 7..22)
    # Right main blade
    d.polygon([(11, 9), (18, 6), (19, 14), (18, 22), (11, 19)], fill=(138, 154, 174, 255))
    d.polygon([(12, 10), (16, 8), (17, 14), (16, 20), (12, 18)], fill=(192, 208, 226, 255))
    # Glowing heated plasma cutting edge on right blade
    for y in range(7, 22):
        px(im, 18, y, (255, 112, 36, 255))
        px(im, 17, y, (255, 212, 92, 255))

    # Left counter-blade
    d.polygon([(8, 10), (2, 8), (1, 14), (2, 20), (8, 18)], fill=(118, 134, 154, 255))
    d.polygon([(7, 11), (4, 10), (3, 14), (4, 18), (7, 17)], fill=(168, 186, 206, 255))
    for y in range(9, 20):
        px(im, 2, y, (255, 112, 36, 255))
        px(im, 3, y, (255, 212, 92, 255))

    # Central crimson-gold collar around axe head
    fill_rect(im, 7, 11, 13, 17, (198, 36, 54, 255))
    fill_rect(im, 8, 12, 12, 16, (248, 198, 64, 255))
    fill_rect(im, 9, 13, 11, 15, (255, 252, 210, 255))

    add_outline(im, (22, 10, 16, 255))
    out = os.path.join(SPRITES, "Axe.png")
    im.save(out)
    print(f"Saved {out} {im.size}")


def main():
    os.makedirs(SPRITES, exist_ok=True)
    build_player2_sheet()
    build_axe_sprite()


if __name__ == "__main__":
    main()
