# -*- coding: utf-8 -*-
"""Generate 10 retro 32-bit 32x32 pixel art item sprites in sprites/items/:
  Rarity 1: battery.png, iron_plate.png
  Rarity 2: vampire_fang.png, long_cable.png, overclock_paste.png
  Rarity 3: blood_chip.png, cryo_core.png, surge_coil.png
  Rarity 4: quantum_heart.png, vampiric_crown.png
"""
import math
import os
from PIL import Image, ImageDraw

ROOT = r"E:\ill-try"
OUT_DIR = os.path.join(ROOT, "sprites", "items")


def px(im, x, y, col):
    x, y = int(round(x)), int(round(y))
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), col)


def fill_rect(im, x0, y0, x1, y1, col):
    for y in range(int(y0), int(y1)):
        for x in range(int(x0), int(x1)):
            px(im, x, y, col)


def add_outline(im, col=(14, 12, 22, 255)):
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


def save_item(name, fn):
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    fn(im)
    add_outline(im)
    path = os.path.join(OUT_DIR, f"{name}.png")
    im.save(path)
    print(f"Saved {name}.png")


def draw_battery(im):
    fill_rect(im, 13, 4, 19, 7, (198, 212, 224, 255))
    fill_rect(im, 14, 4, 17, 7, (242, 248, 255, 255))
    fill_rect(im, 9, 7, 23, 27, (36, 168, 92, 255))
    fill_rect(im, 9, 7, 23, 12, (238, 186, 48, 255))
    fill_rect(im, 10, 8, 13, 26, (94, 228, 142, 255))
    fill_rect(im, 10, 8, 13, 12, (255, 234, 122, 255))
    fill_rect(im, 19, 7, 23, 27, (20, 108, 62, 255))
    # Lightning bolt icon
    for x, y in ((16, 13), (15, 14), (14, 15), (15, 16), (16, 16), (17, 16), (16, 17), (15, 18), (14, 19), (15, 20)):
        px(im, x, y, (255, 246, 132, 255))


def draw_iron_plate(im):
    fill_rect(im, 6, 6, 26, 26, (124, 142, 162, 255))
    fill_rect(im, 6, 6, 26, 9, (206, 220, 236, 255))
    fill_rect(im, 6, 6, 9, 26, (176, 194, 212, 255))
    fill_rect(im, 6, 23, 26, 26, (66, 78, 96, 255))
    fill_rect(im, 23, 6, 26, 26, (78, 92, 112, 255))
    # Diagonal sheen
    for k in range(10):
        px(im, 10 + k, 20 - k, (226, 238, 252, 255))
        px(im, 11 + k, 20 - k, (186, 204, 224, 255))
    # 4 corner rivets
    for rx, ry in ((9, 9), (21, 9), (9, 21), (21, 21)):
        fill_rect(im, rx, ry, rx + 2, ry + 2, (48, 56, 72, 255))
        px(im, rx, ry, (230, 242, 255, 255))


def draw_vampire_fang(im):
    d = ImageDraw.Draw(im)
    d.polygon([(9, 6), (22, 6), (20, 17), (15, 25), (12, 21), (10, 14)], fill=(236, 232, 224, 255))
    d.polygon([(11, 7), (15, 7), (14, 20), (11, 14)], fill=(255, 252, 246, 255))
    d.polygon([(18, 7), (22, 7), (20, 17), (16, 23)], fill=(182, 172, 168, 255))
    # Glowing crimson blood tip + falling drop
    d.polygon([(13, 19), (18, 19), (15, 26)], fill=(224, 28, 52, 255))
    px(im, 14, 21, (255, 112, 128, 255))
    fill_rect(im, 14, 27, 17, 30, (238, 36, 60, 255))
    px(im, 15, 28, (255, 160, 172, 255))


def draw_long_cable(im):
    # Coiled cyan cable loops
    for ang_deg in range(0, 360, 4):
        ang = math.radians(ang_deg)
        for r in (6.5, 7.5, 8.5):
            x = 15.5 + math.cos(ang) * r
            y = 16.5 + math.sin(ang) * r * 0.72
            c = (48, 224, 248, 255) if r == 7.5 else (18, 134, 176, 255)
            px(im, x, y, c)
    # Twin gold plugs at top & bottom-right
    fill_rect(im, 6, 7, 12, 12, (244, 196, 54, 255))
    fill_rect(im, 4, 8, 6, 11, (255, 242, 152, 255))
    fill_rect(im, 20, 20, 26, 25, (244, 196, 54, 255))
    fill_rect(im, 26, 21, 28, 24, (255, 242, 152, 255))


def draw_overclock_paste(im):
    # Diagonal thermal syringe
    for i in range(14):
        x = 9 + i
        y = 22 - i
        fill_rect(im, x - 2, y - 2, x + 3, y + 3, (176, 192, 210, 255))
        if 3 <= i <= 10:
            fill_rect(im, x - 1, y - 1, x + 2, y + 2, (255, 126, 36, 255))
            px(im, x, y - 1, (255, 224, 108, 255))
    # Plunger & nozzle
    fill_rect(im, 21, 5, 26, 10, (255, 178, 48, 255))
    fill_rect(im, 5, 23, 9, 27, (112, 128, 146, 255))


