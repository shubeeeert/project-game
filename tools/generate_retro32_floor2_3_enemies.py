# -*- coding: utf-8 -*-
"""Generate retro 32-bit 6-frame animated sprite sheets (384x64) for:
- 5 Floor 2 ("Motherboard") enemies:
    capacitor_enemy.png, resistor_enemy.png, diode_enemy.png,
    transistor_enemy.png, overclock_enemy.png
- 5 Floor 3 ("Desktop") enemies:
    cursor_enemy.png, popup_enemy.png, folder_enemy.png,
    antivirus_enemy.png, trojan_enemy.png

Every frame is crafted on a 32x32 pixel-art canvas with Bayer dithering,
hue-shifted shading, crisp dark outlines, and genuine 6-frame animation,
then scaled 2x nearest-neighbor into 64x64 frames -> 384x64 horizontal strip.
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


def clamp(v, lo=0, hi=255):
    return max(lo, min(hi, int(round(v))))


def dither_c(c1, c2, t, x, y):
    return c2 if t > bayer(x, y) else c1


def px(img, x, y, col):
    x = int(round(x))
    y = int(round(y))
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


def fill_rect(im, x0, y0, x1, y1, col):
    for y in range(int(round(y0)), int(round(y1))):
        for x in range(int(round(x0)), int(round(x1))):
            px(im, x, y, col)


def draw_line(im, x0, y0, x1, y1, col):
    x0, y0, x1, y1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
    dx = abs(x1 - x0)
    dy = abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx - dy
    while True:
        px(im, x0, y0, col)
        if x0 == x1 and y0 == y1:
            break
        e2 = 2 * err
        if e2 > -dy:
            err -= dy
            x0 += sx
        if e2 < dx:
            err += dx
            y0 += sy


def add_outline(img, outline_col=(14, 10, 22, 255)):
    w, h = img.size
    src = img.copy()
    sp = src.load()
    dp = img.load()
    for y in range(h):
        for x in range(w):
            if sp[x, y][3] > 0:
                continue
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and sp[nx, ny][3] > 180:
                    dp[x, y] = outline_col
                    break


def add_ground_shadow(im, cx=16, y=29, rx=9):
    for dx in range(-rx, rx + 1):
        if abs(dx) < rx:
            px(im, cx + dx, y, (8, 12, 18, 95))
            if abs(dx) < rx - 2:
                px(im, cx + dx, y + 1, (8, 12, 18, 65))


def save_sheet(name, frame_fn):
    sheet = Image.new("RGBA", (384, 64), (0, 0, 0, 0))
    for fi in range(6):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        frame_fn(im, fi)
        up = im.resize((64, 64), Image.NEAREST)
        sheet.paste(up, (fi * 64, 0))
    out_path = os.path.join(SPRITES, name)
    sheet.save(out_path)
    print(f"Saved {name}")


# =============================================================================
# FLOOR 2 ("MOTHERBOARD") — 5 NEW ENEMIES
# =============================================================================

def draw_capacitor_enemy(im, fi):
    """Electrolytic capacitor creature with silver X-vent top, gold stripe & twin sparks."""
    t = fi * (math.tau / 6.0)
    bob = int(round(-1.2 * math.sin(t)))
    add_ground_shadow(im, 16, 29, 8)

    # Twin bottom metal prongs animated walking
    l_off = 1 if fi in (1, 2) else 0
    r_off = 1 if fi in (4, 5) else 0
    fill_rect(im, 11, 24 + bob + l_off, 14, 29 + l_off, (158, 182, 198, 255))
    fill_rect(im, 12, 24 + bob + l_off, 13, 29 + l_off, (226, 242, 250, 255))
    fill_rect(im, 18, 24 + bob + r_off, 21, 29 + r_off, (158, 182, 198, 255))
    fill_rect(im, 19, 24 + bob + r_off, 20, 29 + r_off, (226, 242, 250, 255))

    # Cylinder body (emerald-teal with gold polarity band on right)
    top_y = 8 + bob
    bot_y = 25 + bob
    for y in range(top_y, bot_y):
        for x in range(8, 25):
            # Rounded bottom
            if y >= bot_y - 2 and (x <= 8 or x >= 24):
                continue
            u = (x - 8) / 16.0
            if 19 <= x <= 21:
                # Gold polarity stripe
                col = (248, 204, 72, 255) if (y - top_y) % 4 != 2 else (40, 28, 14, 255)
            elif u < 0.25:
                col = dither_c((30, 138, 102, 255), (56, 186, 136, 255), u * 4.0, x, y)
            elif u < 0.65:
                col = dither_c((20, 104, 78, 255), (30, 138, 102, 255), 1.0 - (u - 0.25) * 2.5, x, y)
            else:
                col = (12, 62, 48, 255)
            px(im, x, y, col)

    # Metallic silver top cap ellipse
    for y in range(top_y - 3, top_y + 3):
        for x in range(8, 25):
            dx = (x - 16.0) / 8.2
            dy = (y - (top_y - 0.2)) / 2.8
            if dx * dx + dy * dy <= 1.0:
                c = (224, 238, 246, 255) if dy < 0 else (162, 186, 202, 255)
                px(im, x, y, c)
    # Stamped X vent on top
    draw_line(im, 12, top_y - 2, 20, top_y + 1, (76, 98, 114, 255))
    draw_line(im, 20, top_y - 2, 12, top_y + 1, (76, 98, 114, 255))

    # Gloss highlight on left edge
    for y in range(top_y + 3, bot_y - 3):
        px(im, 10, y, (132, 244, 198, 255))

    add_outline(im, (10, 22, 18, 255))

    # Expressive glowing electric eyes
    ey = top_y + 9
    eye_glow = (120, 252, 255, 255) if fi % 2 == 0 else (255, 242, 128, 255)
    for ex in (12, 17):
        fill_rect(im, ex, ey, ex + 3, ey + 3, (12, 24, 26, 255))
        fill_rect(im, ex, ey, ex + 2, ey + 2, eye_glow)
        px(im, ex, ey, (255, 255, 255, 255))

    # Crackling electric arcs jumping across the silver top!
    arc_c = (116, 250, 255, 255) if fi % 2 == 0 else (255, 236, 96, 255)
    if fi in (1, 2, 4, 5):
        mid_y = top_y - 4 - (fi % 2)
        draw_line(im, 9, top_y - 1, 13, mid_y, arc_c)
        draw_line(im, 13, mid_y, 18, top_y - 2, arc_c)
        draw_line(im, 18, top_y - 2, 23, top_y - 4 + (fi % 2), (240, 255, 255, 255))
    elif fi == 3:
        # Peak discharge halo
        for ox, oy in ((-5, -3), (5, -3), (0, -5), (-7, 0), (7, 0)):
            px(im, 16 + ox, top_y + oy, (255, 255, 230, 255))
            px(im, 16 + ox + (1 if ox > 0 else -1), top_y + oy, (112, 248, 255, 255))


def draw_resistor_enemy(im, fi):
    """Armored ceramic resistor tank with color-code bands & golden impedance glow."""
    t = fi * (math.tau / 6.0)
    squish = 1 if fi in (2, 3) else 0
    add_ground_shadow(im, 16, 28, 11)

    # Heavy steel end-caps (left and right cylinders)
    for cx_cap in (6, 25):
        for y in range(10 + squish, 24):
            for x in range(cx_cap - 3, cx_cap + 4):
                dx = (x - cx_cap) / 3.2
                dy = (y - (17 + squish * 0.5)) / 7.2
                if dx * dx + dy * dy <= 1.0:
                    if y < 14 + squish:
                        c = (212, 224, 234, 255)
                    elif y < 20:
                        c = (138, 154, 170, 255)
                    else:
                        c = (78, 92, 108, 255)
                    px(im, x, y, c)

    # Ceramic beige body in the middle
    for y in range(11 + squish, 23):
        for x in range(8, 24):
            u = (y - (11 + squish)) / 12.0
            if u < 0.25:
                col = (242, 218, 174, 255)
            elif u < 0.65:
                col = dither_c((214, 178, 126, 255), (242, 218, 174, 255), 1.0 - (u - 0.25) * 2.5, x, y)
            else:
                col = dither_c((154, 118, 76, 255), (214, 178, 126, 255), 1.0 - (u - 0.65) * 2.8, x, y)
            # Classic resistor color-code stripes (red, emerald, gold)
            if x in (10, 11):
                col = (224, 62, 62, 255) if u < 0.65 else (148, 30, 34, 255)
            elif x in (19, 20):
                col = (46, 204, 116, 255) if u < 0.65 else (24, 124, 72, 255)
            elif x == 22:
                col = (250, 204, 64, 255) if u < 0.65 else (178, 128, 26, 255)
            px(im, x, y, col)

    # Stubby armored treads underneath
    step = fi % 2
    fill_rect(im, 8 + step, 23, 13 + step, 26, (58, 68, 82, 255))
    fill_rect(im, 19 - step, 23, 24 - step, 26, (58, 68, 82, 255))

    add_outline(im, (24, 18, 14, 255))

    # Stern armored visor & amber LED eyes
    ey = 15 + squish
    fill_rect(im, 12, ey - 1, 19, ey + 4, (28, 24, 30, 255))
    eye_col = (255, 198, 54, 255) if fi not in (2, 3) else (255, 248, 170, 255)
    fill_rect(im, 13, ey + 1, 15, ey + 3, eye_col)
    fill_rect(im, 16, ey + 1, 18, ey + 3, eye_col)
    # Angry slanted armored brow pixels
    px(im, 13, ey, (186, 154, 108, 255))
    px(im, 17, ey, (186, 154, 108, 255))

    # Impedance shield aura pulses on frames 2-4
    if fi in (2, 3, 4):
        sc = (255, 224, 96, 180) if fi == 3 else (255, 184, 54, 120)
        for sx in range(5, 27, 3):
            px(im, sx, 8 + squish, sc)
            px(im, sx, 26, sc)
        px(im, 2, 16, sc)
        px(im, 29, 16, sc)


def draw_diode_enemy(im, fi):
    """Sleek directional obsidian-and-neon-green diode dart that dashes on PCB axes."""
    t = fi * (math.tau / 6.0)
    bob = int(round(1.0 * math.sin(t)))
    surge = 1 if fi in (2, 3) else 0
    add_ground_shadow(im, 16, 28, 9)

    # Rear green thruster jet behind diode
    flame_len = 3 + (fi % 3) * 2
    for i in range(flame_len):
        c = (196, 255, 220, 255) if i < 2 else ((54, 240, 140, 230) if i < 4 else (20, 158, 92, 170))
        px(im, 7 - i + surge, 16 + bob, c)
        if i < flame_len - 1:
            px(im, 7 - i + surge, 15 + bob, c)
            px(im, 7 - i + surge, 17 + bob, c)

    # Sleek obsidian chevron / capsule diode hull pointing right
    d = ImageDraw.Draw(im)
    pts = [
        (7 + surge, 10 + bob),
        (19 + surge, 9 + bob),
        (26 + surge, 16 + bob),
        (19 + surge, 23 + bob),
        (7 + surge, 22 + bob),
        (10 + surge, 16 + bob),
    ]
    d.polygon(pts, fill=(24, 34, 40, 255))

    # Shade body pixels with glossy top bevel
    for y in range(9 + bob, 24 + bob):
        for x in range(7 + surge, 27 + surge):
            if im.getpixel((x, y))[3] > 0:
                u = (y - (9 + bob)) / 14.0
                if u < 0.25:
                    col = (64, 86, 98, 255)
                elif u < 0.65:
                    col = dither_c((32, 46, 54, 255), (48, 66, 78, 255), 1.0 - u, x, y)
                else:
                    col = (16, 22, 28, 255)
                px(im, x, y, col)

    # Glowing neon-green diode symbol |>| across center
    glow = (96, 255, 166, 255) if fi % 2 == 0 else (48, 230, 132, 255)
    hi = (224, 255, 236, 255)
    # Arrowhead triangle
    for i in range(5):
        for dy in range(-i, i + 1):
            px(im, 17 + surge - i, 16 + bob + dy, glow)
    # Cathode vertical bar near tip
    for dy in range(-4, 5):
        px(im, 21 + surge, 16 + bob + dy, hi if abs(dy) <= 1 else glow)
        px(im, 22 + surge, 16 + bob + dy, glow)

    add_outline(im, (8, 16, 14, 255))

    # Sharp fierce cyber-eye peeking inside the diode triangle
    px(im, 14 + surge, 15 + bob, (12, 20, 18, 255))
    px(im, 15 + surge, 15 + bob, (255, 255, 255, 255))
    px(im, 15 + surge, 16 + bob, (12, 20, 18, 255))


def draw_transistor_enemy(im, fi):
    """3-legged TO-92 dark silicon semiconductor chip with tri-optic amber visor."""
    t = fi * (math.tau / 6.0)
    bob = int(round(-1.2 * math.sin(t)))
    add_ground_shadow(im, 16, 29, 9)

    # 3 gold-plated emitter/base/collector legs scurrying in phase!
    leg_xs = (10, 16, 22)
    for li, lx in enumerate(leg_xs):
        step = int(round(1.8 * math.sin(t + li * 2.1)))
        for ly in range(21 + bob, 28 + step):
            c = (250, 206, 72, 255) if ly % 2 == 0 else (206, 148, 34, 255)
            px(im, lx, ly, c)
            px(im, lx + 1, ly, (152, 102, 22, 255))
        # Foot pad
        px(im, lx - 1, 27 + step, (255, 234, 138, 255))
        px(im, lx + 1, 27 + step, (250, 206, 72, 255))

    # Dark silicon D-shaped TO-92 head housing
    for y in range(7 + bob, 22 + bob):
        for x in range(8, 25):
            dx = (x - 16.0) / 8.2
            dy = (y - (13.5 + bob)) / 7.5
            # Flat bottom, dome top
            if y >= 14 + bob or (dx * dx + dy * dy <= 1.0):
                if abs(x - 16) <= 8:
                    lval = -dx * 0.4 - dy * 0.6
                    if lval > 0.35:
                        col = (88, 102, 120, 255)
                    elif lval > 0.0:
                        col = dither_c((52, 62, 76, 255), (72, 84, 100, 255), lval * 2.8, x, y)
                    else:
                        col = dither_c((26, 32, 42, 255), (52, 62, 76, 255), max(0.0, lval + 0.8), x, y)
                    px(im, x, y, col)

    # Gold circuit etching across forehead
    for gx in range(11, 22):
        px(im, gx, 10 + bob, (230, 174, 48, 255))
    px(im, 16, 8 + bob, (255, 224, 102, 255))
    px(im, 16, 9 + bob, (255, 224, 102, 255))

    add_outline(im, (12, 14, 22, 255))

    # Tri-optic glowing amber visor (3 eyes scanning!)
    ey = 14 + bob
    fill_rect(im, 10, ey, 23, ey + 4, (14, 16, 22, 255))
    active_idx = fi % 3
    for ei, ex in enumerate((11, 15, 19)):
        bright = (ei == active_idx)
        c1 = (255, 248, 168, 255) if bright else (248, 158, 38, 255)
        c2 = (255, 198, 64, 255) if bright else (178, 86, 18, 255)
        fill_rect(im, ex, ey + 1, ex + 3, ey + 3, c2)
        px(im, ex + 1, ey + 1, c1)


def draw_overclock_enemy(im, fi):
    """Overheated molten-copper heatsink demon with serrated fins & rising embers."""
    t = fi * (math.tau / 6.0)
    bob = int(round(-1.5 * abs(math.sin(t))))
    add_ground_shadow(im, 16, 29, 10)

    # 5 jagged metallic heatsink cooling fins fanning along top
    fin_xs = (8, 12, 16, 20, 24)
    for idx, fx in enumerate(fin_xs):
        fh = 7 if idx == 2 else (6 if idx in (1, 3) else 5)
        pulse = 1 if (fi + idx) % 3 == 0 else 0
        for fy in range(13 + bob - fh - pulse, 15 + bob):
            heat = (fy - (13 + bob - fh)) / float(fh + 1)
            c = (255, 238, 128, 255) if heat > 0.65 else ((255, 124, 42, 255) if heat > 0.3 else (154, 72, 58, 255))
            px(im, fx, fy, c)
            px(im, fx + 1, fy, (98, 42, 40, 255))

    # Glowing thermal core body
    for y in range(13 + bob, 26 + bob):
        for x in range(7, 26):
            dx = (x - 16.0) / 9.2
            dy = (y - (19.5 + bob)) / 6.6
            if dx * dx + dy * dy <= 1.0:
                d = math.sqrt(dx * dx + dy * dy)
                if d < 0.45:
                    col = (255, 232, 114, 255)
                elif d < 0.72:
                    col = dither_c((248, 116, 36, 255), (255, 196, 62, 255), (0.72 - d) * 3.5, x, y)
                else:
                    col = dither_c((136, 26, 26, 255), (218, 62, 28, 255), (1.0 - d) * 3.5, x, y)
                px(im, x, y, col)

    # Thermal base vents
    for vx in range(10, 23, 3):
        px(im, vx, 24 + bob, (255, 214, 86, 255))

    add_outline(im, (34, 10, 12, 255))

    # Blazing manic angry eyes
    ey = 18 + bob
    for sx in (-1, 1):
        ex = 16 + sx * 4
        fill_rect(im, ex - 2, ey - 1, ex + 2, ey + 2, (42, 10, 10, 255))
        fill_rect(im, ex - 1, ey, ex + 1, ey + 2, (255, 252, 196, 255))
        px(im, ex, ey, (255, 90, 24, 255))
        # Diagonal angry brow
        px(im, ex - sx * 2, ey - 2, (36, 10, 12, 255))

    # Rising heat embers above heatsink fins!
    for ei in range(4):
        ep = (fi * 2 + ei * 3) % 8
        ex = 9 + ei * 4 + (1 if ep % 2 == 0 else -1)
        ey_e = 9 + bob - ep
        ec = (255, 246, 148, 255) if ep < 3 else (255, 116, 34, 210)
        px(im, ex, ey_e, ec)


# =============================================================================
# FLOOR 3 ("DESKTOP") — 5 NEW ENEMIES
# =============================================================================

def draw_cursor_enemy(im, fi):
    """Crisp retro pixel arrow cursor creature with cyan bevel & click-ripple sparks."""
    t = fi * (math.tau / 6.0)
    bob_y = int(round(-1.5 * math.sin(t)))
    click = 1 if fi in (2, 3) else 0
    add_ground_shadow(im, 16, 29, 7)

    # Classic pixel mouse pointer polygon pointing top-left with slight dynamic lean
    ox = 7 + click
    oy = 5 + bob_y + click
    d = ImageDraw.Draw(im)
    poly = [
        (ox, oy),
        (ox, oy + 19),
        (ox + 5, oy + 14),
        (ox + 9, oy + 22),
        (ox + 12, oy + 20),
        (ox + 8, oy + 13),
        (ox + 15, oy + 13),
    ]
    d.polygon(poly, fill=(244, 250, 255, 255))

    # Retro 32-bit bevel shading on cursor body
    for y in range(oy, oy + 23):
        for x in range(ox, ox + 16):
            if im.getpixel((x, y))[3] > 0:
                u = (x - ox) / 15.0 + (y - oy) / 22.0
                if u > 1.05:
                    col = (128, 198, 238, 255)
                elif u > 0.72:
                    col = dither_c((188, 232, 252, 255), (244, 250, 255, 255), 1.0 - (u - 0.72) * 3.0, x, y)
                else:
                    col = (248, 252, 255, 255)
                px(im, x, y, col)

    add_outline(im, (14, 20, 48, 255))

    # Intense sharp cyan-black eyes tucked onto the cursor head
    fill_rect(im, ox + 2, oy + 8, ox + 4, oy + 11, (14, 20, 48, 255))
    px(im, ox + 2, oy + 8, (88, 246, 255, 255))
    fill_rect(im, ox + 6, oy + 8, ox + 8, oy + 11, (14, 20, 48, 255))
    px(im, ox + 6, oy + 8, (88, 246, 255, 255))

    # Expanding cyan click-ripple sparks around pointer tip!
    if fi in (2, 3, 4):
        r = (fi - 1) * 2
        rc = (96, 248, 255, 255) if fi == 2 else (164, 252, 255, 200)
        for dx, dy in ((-r, -r), (0, -r - 1), (r, -r), (-r - 1, 0), (-r, r)):
            px(im, ox + dx, oy + dy, rc)


def draw_popup_enemy(im, fi):
    """Chaotic retro OS Error-Popup window with blue titlebar, [X], and manic eyes."""
    t = fi * (math.tau / 6.0)
    bob = int(round(-1.5 * math.sin(t)))
    jit = 1 if fi in (1, 4) else 0
    add_ground_shadow(im, 16, 29, 10)

    x0, y0 = 5 + jit, 6 + bob
    x1, y1 = 27 + jit, 25 + bob

    # Classic 32-bit OS beveled window frame
    fill_rect(im, x0, y0, x1, y1, (176, 188, 206, 255))
    # Top/left light bevel, bottom/right dark bevel
    fill_rect(im, x0, y0, x1 - 1, y0 + 1, (238, 244, 252, 255))
    fill_rect(im, x0, y0, x0 + 1, y1 - 1, (238, 244, 252, 255))
    fill_rect(im, x0, y1 - 1, x1, y1, (86, 98, 120, 255))
    fill_rect(im, x1 - 1, y0, x1, y1, (86, 98, 120, 255))

    # Blue OS titlebar (flashes red briefly on frame 3!)
    for x in range(x0 + 2, x1 - 2):
        u = (x - x0) / float(x1 - x0)
        if fi == 3:
            tc = dither_c((210, 40, 56, 255), (250, 96, 72, 255), u, x, y0)
        else:
            tc = dither_c((22, 66, 184, 255), (66, 150, 246, 255), u, x, y0)
        for y in range(y0 + 2, y0 + 6):
            px(im, x, y, tc)

    # Red [X] close button in top-right of titlebar
    fill_rect(im, x1 - 6, y0 + 2, x1 - 2, y0 + 6, (236, 56, 72, 255))
    px(im, x1 - 5, y0 + 3, (255, 255, 255, 255))
    px(im, x1 - 3, y0 + 3, (255, 255, 255, 255))
    px(im, x1 - 4, y0 + 4, (255, 255, 255, 255))
    px(im, x1 - 5, y0 + 5, (255, 255, 255, 255))
    px(im, x1 - 3, y0 + 5, (255, 255, 255, 255))

    # Dark inner client viewport
    fill_rect(im, x0 + 2, y0 + 7, x1 - 2, y1 - 2, (20, 26, 48, 255))

    add_outline(im, (12, 14, 28, 255))

    # Manic asymmetric crazy popup eyes inside client area
    # Left eye (normal), right eye (oversized twitching warning eye)
    fill_rect(im, x0 + 5, y0 + 9, x0 + 9, y0 + 13, (255, 248, 120, 255))
    px(im, x0 + 7, y0 + 10 + (fi % 2), (18, 14, 30, 255))

    fill_rect(im, x0 + 12, y0 + 8, x0 + 17, y0 + 13, (255, 86, 102, 255))
    fill_rect(im, x0 + 13, y0 + 9, x0 + 16, y0 + 12, (255, 255, 255, 255))
    px(im, x0 + 14 + (1 if fi >= 3 else 0), y0 + 10, (18, 14, 30, 255))

    # Chattering zigzag glitch mouth
    mouth_open = 1 if fi % 2 == 0 else 0
    for mx in range(x0 + 6, x0 + 16):
        my = y0 + 15 + ((mx + fi) % 2)
        px(im, mx, my, (255, 232, 92, 255))
        if mouth_open:
            px(im, mx, my + 1, (255, 86, 102, 255))


def draw_folder_enemy(im, fi):
    """Heavy armored golden retro OS directory folder with fluttering file papers."""
    t = fi * (math.tau / 6.0)
    stomp = 1 if fi in (2, 3) else 0
    add_ground_shadow(im, 16, 29, 11)

    # Back folder flap + top-left tab
    fill_rect(im, 5, 7 + stomp, 14, 11 + stomp, (218, 152, 36, 255))
    fill_rect(im, 5, 10 + stomp, 27, 25, (194, 130, 28, 255))

    # Peeking crisp white paper files fluttering!
    paper_lift = -1 if fi in (0, 1) else (1 if fi in (3, 4) else 0)
    fill_rect(im, 8, 8 + stomp + paper_lift, 17, 15 + stomp, (242, 248, 255, 255))
    fill_rect(im, 10, 10 + stomp + paper_lift, 15, 11 + stomp + paper_lift, (96, 142, 212, 255))
    fill_rect(im, 16, 9 + stomp - paper_lift, 24, 15 + stomp, (224, 236, 248, 255))
    fill_rect(im, 18, 11 + stomp - paper_lift, 22, 12 + stomp - paper_lift, (236, 96, 118, 255))

    # Front golden folder pocket (beveled & Bayer-dithered)
    for y in range(12 + stomp, 26):
        for x in range(5, 27):
            u = (y - (12 + stomp)) / 14.0
            if y == 12 + stomp:
                col = (255, 240, 146, 255)
            elif u < 0.35:
                col = dither_c((248, 198, 62, 255), (255, 226, 104, 255), 1.0 - u * 2.8, x, y)
            elif u < 0.78:
                col = dither_c((218, 152, 34, 255), (248, 198, 62, 255), 1.0 - (u - 0.35) * 2.3, x, y)
            else:
                col = (164, 102, 20, 255)
            px(im, x, y, col)

    # Sturdy blocky walking feet underneath
    lf = 1 if fi in (1, 2) else 0
    rf = 1 if fi in (4, 5) else 0
    fill_rect(im, 8, 25 + lf, 13, 28 + lf, (132, 78, 18, 255))
    fill_rect(im, 19, 25 + rf, 24, 28 + rf, (132, 78, 18, 255))

    add_outline(im, (28, 18, 10, 255))

    # Grumpy heavy armored eyes & furrowed brows
    ey = 17 + stomp
    for sx in (-1, 1):
        ex = 16 + sx * 4
        fill_rect(im, ex - 2, ey, ex + 2, ey + 4, (250, 252, 255, 255))
        fill_rect(im, ex - 1, ey + 1, ex + 1, ey + 3, (22, 16, 26, 255))
        # Thick grumpy brow slanting inward
        draw_line(im, ex - sx * 2, ey - 1, ex + sx * 1, ey, (42, 22, 12, 255))
    # Stern flat frown
    fill_rect(im, 13, ey + 5, 19, ey + 6, (72, 40, 14, 255))


def draw_antivirus_enemy(im, fi):
    """Sleek emerald-cyan cyber-shield scanner with rotating radar visor & energy wings."""
    t = fi * (math.tau / 6.0)
    bob = int(round(-1.5 * math.sin(t)))
    add_ground_shadow(im, 16, 29, 8)

    # Hovering cyan scanner wing-fins on left and right
    wing_y = 14 + bob + (1 if fi % 2 == 0 else 0)
    for sx in (-1, 1):
        wx = 16 + sx * 10
        fill_rect(im, wx - 1, wing_y - 3, wx + 2, wing_y + 3, (64, 232, 206, 220))
        px(im, wx + sx, wing_y - 4, (196, 255, 246, 255))
        px(im, wx + sx, wing_y + 3, (196, 255, 246, 255))

    # Heraldic cyber-shield body
    d = ImageDraw.Draw(im)
    shield = [
        (16, 5 + bob),
        (25, 9 + bob),
        (24, 19 + bob),
        (16, 26 + bob),
        (8, 19 + bob),
        (7, 9 + bob),
    ]
    d.polygon(shield, fill=(28, 178, 146, 255))

    for y in range(5 + bob, 27 + bob):
        for x in range(7, 26):
            if im.getpixel((x, y))[3] > 0:
                dx = (x - 16.0) / 9.0
                dy = (y - (15.5 + bob)) / 10.5
                # Bright metallic silver-mint border rim
                edge = max(abs(dx), abs(dy))
                if edge > 0.78 or y <= 7 + bob:
                    col = (196, 248, 240, 255) if dx < 0.1 else (106, 198, 192, 255)
                elif dx < 0:
                    col = dither_c((34, 174, 142, 255), (76, 234, 194, 255), -dx, x, y)
                else:
                    col = dither_c((16, 108, 96, 255), (34, 174, 142, 255), 1.0 - dx, x, y)
                px(im, x, y, col)

    add_outline(im, (10, 24, 28, 255))

    # Dark circular scanner core with rotating radar beam & cross-visor!
    cy = 15 + bob
    for y in range(cy - 4, cy + 5):
        for x in range(12, 21):
            if (x - 16) ** 2 + (y - cy) ** 2 <= 16:
                px(im, x, y, (12, 28, 34, 255))
    # Crosshair ticks
    for k in (-3, -2, 2, 3):
        px(im, 16 + k, cy, (52, 230, 176, 255))
        px(im, 16, cy + k, (52, 230, 176, 255))
    # Rotating radar hand
    ang = fi * (math.tau / 6.0)
    rx = int(round(16 + math.cos(ang) * 3.5))
    ry = int(round(cy + math.sin(ang) * 3.5))
    draw_line(im, 16, cy, rx, ry, (186, 255, 240, 255))
    # Central bright scanner pupil
    px(im, 16, cy, (255, 255, 255, 255))


def draw_trojan_enemy(im, fi):
    """Sinister violet-magenta cyber-Trojan chess-knight/glitch phantom with RGB slices."""
    t = fi * (math.tau / 6.0)
    bob = int(round(-1.2 * math.sin(t)))
    add_ground_shadow(im, 16, 29, 9)

    # Cyber-Trojan armored horse-head / hooded knight silhouette
    d = ImageDraw.Draw(im)
    knight = [
        (12, 5 + bob),   # ear tip
        (16, 7 + bob),   # crest
        (22, 10 + bob),  # snout top
        (25, 14 + bob),  # nose tip
        (22, 17 + bob),  # jaw
        (18, 16 + bob),  # throat
        (22, 24 + bob),  # cape right
        (19, 26 + bob),  # tattered hem
        (16, 24 + bob),
        (13, 26 + bob),
        (9, 24 + bob),   # cape left
        (10, 13 + bob),  # mane back
        (9, 8 + bob),    # back ear
    ]
    d.polygon(knight, fill=(98, 36, 152, 255))

    # Hue-shifted shading across cyber-horse helm & cloak
    for y in range(5 + bob, 27 + bob):
        for x in range(8, 26):
            if im.getpixel((x, y))[3] > 0:
                u = (x - 8) / 18.0
                v = (y - (5 + bob)) / 21.0
                if v < 0.35 and u > 0.35:
                    col = dither_c((164, 62, 224, 255), (232, 92, 248, 255), u * 0.8, x, y)
                elif v < 0.65:
                    col = dither_c((98, 36, 156, 255), (154, 56, 214, 255), 1.0 - abs(u - 0.5), x, y)
                else:
                    col = dither_c((42, 18, 76, 255), (86, 30, 138, 255), 1.0 - v, x, y)
                px(im, x, y, col)

    # Cyber-mane neon magenta crest ridge
    for my in range(8 + bob, 19 + bob):
        px(im, 10, my, (255, 86, 206, 255) if (my + fi) % 2 == 0 else (188, 48, 174, 255))

    add_outline(im, (18, 8, 32, 255))

    # Glowing sinister magenta-cyan visor eye
    ey = 12 + bob
    fill_rect(im, 16, ey, 21, ey + 2, (20, 8, 34, 255))
    vc = (96, 248, 255, 255) if fi in (2, 5) else (255, 92, 224, 255)
    fill_rect(im, 17, ey, 20, ey + 2, vc)
    px(im, 18, ey, (255, 255, 255, 255))

    # Floating horizontal RGB glitch-scan slices shifting across frames!
    g_shift = (-3, 2, -2, 3, -1, 2)[fi]
    gy1 = 10 + (fi * 3) % 12 + bob
    gy2 = 16 + ((fi + 2) * 3) % 9 + bob
    fill_rect(im, 12 + g_shift, gy1, 17 + g_shift, gy1 + 1, (86, 248, 255, 220))
    fill_rect(im, 14 - g_shift, gy2, 20 - g_shift, gy2 + 1, (255, 76, 196, 220))


def main():
    os.makedirs(SPRITES, exist_ok=True)
    # Floor 2 — Motherboard (5 enemies)
    save_sheet("capacitor_enemy.png", draw_capacitor_enemy)
    save_sheet("resistor_enemy.png", draw_resistor_enemy)
    save_sheet("diode_enemy.png", draw_diode_enemy)
    save_sheet("transistor_enemy.png", draw_transistor_enemy)
    save_sheet("overclock_enemy.png", draw_overclock_enemy)
    # Floor 3 — Desktop (5 enemies)
    save_sheet("cursor_enemy.png", draw_cursor_enemy)
    save_sheet("popup_enemy.png", draw_popup_enemy)
    save_sheet("folder_enemy.png", draw_folder_enemy)
    save_sheet("antivirus_enemy.png", draw_antivirus_enemy)
    save_sheet("trojan_enemy.png", draw_trojan_enemy)
    print("ALL 10 FLOOR 2 & FLOOR 3 ENEMY SPRITE SHEETS GENERATED!")


if __name__ == "__main__":
    main()
