# -*- coding: utf-8 -*-
"""Generate retro 32-bit pixel-art environment & obstacle sprites for:
- Floor 2: "Motherboard" (emerald PCB tiles, gold-pin connector walls, IC chip rock,
  cooling fan pit, gold pin-header spikes, Capacitor pylon, Bus Conduit hazard)
- Floor 3: "Desktop" (retro Cyber-OS desktop grid, window titlebar walls, error-dialog
  rock, recycle-void pit, malware-X spikes, Firewall block, BSOD Glitch Tile hazard)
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


def dither_c(c1, c2, t, x, y):
    return c2 if t > bayer(x, y) else c1


def px(im, x, y, col):
    if 0 <= x < im.width and 0 <= y < im.height:
        if len(col) == 3:
            col = (col[0], col[1], col[2], 255)
        if col[3] == 255:
            im.putpixel((x, y), col)
        elif col[3] > 0:
            bg = im.getpixel((x, y))
            a = col[3] / 255.0
            ba = bg[3] / 255.0
            oa = a + ba * (1.0 - a)
            if oa > 0:
                r = (col[0] * a + bg[0] * ba * (1.0 - a)) / oa
                g = (col[1] * a + bg[1] * ba * (1.0 - a)) / oa
                b = (col[2] * a + bg[2] * ba * (1.0 - a)) / oa
                im.putpixel((x, y), (clamp(r), clamp(g), clamp(b), clamp(oa * 255)))


def add_outline(im, out_c=(8, 12, 18, 255)):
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
                    dp[x, y] = out_c
                    break


# ============================================================
# FLOOR 2: MOTHERBOARD
# ============================================================
def build_floor_f2():
    tw, th = 32, 32
    cols, rows = 15, 9
    small = Image.new("RGBA", (tw * cols, th * rows), (0, 0, 0, 255))
    rng = random.Random(20262)

    PCB_DEEP = (5, 22, 17, 255)
    PCB_DARK = (9, 34, 25, 255)
    PCB_MID = (14, 48, 34, 255)
    PCB_HI = (22, 68, 48, 255)
    TRACE = (26, 98, 66, 255)
    TRACE_BRIGHT = (46, 168, 108, 255)
    GOLD_D = (138, 96, 28, 255)
    GOLD = (228, 178, 56, 255)
    GOLD_HI = (255, 234, 138, 255)
    SMD_BODY = (18, 22, 26, 255)

    for ty in range(rows):
        for tx in range(cols):
            ox, oy = tx * tw, ty * th
            var = rng.randint(0, 6)
            for y in range(th):
                for x in range(tw):
                    if x == 0 or y == 0:
                        col = PCB_DEEP
                    elif x == 1 or y == 1:
                        col = PCB_HI
                    elif x == tw - 1 or y == th - 1:
                        col = PCB_DEEP
                    else:
                        t = ((x * 0.7 + y * 0.5) / 38.0) * 0.45
                        col = dither_c(PCB_MID, PCB_DARK, t, x, y)
                        # Fine fiberglass weave texture
                        if (x + y) % 8 == 0 and 4 <= x <= 27 and 4 <= y <= 27:
                            col = PCB_DARK
                    small.putpixel((ox + x, oy + y), col)

            # Copper bus traces running across PCB tiles
            if var in (0, 1, 2):
                for x in range(2, 30):
                    small.putpixel((ox + x, oy + 10), TRACE)
                    small.putpixel((ox + x, oy + 22), TRACE)
                if var == 0:
                    for x in range(8, 24):
                        small.putpixel((ox + x, oy + 16), TRACE_BRIGHT)
            elif var in (3, 4):
                for y in range(2, 30):
                    small.putpixel((ox + 10, oy + y), TRACE)
                    small.putpixel((ox + 22, oy + y), TRACE)
            else:
                # 45-degree classic PCB trace bend
                for k in range(2, 14):
                    small.putpixel((ox + k, oy + 14), TRACE)
                for k in range(8):
                    small.putpixel((ox + 14 + k, oy + 14 + k), TRACE_BRIGHT)
                for k in range(22, 30):
                    small.putpixel((ox + k, oy + 22), TRACE)

            # Gold-plated solder vias at corners & trace ends
            for vx, vy in ((4, 4), (27, 4), (4, 27), (27, 27)):
                small.putpixel((ox + vx, oy + vy), GOLD_D)
            if var in (0, 3, 5):
                vx, vy = 16, 16
                for dy in (-2, -1, 0, 1, 2):
                    for dx in (-2, -1, 0, 1, 2):
                        d2 = dx * dx + dy * dy
                        if d2 <= 5:
                            c = PCB_DEEP if d2 <= 1 else (GOLD if dy <= 0 else GOLD_D)
                            small.putpixel((ox + vx + dx, oy + vy + dy), c)
                small.putpixel((ox + vx - 1, oy + vy - 1), GOLD_HI)
            elif var == 2:
                # Tiny SMD resistor/capacitor component printed on board
                for dy in range(-2, 3):
                    for dx in range(-4, 5):
                        c = GOLD if abs(dx) >= 3 else SMD_BODY
                        small.putpixel((ox + 16 + dx, oy + 16 + dy), c)

    small.resize((960, 576), Image.Resampling.NEAREST).save(os.path.join(SPRITES, "cyber_floor_f2.png"))
    print("Saved cyber_floor_f2.png")


def build_wall_f2():
    im = Image.new("RGBA", (512, 16), (0, 0, 0, 255))
    OUT = (5, 16, 12, 255)
    PCB_D = (10, 34, 24, 255)
    PCB_M = (18, 56, 40, 255)
    GOLD_D = (146, 98, 26, 255)
    GOLD = (238, 190, 62, 255)
    GOLD_HI = (255, 240, 164, 255)
    LED_G = (76, 255, 146, 255)

    for seg in range(8):
        ox = seg * 64
        for y in range(16):
            for x in range(64):
                if y == 0:
                    col = GOLD_HI if (x % 8 in (2, 3, 4)) else GOLD
                elif y == 1:
                    col = GOLD_D
                elif y in (2, 15):
                    col = OUT
                elif y == 14:
                    col = GOLD_D if (x % 4 < 2) else PCB_D
                else:
                    col = dither_c(PCB_M, PCB_D, (y - 3) / 10.0, x, y)
                im.putpixel((ox + x, y), col)
        # Gold PCIe edge-connector teeth
        for px_i in range(6, 58, 6):
            for y in range(5, 12):
                im.putpixel((ox + px_i, y), GOLD if y < 9 else GOLD_D)
                im.putpixel((ox + px_i + 1, y), GOLD_HI if y == 5 else GOLD)
        # Status LED center
        for dy in (-1, 0, 1):
            for dx in (-2, -1, 0, 1, 2):
                im.putpixel((ox + 32 + dx, 8 + dy), LED_G if abs(dx) <= 1 else OUT)
    im.save(os.path.join(SPRITES, "cyber_wall_f2.png"))
    print("Saved cyber_wall_f2.png")


def build_obstacles_f2():
    # 1. rock_f2.png (4f 512x128) — QFP Microchip IC Monolith
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Metallic silver IC pins on all 4 sides
        for p in range(15, 50, 6):
            d.rectangle([p, 5, p + 2, 12], fill=(190, 214, 224, 255))
            d.rectangle([p, 51, p + 2, 58], fill=(138, 162, 174, 255))
            d.rectangle([5, p, 12, p + 2], fill=(190, 214, 224, 255))
            d.rectangle([51, p, 58, p + 2], fill=(138, 162, 174, 255))
        # Black beveled IC package
        d.rectangle([11, 11, 52, 52], fill=(20, 26, 32, 255), outline=(64, 84, 96, 255))
        d.rectangle([14, 14, 49, 49], fill=(28, 36, 44, 255))
        d.line([(14, 14), (49, 14)], fill=(76, 98, 112, 255))
        # Pin-1 notch dot
        d.ellipse([17, 17, 22, 22], fill=(238, 190, 62, 255))
        # Pulsing emerald-gold die traces
        tc = (92, 255, 168, 255) if fi in (1, 2) else (36, 176, 112, 255)
        d.rectangle([25, 25, 39, 39], fill=(12, 58, 42, 255), outline=tc)
        d.rectangle([29, 29, 35, 35], fill=(255, 218, 86, 255) if fi == 1 else (76, 242, 152, 255))
        d.line([(32, 16), (32, 25)], fill=tc, width=2)
        d.line([(32, 39), (32, 48)], fill=tc, width=2)
        d.line([(16, 32), (25, 32)], fill=tc, width=2)
        d.line([(39, 32), (48, 32)], fill=tc, width=2)
        add_outline(im, (6, 10, 14, 255))
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))
    sheet.save(os.path.join(SPRITES, "rock_f2.png"))

    # 2. pit_f2.png (4f 512x128) — Spinning Motherboard Cooling Fan Vent Pit
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.rectangle([5, 5, 58, 58], fill=(16, 46, 34, 255), outline=(228, 178, 56, 255))
        d.ellipse([9, 9, 54, 54], fill=(4, 10, 10, 255), outline=(48, 178, 116, 255))
        # 5 rotating fan blades inside dark shaft
        base_a = fi * (math.tau / 20.0)
        for bi in range(5):
            a = base_a + bi * (math.tau / 5.0)
            p1 = (32 + math.cos(a) * 6, 32 + math.sin(a) * 6)
            p2 = (32 + math.cos(a + 0.35) * 20, 32 + math.sin(a + 0.35) * 20)
            p3 = (32 + math.cos(a - 0.12) * 20, 32 + math.sin(a - 0.12) * 20)
            d.polygon([p1, p2, p3], fill=(18, 42, 36, 255), outline=(36, 92, 68, 255))
        d.ellipse([26, 26, 37, 37], fill=(24, 34, 38, 255), outline=(228, 178, 56, 255))
        # Corner mounting screws
        for sx, sy in ((9, 9), (54, 9), (9, 54), (54, 54)):
            d.rectangle([sx - 2, sy - 2, sx + 2, sy + 2], fill=(228, 178, 56, 255))
        add_outline(im, (4, 10, 8, 255))
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))
    sheet.save(os.path.join(SPRITES, "pit_f2.png"))

    # 3. spike_f2.png (4f 512x128) — Gold Pin-Header Spikes with Emerald/Gold Arcs
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    pins = [(12, 16), (22, 10), (32, 13), (42, 9), (52, 17)]
    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Black plastic pin-header base with green PCB trim
        d.rectangle([5, 45, 58, 57], fill=(22, 26, 32, 255), outline=(66, 224, 144, 255))
        for x in range(8, 56, 8):
            d.rectangle([x, 48, x + 3, 54], fill=(14, 48, 36, 255))
        for si, (sx, ty) in enumerate(pins):
            hot = (fi + si) % 4 == 0
            d.polygon([(sx - 3, 45), (sx, ty), (sx + 3, 45)], fill=(216, 158, 38, 255))
            d.line([(sx, ty), (sx, 45)], fill=(255, 240, 148, 255), width=1)
            if hot:
                d.ellipse([sx - 3, ty - 3, sx + 3, ty + 3], fill=(96, 255, 168, 255))
                px(im, sx, ty, (255, 255, 240, 255))
        add_outline(im, (8, 12, 10, 255))
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))
    sheet.save(os.path.join(SPRITES, "spike_f2.png"))

    # 4. capacitor_f2.png (4f 512x128 — NEW Floor 2 exclusive!) — High-Voltage Capacitor Pylon
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Copper base ring
        d.ellipse([10, 40, 53, 58], fill=(148, 92, 34, 255), outline=(244, 198, 72, 255))
        # Cylindrical dark-emerald capacitor body
        d.rectangle([13, 18, 50, 48], fill=(14, 64, 52, 255))
        d.rectangle([16, 18, 26, 48], fill=(28, 118, 92, 255))
        d.rectangle([42, 18, 50, 48], fill=(8, 38, 32, 255))
        # Gold polarity stripe
        d.rectangle([34, 20, 40, 46], fill=(232, 182, 54, 255))
        for ry in (24, 32, 40):
            d.line([(35, ry), (39, ry)], fill=(20, 26, 28, 255), width=2)
        # Metallic top cap with K-vent cross
        d.ellipse([13, 10, 50, 25], fill=(172, 202, 214, 255), outline=(238, 250, 255, 255))
        d.line([(24, 14), (39, 21)], fill=(64, 86, 98, 255), width=2)
        d.line([(39, 14), (24, 21)], fill=(64, 86, 98, 255), width=2)
        # Animated electric charge arcs crackling around top!
        if fi >= 1:
            arc_c = (112, 255, 218, 255) if fi == 3 else (255, 224, 78, 255)
            for k in range(fi + 1):
                ang = k * (math.tau / (fi + 1)) + fi * 0.7
                x0 = int(32 + math.cos(ang) * 14)
                y0 = int(17 + math.sin(ang) * 7)
                x1 = int(32 + math.cos(ang + 0.3) * (20 + fi * 2))
                y1 = int(17 + math.sin(ang + 0.3) * (10 + fi))
                d.line([(x0, y0), (x1, y1)], fill=arc_c, width=2)
            if fi == 3:
                d.ellipse([26, 13, 37, 22], fill=(238, 255, 255, 255))
        add_outline(im, (6, 14, 14, 255))
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))
    sheet.save(os.path.join(SPRITES, "capacitor_f2.png"))

    # 5. bus_conduit_f2.png (4f 512x128 — NEW Floor 2 exclusive!) — Electrified Power Bus Floor Tile
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Metallic PCB socket frame
        border_c = (72, 138, 96, 255) if fi == 0 else ((248, 192, 58, 255) if fi == 1 else (126, 255, 216, 255))
        d.rectangle([5, 5, 58, 58], fill=(10, 26, 20, 255), outline=border_c)
        d.rectangle([8, 8, 55, 55], fill=(14, 34, 26, 255))
        # 4 parallel copper bus bars
        for by in (15, 25, 35, 45):
            if fi == 0:
                c = (112, 78, 28, 255)
            elif fi == 1:
                c = (232, 168, 42, 255)
            else:
                c = (255, 242, 132, 255)
            d.rectangle([10, by, 53, by + 4], fill=c)
            if fi >= 2:
                # Crackling high-voltage zigzag lightning across bars!
                zx = 12 + ((by + fi * 7) % 24)
                d.line([(zx, by - 3), (zx + 6, by + 2), (zx + 2, by + 7)], fill=(128, 255, 255, 255), width=2)
        add_outline(im, (5, 12, 10, 255))
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))
    sheet.save(os.path.join(SPRITES, "bus_conduit_f2.png"))
    print("Saved all Floor 2 Motherboard obstacles.")


# ============================================================
# FLOOR 3: DESKTOP
# ============================================================
def build_floor_f3():
    tw, th = 32, 32
    cols, rows = 15, 9
    small = Image.new("RGBA", (tw * cols, th * rows), (0, 0, 0, 255))
    rng = random.Random(30363)

    DESK_DEEP = (10, 18, 42, 255)
    DESK_DARK = (15, 28, 62, 255)
    DESK_MID = (20, 40, 84, 255)
    DESK_HI = (32, 62, 118, 255)
    GRID_LINE = (38, 86, 148, 255)
    CYAN_DIM = (58, 164, 218, 255)
    WIN_GRAY = (118, 136, 168, 255)
    PURP_DIM = (96, 56, 164, 255)

    for ty in range(rows):
        for tx in range(cols):
            ox, oy = tx * tw, ty * th
            var = rng.randint(0, 6)
            for y in range(th):
                for x in range(tw):
                    if x == 0 or y == 0:
                        col = DESK_DEEP
                    elif x == 1 or y == 1:
                        col = GRID_LINE if (x + y) % 2 == 0 else DESK_HI
                    elif x == tw - 1 or y == th - 1:
                        col = DESK_DEEP
                    else:
                        # Classic retro OS gradient desktop tile with subtle Bayer dithering
                        t = (ty / 8.0) * 0.55 + (y / 32.0) * 0.25
                        col = dither_c(DESK_MID, DESK_DARK, t, x, y)
                        # Subtle CRT/LCD pixel sub-grid
                        if x % 8 == 0 and y % 8 == 0:
                            col = DESK_HI
                    small.putpixel((ox + x, oy + y), col)

            # Retro desktop icon-grid corner brackets
            small.putpixel((ox + 2, oy + 2), CYAN_DIM)
            small.putpixel((ox + 3, oy + 2), CYAN_DIM)
            small.putpixel((ox + 2, oy + 3), CYAN_DIM)

            # Occasional faint desktop watermark icon (tiny minimized window / pixel cursor dot)
            if var == 0:
                for dx in range(-3, 4):
                    small.putpixel((ox + 16 + dx, oy + 12), CYAN_DIM)
                for dy in range(-2, 4):
                    small.putpixel((ox + 13, oy + 15 + dy), DESK_HI)
                    small.putpixel((ox + 19, oy + 15 + dy), DESK_HI)
                for dx in range(-3, 4):
                    small.putpixel((ox + 16 + dx, oy + 18), DESK_HI)
            elif var == 1:
                small.putpixel((ox + 16, oy + 16), PURP_DIM)
                small.putpixel((ox + 17, oy + 16), WIN_GRAY)

    small.resize((960, 576), Image.Resampling.NEAREST).save(os.path.join(SPRITES, "cyber_floor_f3.png"))
    print("Saved cyber_floor_f3.png")


def build_wall_f3():
    im = Image.new("RGBA", (512, 16), (0, 0, 0, 255))
    OUT = (8, 12, 26, 255)
    BEVEL_HI = (206, 224, 246, 255)
    BEVEL_MID = (118, 138, 174, 255)
    BEVEL_D = (44, 58, 92, 255)
    TITLE_L = (24, 88, 198, 255)
    TITLE_R = (56, 176, 244, 255)
    BTN_RED = (232, 68, 86, 255)

    for seg in range(8):
        ox = seg * 64
        for y in range(16):
            for x in range(64):
                if y == 0:
                    col = BEVEL_HI
                elif y == 1:
                    col = BEVEL_MID
                elif y == 15:
                    col = OUT
                elif y == 14:
                    col = BEVEL_D
                elif x in (0, 63):
                    col = OUT
                elif x == 1:
                    col = BEVEL_HI
                elif x == 62:
                    col = BEVEL_D
                else:
                    # Classic 32-bit OS blue-to-cyan titlebar gradient!
                    t = x / 63.0
                    col = dither_c(TITLE_L, TITLE_R, t, x, y)
                im.putpixel((ox + x, y), col)
        # Mini retro [_] [□] [X] window control buttons on the right of each window segment
        for bi, bx in enumerate((43, 50, 57)):
            for dy in range(4, 11):
                for dx in range(5):
                    c = BTN_RED if bi == 2 else BEVEL_MID
                    if dy == 4 or dx == 0:
                        c = BEVEL_HI
                    elif dy == 10 or dx == 4:
                        c = OUT
                    im.putpixel((ox + bx + dx, dy), c)
            if bi == 2:
                im.putpixel((ox + bx + 2, 7), (255, 255, 255, 255))
    im.save(os.path.join(SPRITES, "cyber_wall_f3.png"))
    print("Saved cyber_wall_f3.png")


def build_obstacles_f3():
    # 1. rock_f3.png (4f 512x128) — Retro OS Locked Error Dialog Box Monolith
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # 3D beveled gray window frame
        d.rectangle([7, 9, 56, 55], fill=(166, 178, 204, 255), outline=(232, 240, 255, 255))
        d.line([(7, 55), (56, 55)], fill=(58, 68, 96, 255), width=2)
        d.line([(56, 9), (56, 55)], fill=(58, 68, 96, 255), width=2)
        # Blue OS titlebar + red [X]
        d.rectangle([10, 12, 53, 21], fill=(28, 92, 204, 255))
        d.rectangle([45, 13, 52, 20], fill=(232, 62, 78, 255))
        px(im, 48, 16, (255, 255, 255, 255)); px(im, 49, 17, (255, 255, 255, 255))
        # Inner dark screen panel
        d.rectangle([11, 24, 52, 51], fill=(18, 28, 52, 255))
        # Flashing yellow warning triangle + '!'
        warn_c = (255, 224, 72, 255) if fi % 2 == 0 else (255, 152, 48, 255)
        d.polygon([(32, 27), (43, 47), (21, 47)], fill=warn_c, outline=(42, 24, 12, 255))
        d.rectangle([31, 33, 33, 41], fill=(22, 16, 26, 255))
        d.rectangle([31, 43, 33, 45], fill=(22, 16, 26, 255))
        add_outline(im, (10, 14, 28, 255))
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))
    sheet.save(os.path.join(SPRITES, "rock_f3.png"))

    # 2. pit_f3.png (4f 512x128) — Recycle-Bin Deleted-Void Chasm
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Classic window bevel shaft border
        d.rectangle([5, 5, 58, 58], fill=(118, 136, 172, 255), outline=(214, 228, 248, 255))
        d.rectangle([10, 10, 53, 53], fill=(8, 12, 28, 255), outline=(44, 66, 114, 255))
        # Falling tiny deleted file icons / binary bits
        for idx, (fx, fy) in enumerate(((18, 14), (32, 22), (43, 16), (24, 34), (38, 36))):
            yy = 13 + ((fy - 13 + fi * 8) % 34)
            col = (98, 236, 255, 255) if idx % 2 == 0 else (238, 112, 255, 255)
            d.rectangle([fx, yy, fx + 4, yy + 5], fill=col)
            px(im, fx + 3, yy, (255, 255, 255, 255))
        add_outline(im, (8, 10, 22, 255))
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))
    sheet.save(os.path.join(SPRITES, "pit_f3.png"))

    # 3. spike_f3.png (4f 512x128) — Malware Red-X / Jagged Cursor Spikes
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    spikes = [(12, 16), (22, 9), (32, 13), (42, 8), (52, 17)]
    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Retro taskbar warning strip
        d.rectangle([5, 46, 58, 57], fill=(162, 174, 198, 255), outline=(232, 240, 255, 255))
        d.rectangle([8, 49, 55, 54], fill=(196, 36, 56, 255))
        for si, (sx, ty) in enumerate(spikes):
            hot = (fi + si) % 4 == 0
            d.polygon([(sx - 4, 46), (sx, ty), (sx + 4, 46)], fill=(234, 52, 74, 255))
            d.polygon([(sx - 2, 46), (sx, ty + 4), (sx + 2, 46)], fill=(255, 238, 242, 255))
            if hot:
                d.rectangle([sx - 2, ty - 2, sx + 2, ty + 2], fill=(255, 255, 255, 255))
        add_outline(im, (14, 10, 24, 255))
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))
    sheet.save(os.path.join(SPRITES, "spike_f3.png"))

    # 4. firewall_f3.png (4f 512x128 — NEW Floor 3 exclusive!) — Crimson OS Firewall Brick Block
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Burning digital brick fortress block
        d.rectangle([6, 6, 57, 57], fill=(154, 34, 38, 255), outline=(255, 134, 54, 255))
        # Brick mortar pattern
        for row_i, by in enumerate(range(10, 54, 11)):
            d.line([(8, by), (55, by)], fill=(64, 14, 22, 255), width=2)
            off = 0 if row_i % 2 == 0 else 10
            for bx in range(14 + off, 54, 18):
                d.line([(bx, by), (bx, min(55, by + 11))], fill=(64, 14, 22, 255), width=2)
        # Animated fiery glow scan band
        sy = 10 + fi * 12
        d.rectangle([8, sy, 55, sy + 5], fill=(255, 168, 56, 165))
        # Central OS Firewall Shield Emblem
        shield = [(32, 16), (45, 22), (43, 39), (32, 48), (21, 39), (19, 22)]
        d.polygon(shield, fill=(255, 106, 38, 255), outline=(255, 242, 164, 255))
        d.polygon([(32, 22), (38, 34), (26, 34)], fill=(255, 248, 198, 255))
        add_outline(im, (22, 6, 12, 255))
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))
    sheet.save(os.path.join(SPRITES, "firewall_f3.png"))

    # 5. glitch_tile_f3.png (4f 512x128 — NEW Floor 3 exclusive!) — Corrupted BSOD Static Sector
    sheet = Image.new("RGBA", (128 * 4, 128), (0, 0, 0, 0))
    rng = random.Random(40499)
    for fi in range(4):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # BSOD Royal-Blue frame
        d.rectangle([5, 5, 58, 58], fill=(16, 46, 168, 255), outline=(108, 232, 255, 255))
        # Animated corrupted RGB glitch bars
        for _ in range(12):
            gx = rng.randint(8, 44)
            gy = rng.randint(8, 50)
            gw = rng.randint(6, 18)
            gh = rng.randint(2, 4)
            gc = rng.choice([
                (255, 68, 224, 255), (72, 244, 255, 255),
                (255, 255, 255, 255), (12, 22, 92, 255), (255, 76, 98, 255)
            ])
            d.rectangle([gx, gy, min(55, gx + gw), min(55, gy + gh)], fill=gc)
        # Pixel ':(' BSOD face in center
        ox = (-2 if fi == 1 else (2 if fi == 3 else 0))
        d.rectangle([22 + ox, 22, 25 + ox, 25], fill=(255, 255, 255, 255))
        d.rectangle([22 + ox, 34, 25 + ox, 37], fill=(255, 255, 255, 255))
        d.line([(36 + ox, 21), (32 + ox, 29), (36 + ox, 38)], fill=(255, 255, 255, 255), width=2)
        add_outline(im, (8, 14, 42, 255))
        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))
    sheet.save(os.path.join(SPRITES, "glitch_tile_f3.png"))
    print("Saved all Floor 3 Desktop obstacles.")


if __name__ == "__main__":
    build_floor_f2()
    build_wall_f2()
    build_obstacles_f2()
    build_floor_f3()
    build_wall_f3()
    build_obstacles_f3()
    print("ALL FLOOR 2 (MOTHERBOARD) & FLOOR 3 (DESKTOP) SPRITES GENERATED!")