def draw_blood_chip(im):
    # Gold IC pins on all 4 sides
    for p in (9, 13, 17, 21):
        fill_rect(im, p, 4, p + 2, 8, (244, 196, 54, 255))
        fill_rect(im, p, 24, p + 2, 28, (244, 196, 54, 255))
        fill_rect(im, 4, p, 8, p + 2, (244, 196, 54, 255))
        fill_rect(im, 24, p, 28, p + 2, (244, 196, 54, 255))
    # Obsidian chip body
    fill_rect(im, 7, 7, 25, 25, (28, 22, 34, 255))
    fill_rect(im, 8, 8, 24, 24, (46, 34, 52, 255))
    # Glowing crimson heart core
    d = ImageDraw.Draw(im)
    d.polygon([(11, 13), (14, 11), (16, 13), (18, 11), (21, 13), (21, 16), (16, 21), (11, 16)], fill=(238, 34, 68, 255))
    px(im, 13, 13, (255, 166, 184, 255))
    px(im, 14, 14, (255, 112, 136, 255))


def draw_cryo_core(im):
    # Silver outer ring
    for ang_deg in range(0, 360, 5):
        ang = math.radians(ang_deg)
        px(im, 15.5 + math.cos(ang) * 10.5, 15.5 + math.sin(ang) * 10.5, (186, 212, 232, 255))
    # Faceted ice diamond
    d = ImageDraw.Draw(im)
    d.polygon([(16, 5), (25, 16), (16, 27), (7, 16)], fill=(66, 196, 255, 255))
    d.polygon([(16, 5), (16, 16), (7, 16)], fill=(196, 246, 255, 255))
    d.polygon([(16, 16), (25, 16), (16, 27)], fill=(28, 122, 206, 255))
    fill_rect(im, 14, 14, 18, 18, (244, 252, 255, 255))


def draw_surge_coil(im):
    # Base & top sphere
    fill_rect(im, 9, 23, 23, 27, (84, 98, 118, 255))
    fill_rect(im, 12, 11, 20, 23, (198, 112, 42, 255))
    for cy in (13, 16, 19, 21):
        fill_rect(im, 11, cy, 21, cy + 2, (244, 166, 68, 255))
    fill_rect(im, 12, 6, 20, 11, (192, 224, 246, 255))
    fill_rect(im, 14, 7, 17, 9, (255, 255, 255, 255))
    # Electric arcs
    for x, y in ((7, 8), (8, 9), (9, 8), (10, 9), (22, 9), (23, 8), (24, 9), (25, 8)):
        px(im, x, y, (88, 244, 255, 255))


def draw_quantum_heart(im):
    d = ImageDraw.Draw(im)
    d.polygon([(8, 11), (12, 7), (16, 11), (20, 7), (24, 11), (24, 17), (16, 26), (8, 17)], fill=(238, 62, 176, 255))
    d.polygon([(9, 11), (12, 8), (16, 12), (16, 24), (9, 16)], fill=(255, 128, 214, 255))
    fill_rect(im, 14, 13, 18, 17, (255, 242, 128, 255))
    # Orbiting cyan quantum ring
    for ang_deg in range(0, 360, 8):
        ang = math.radians(ang_deg)
        rx = 16 + math.cos(ang) * 12.0
        ry = 16 + math.sin(ang) * 5.0
        px(im, rx, ry, (88, 248, 255, 255))


def draw_vampiric_crown(im):
    d = ImageDraw.Draw(im)
    d.polygon([(5, 24), (5, 11), (10, 16), (16, 7), (22, 16), (27, 11), (27, 24)], fill=(244, 192, 46, 255))
    fill_rect(im, 6, 20, 26, 24, (196, 132, 24, 255))
    # Gloss & ruby jewels
    px(im, 16, 9, (255, 248, 180, 255))
    for jx in (9, 16, 23):
        fill_rect(im, jx - 1, 18, jx + 2, 22, (232, 28, 56, 255))
        px(im, jx, 19, (255, 152, 168, 255))


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    save_item("battery", draw_battery)
    save_item("iron_plate", draw_iron_plate)
    save_item("vampire_fang", draw_vampire_fang)
    save_item("long_cable", draw_long_cable)
    save_item("overclock_paste", draw_overclock_paste)
    save_item("blood_chip", draw_blood_chip)
    save_item("cryo_core", draw_cryo_core)
    save_item("surge_coil", draw_surge_coil)
    save_item("quantum_heart", draw_quantum_heart)
    save_item("vampiric_crown", draw_vampiric_crown)
    print("ALL 10 NEW ITEM SPRITES GENERATED!")


if __name__ == "__main__":
    main()
