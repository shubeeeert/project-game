# -*- coding: utf-8 -*-
"""Generate retro 32-bit pixel-art icons for all 11 items, all 8 elemental skills,
and 6 frame-by-frame animated VFX sprite sheets.
"""
import math
import os
import random
from PIL import Image, ImageDraw

ROOT = r"E:\ill-try"
SPRITES = os.path.join(ROOT, "sprites")
ITEMS_DIR = os.path.join(SPRITES, "items")
SKILLS_DIR = os.path.join(SPRITES, "skills")
VFX_DIR = os.path.join(SPRITES, "vfx")

os.makedirs(ITEMS_DIR, exist_ok=True)
os.makedirs(SKILLS_DIR, exist_ok=True)
os.makedirs(VFX_DIR, exist_ok=True)


def clamp(v, lo=0, hi=255):
    return max(lo, min(hi, int(round(v))))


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


def add_outline(im, out_c=(10, 12, 24, 255)):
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


def new32():
    return Image.new("RGBA", (32, 32), (0, 0, 0, 0))


# ============================================================
# 1. ALL 11 RETRO 32-BIT ITEM SPRITES (32x32)
# ============================================================
def gen_items():
    OUT = (12, 14, 26, 255)

    # 1. gamepad
    im = new32(); d = ImageDraw.Draw(im)
    d.rounded_rectangle([3, 9, 28, 23], radius=5, fill=(46, 56, 78, 255))
    d.rounded_rectangle([5, 10, 26, 20], radius=4, fill=(76, 92, 122, 255))
    d.rectangle([7, 11, 24, 13], fill=(120, 144, 178, 255))
    # Grip handles
    d.ellipse([2, 16, 10, 26], fill=(38, 46, 66, 255))
    d.ellipse([21, 16, 29, 26], fill=(38, 46, 66, 255))
    # D-pad
    d.rectangle([7, 15, 13, 17], fill=(22, 28, 42, 255))
    d.rectangle([9, 13, 11, 19], fill=(22, 28, 42, 255))
    px(im, 10, 16, (90, 238, 255, 255))
    # Colored arcade buttons
    d.rectangle([21, 13, 22, 14], fill=(255, 88, 102, 255))
    d.rectangle([23, 15, 24, 16], fill=(82, 238, 142, 255))
    d.rectangle([19, 15, 20, 16], fill=(84, 192, 255, 255))
    d.rectangle([21, 17, 22, 18], fill=(255, 218, 76, 255))
    # Center cyber LED
    d.rectangle([15, 13, 16, 14], fill=(96, 248, 255, 255))
    add_outline(im, OUT); im.save(os.path.join(ITEMS_DIR, "gamepad.png"))

    # 2. sharpener
    im = new32(); d = ImageDraw.Draw(im)
    d.polygon([(5, 10), (26, 7), (28, 22), (7, 25)], fill=(66, 86, 114, 255))
    d.polygon([(6, 11), (25, 8), (26, 15), (7, 18)], fill=(138, 168, 202, 255))
    d.line([(6, 11), (25, 8)], fill=(214, 238, 255, 255), width=1)
    # Recessed sharpener blade & slot
    d.polygon([(11, 12), (22, 10), (23, 18), (12, 20)], fill=(26, 36, 52, 255))
    d.line([(13, 18), (21, 11)], fill=(224, 248, 255, 255), width=2)
    # Sparks!
    for sx, sy in ((22, 6), (25, 5), (27, 9), (19, 5)):
        px(im, sx, sy, (255, 236, 118, 255))
    px(im, 23, 6, (255, 255, 255, 255))
    add_outline(im, OUT); im.save(os.path.join(ITEMS_DIR, "sharpener.png"))

    # 3. interlude (neon music note + lightning spark)
    im = new32(); d = ImageDraw.Draw(im)
    d.rectangle([12, 6, 25, 10], fill=(74, 232, 255, 255))
    d.rectangle([12, 6, 14, 22], fill=(56, 198, 242, 255))
    d.rectangle([23, 6, 25, 20], fill=(56, 198, 242, 255))
    d.ellipse([6, 19, 14, 26], fill=(116, 248, 255, 255))
    d.ellipse([17, 17, 25, 24], fill=(218, 104, 255, 255))
    px(im, 9, 21, (255, 255, 255, 255)); px(im, 20, 19, (255, 255, 255, 255))
    d.line([(13, 7), (24, 7)], fill=(220, 252, 255, 255))
    add_outline(im, OUT); im.save(os.path.join(ITEMS_DIR, "interlude.png"))

    # 4. fire
    im = new32(); d = ImageDraw.Draw(im)
    d.polygon([(16, 3), (23, 12), (25, 21), (20, 28), (11, 28), (7, 21), (10, 11)], fill=(218, 52, 28, 255))
    d.polygon([(16, 7), (21, 15), (22, 22), (18, 27), (13, 27), (10, 21), (12, 14)], fill=(255, 134, 34, 255))
    d.polygon([(16, 13), (19, 19), (18, 25), (14, 25), (13, 19)], fill=(255, 224, 86, 255))
    d.rectangle([15, 20, 17, 24], fill=(255, 252, 224, 255))
    px(im, 8, 9, (255, 186, 62, 255)); px(im, 24, 7, (255, 136, 42, 255))
    add_outline(im, (42, 10, 12, 255)); im.save(os.path.join(ITEMS_DIR, "fire.png"))

    # 5. pill
    im = new32(); d = ImageDraw.Draw(im)
    # Tilted capsule
    for y in range(6, 26):
        for x in range(6, 26):
            u = (x - 16) * 0.707 + (y - 16) * 0.707
            v = -(x - 16) * 0.707 + (y - 16) * 0.707
            dist_cap = math.sqrt(max(0.0, abs(u) - 5.0) ** 2 + v ** 2)
            if dist_cap <= 5.5:
                if u < 0:
                    c = (242, 68, 92, 255) if v < 1.5 else (178, 32, 56, 255)
                    if v < -2.2:
                        c = (255, 158, 172, 255)
                else:
                    c = (224, 244, 255, 255) if v < 1.5 else (142, 182, 212, 255)
                    if v < -2.2:
                        c = (255, 255, 255, 255)
                px(im, x, y, c)
    add_outline(im, OUT); im.save(os.path.join(ITEMS_DIR, "pill.png"))

    # 6. hoof
    im = new32(); d = ImageDraw.Draw(im)
    d.polygon([(9, 7), (22, 7), (25, 23), (18, 26), (16, 21), (14, 26), (7, 23)], fill=(72, 54, 48, 255))
    d.polygon([(10, 8), (21, 8), (23, 18), (9, 18)], fill=(124, 92, 74, 255))
    d.rectangle([10, 8, 20, 11], fill=(246, 204, 78, 255))
    d.line([(5, 11), (8, 11)], fill=(96, 244, 255, 255))
    d.line([(3, 16), (7, 16)], fill=(96, 244, 255, 255))
    d.line([(5, 21), (8, 21)], fill=(96, 244, 255, 255))
    add_outline(im, OUT); im.save(os.path.join(ITEMS_DIR, "hoof.png"))

    # 7. sodom_apple
    im = new32(); d = ImageDraw.Draw(im)
    d.ellipse([6, 10, 25, 27], fill=(168, 22, 68, 255))
    d.ellipse([8, 11, 22, 24], fill=(224, 46, 98, 255))
    d.ellipse([10, 12, 15, 17], fill=(255, 168, 198, 255))
    # Glowing arcane bite/core crack
    d.line([(16, 14), (19, 18), (17, 23)], fill=(198, 96, 255, 255), width=2)
    # Stem + emerald leaf
    d.line([(16, 6), (16, 11)], fill=(96, 64, 42, 255), width=2)
    d.polygon([(17, 8), (23, 5), (22, 10)], fill=(74, 224, 118, 255))
    add_outline(im, (34, 8, 24, 255)); im.save(os.path.join(ITEMS_DIR, "sodom_apple.png"))

    # 8. electric_guitar
    im = new32(); d = ImageDraw.Draw(im)
    # Neck diagonal
    d.line([(14, 17), (26, 5)], fill=(220, 198, 158, 255), width=3)
    d.rectangle([24, 3, 28, 7], fill=(228, 54, 72, 255))
    # Angular rock body
    d.polygon([(5, 18), (13, 12), (19, 17), (16, 26), (7, 27)], fill=(218, 42, 68, 255))
    d.polygon([(8, 18), (13, 14), (16, 18), (13, 23)], fill=(255, 104, 122, 255))
    d.rectangle([10, 19, 13, 21], fill=(240, 248, 255, 255))
    # Crackling cyan lightning bolt around guitar
    d.line([(4, 11), (8, 12), (6, 15)], fill=(96, 244, 255, 255), width=1)
    d.line([(20, 21), (24, 19), (22, 25), (27, 23)], fill=(96, 244, 255, 255), width=1)
    add_outline(im, OUT); im.save(os.path.join(ITEMS_DIR, "electric_guitar.png"))

    # 9. nunchaku
    im = new32(); d = ImageDraw.Draw(im)
    # Chain arch
    for cx, cy in ((13, 7), (16, 5), (19, 7)):
        d.rectangle([cx - 1, cy - 1, cx + 1, cy + 1], fill=(210, 230, 248, 255))
    # Left baton
    d.line([(11, 9), (6, 25)], fill=(54, 68, 94, 255), width=4)
    d.line([(10, 11), (8, 16)], fill=(232, 66, 78, 255), width=3)
    # Right baton
    d.line([(21, 9), (26, 25)], fill=(54, 68, 94, 255), width=4)
    d.line([(22, 11), (24, 16)], fill=(232, 66, 78, 255), width=3)
    px(im, 16, 5, (255, 255, 255, 255))
    add_outline(im, OUT); im.save(os.path.join(ITEMS_DIR, "nunchaku.png"))

    # 10. lucky_horseshoe
    im = new32(); d = ImageDraw.Draw(im)
    for y in range(5, 27):
        for x in range(5, 27):
            dx, dy = x - 16.0, y - 16.5
            r = math.sqrt(dx * dx + dy * dy)
            if 6.2 <= r <= 10.6 and not (dy < -3.5 and abs(dx) < 5.2):
                c = (255, 224, 78, 255) if (dx + dy < 2) else (208, 142, 32, 255)
                if r < 7.4 and dy > 0:
                    c = (255, 248, 184, 255)
                px(im, x, y, c)
    # Nail holes & golden sparkles
    for nx, ny in ((8, 14), (8, 19), (24, 14), (24, 19)):
        px(im, nx, ny, (98, 56, 16, 255))
    for sx, sy in ((16, 6), (6, 6), (26, 8)):
        px(im, sx, sy, (255, 255, 232, 255))
        px(im, sx - 1, sy, (255, 226, 98, 255)); px(im, sx + 1, sy, (255, 226, 98, 255))
        px(im, sx, sy - 1, (255, 226, 98, 255)); px(im, sx, sy + 1, (255, 226, 98, 255))
    add_outline(im, (42, 24, 8, 255)); im.save(os.path.join(ITEMS_DIR, "lucky_horseshoe.png"))

    # 11. critical_hit
    im = new32(); d = ImageDraw.Draw(im)
    pts = []
    for i in range(16):
        ang = i * math.tau / 16.0
        r = 12.5 if i % 2 == 0 else 5.2
        pts.append((16 + math.cos(ang) * r, 16 + math.sin(ang) * r))
    d.polygon(pts, fill=(238, 48, 66, 255))
    pts2 = []
    for i in range(16):
        ang = i * math.tau / 16.0
        r = 8.5 if i % 2 == 0 else 3.5
        pts2.append((16 + math.cos(ang) * r, 16 + math.sin(ang) * r))
    d.polygon(pts2, fill=(255, 206, 62, 255))
    d.ellipse([13, 13, 19, 19], fill=(255, 254, 232, 255))
    add_outline(im, (44, 8, 18, 255)); im.save(os.path.join(ITEMS_DIR, "critical_hit.png"))
    print("Generated all 11 retro 32-bit item icons.")


# ============================================================
# 2. ALL 8 ELEMENTAL SKILL ICONS (32x32)
# ============================================================
def skill_frame(bg_c, rim_c):
    im = new32()
    d = ImageDraw.Draw(im)
    d.rectangle([1, 1, 30, 30], fill=bg_c, outline=rim_c)
    d.rectangle([2, 2, 29, 29], outline=(bg_c[0] + 14, bg_c[1] + 18, bg_c[2] + 24, 255))
    return im


def gen_skills():
    # 1. fireball
    im = skill_frame((28, 10, 12, 255), (255, 114, 42, 255)); d = ImageDraw.Draw(im)
    d.polygon([(5, 26), (14, 11), (22, 18)], fill=(198, 46, 24, 255))
    d.ellipse([12, 7, 26, 21], fill=(255, 118, 34, 255))
    d.ellipse([15, 9, 24, 18], fill=(255, 214, 72, 255))
    d.ellipse([18, 11, 22, 15], fill=(255, 252, 228, 255))
    px(im, 8, 16, (255, 188, 62, 255)); px(im, 14, 24, (255, 126, 38, 255))
    im.save(os.path.join(SKILLS_DIR, "fireball.png"))

    # 2. fire_bind
    im = skill_frame((30, 10, 14, 255), (255, 102, 46, 255)); d = ImageDraw.Draw(im)
    d.ellipse([6, 6, 25, 25], outline=(255, 86, 36, 255), width=3)
    d.ellipse([9, 9, 22, 22], outline=(255, 206, 76, 255), width=2)
    d.line([(6, 16), (25, 16)], fill=(255, 138, 48, 255), width=2)
    d.line([(16, 6), (16, 25)], fill=(255, 138, 48, 255), width=2)
    d.rectangle([14, 14, 18, 18], fill=(255, 250, 214, 255))
    im.save(os.path.join(SKILLS_DIR, "fire_bind.png"))

    # 3. ice_slash
    im = skill_frame((8, 22, 36, 255), (86, 218, 255, 255)); d = ImageDraw.Draw(im)
    d.arc([4, 5, 27, 27], start=210, end=45, fill=(56, 186, 248, 255), width=5)
    d.arc([6, 7, 25, 25], start=215, end=40, fill=(176, 244, 255, 255), width=3)
    d.arc([8, 9, 23, 23], start=225, end=32, fill=(246, 254, 255, 255), width=1)
    for sx, sy in ((22, 8), (25, 14), (11, 22)):
        px(im, sx, sy, (240, 254, 255, 255))
    im.save(os.path.join(SKILLS_DIR, "ice_slash.png"))

    # 4. ice_lance
    im = skill_frame((8, 22, 38, 255), (96, 228, 255, 255)); d = ImageDraw.Draw(im)
    d.polygon([(26, 5), (21, 16), (16, 11)], fill=(198, 248, 255, 255))
    d.line([(6, 25), (23, 8)], fill=(76, 212, 255, 255), width=4)
    d.line([(7, 24), (24, 7)], fill=(238, 254, 255, 255), width=1)
    d.line([(9, 14), (15, 20)], fill=(128, 232, 255, 255), width=2)
    im.save(os.path.join(SKILLS_DIR, "ice_lance.png"))

    # 5. wind_dash
    im = skill_frame((8, 28, 24, 255), (96, 246, 178, 255)); d = ImageDraw.Draw(im)
    for ox, col in ((6, (44, 186, 134, 255)), (12, (108, 248, 186, 255)), (18, (226, 255, 240, 255))):
        d.line([(ox, 8), (ox + 7, 16), (ox, 24)], fill=col, width=3)
    im.save(os.path.join(SKILLS_DIR, "wind_dash.png"))

    # 6. tornado
    im = skill_frame((8, 28, 24, 255), (96, 246, 178, 255)); d = ImageDraw.Draw(im)
    for y, hw, col in ((7, 10, (198, 255, 232, 255)), (11, 8, (112, 248, 188, 255)),
                       (15, 6, (62, 214, 158, 255)), (19, 4, (112, 248, 188, 255)),
                       (23, 2, (198, 255, 232, 255))):
        d.line([(16 - hw, y), (16 + hw, y)], fill=col, width=2)
    px(im, 7, 12, (238, 255, 246, 255)); px(im, 25, 16, (238, 255, 246, 255))
    im.save(os.path.join(SKILLS_DIR, "tornado.png"))

    # 7. earth_pulse
    im = skill_frame((28, 20, 10, 255), (228, 166, 78, 255)); d = ImageDraw.Draw(im)
    d.ellipse([5, 11, 26, 26], outline=(196, 134, 52, 255), width=2)
    d.ellipse([9, 14, 22, 23], outline=(248, 198, 98, 255), width=2)
    d.polygon([(16, 6), (20, 18), (12, 18)], fill=(228, 168, 86, 255))
    d.polygon([(16, 6), (18, 16), (14, 16)], fill=(255, 228, 154, 255))
    im.save(os.path.join(SKILLS_DIR, "earth_pulse.png"))

    # 8. earth_wall
    im = skill_frame((28, 20, 10, 255), (228, 166, 78, 255)); d = ImageDraw.Draw(im)
    d.rectangle([5, 10, 11, 26], fill=(168, 112, 54, 255), outline=(248, 198, 108, 255))
    d.rectangle([12, 6, 20, 26], fill=(198, 136, 64, 255), outline=(255, 224, 138, 255))
    d.rectangle([21, 10, 27, 26], fill=(168, 112, 54, 255), outline=(248, 198, 108, 255))
    d.line([(16, 10), (16, 22)], fill=(96, 240, 255, 255), width=2)
    im.save(os.path.join(SKILLS_DIR, "earth_wall.png"))
    print("Generated all 8 retro 32-bit skill icons.")


# ============================================================
# 3. FRAME-BY-FRAME PIXEL VFX SPRITE SHEETS (sprites/vfx/*.png)
# ============================================================
def gen_vfx():
    # 1. hit_spark.png (4 frames of 64x64 -> 256x64, drawn at 32x32 x2, white/alpha for tinting)
    sheet = Image.new("RGBA", (64 * 4, 64), (0, 0, 0, 0))
    for fi in range(4):
        im = new32(); d = ImageDraw.Draw(im)
        r_in = [1, 4, 7, 10][fi]
        r_out = [6, 11, 14, 15][fi]
        a_hi = [255, 255, 210, 120][fi]
        a_lo = [210, 180, 130, 60][fi]
        if fi < 2:
            d.ellipse([16 - (4 - fi), 16 - (4 - fi), 16 + (4 - fi), 16 + (4 - fi)], fill=(255, 255, 255, a_hi))
        for k in range(8):
            ang = k * (math.tau / 8.0) + (0.2 if k % 2 else 0.0)
            p0 = (16 + math.cos(ang) * r_in, 16 + math.sin(ang) * r_in)
            p1 = (16 + math.cos(ang) * r_out, 16 + math.sin(ang) * r_out)
            d.line([p0, p1], fill=(255, 255, 255, a_hi if k % 2 == 0 else a_lo), width=2 if fi < 2 else 1)
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "hit_spark.png"))

    # 2. burst_ring.png (5 frames of 64x64 -> 320x64, expanding crisp pixelated ring + sparks)
    sheet = Image.new("RGBA", (64 * 5, 64), (0, 0, 0, 0))
    for fi in range(5):
        im = new32()
        rad = [4.0, 7.5, 10.5, 13.0, 14.8][fi]
        thick = [2.2, 2.0, 1.6, 1.2, 0.9][fi]
        alpha = [255, 240, 200, 140, 75][fi]
        for y in range(32):
            for x in range(32):
                dist = math.sqrt((x - 15.5) ** 2 + (y - 15.5) ** 2)
                if abs(dist - rad) <= thick:
                    # Pixelated spark gaps on outer frames
                    if fi >= 3 and (x + y + fi) % 3 == 0:
                        continue
                    a = alpha if abs(dist - rad) <= thick * 0.55 else int(alpha * 0.55)
                    px(im, x, y, (255, 255, 255, a))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "burst_ring.png"))

    # 3. slash_arc.png (5 frames of 64x64 -> 320x64, crisp crescent slash wave)
    sheet = Image.new("RGBA", (64 * 5, 64), (0, 0, 0, 0))
    for fi in range(5):
        im = new32()
        start_a = -1.25 + fi * 0.25
        end_a = 0.2 + fi * 0.32
        alpha = [220, 255, 255, 190, 95][fi]
        for y in range(32):
            for x in range(32):
                dx, dy = x - 11.0, y - 16.0
                r = math.sqrt(dx * dx + dy * dy)
                ang = math.atan2(dy, dx)
                if 10.0 <= r <= 18.0 and start_a <= ang <= end_a:
                    t = (ang - start_a) / max(0.01, (end_a - start_a))
                    edge = 1.0 - abs(r - 14.5) / 3.8
                    if edge > (1.0 - t) * 0.55:
                        a = int(alpha * min(1.0, t * 1.4))
                        px(im, x, y, (255, 255, 255, a))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "slash_arc.png"))

    # 4. death_poof.png (6 frames of 64x64 -> 384x64, pixelated splatter + cyber-dissolve cubes)
    sheet = Image.new("RGBA", (64 * 6, 64), (0, 0, 0, 0))
    rng = random.Random(901)
    bits = [(rng.uniform(0, math.tau), rng.uniform(0.55, 1.0), rng.randint(1, 3)) for _ in range(18)]
    for fi in range(6):
        im = new32(); d = ImageDraw.Draw(im)
        t = fi / 5.0
        if fi < 2:
            r = 8 - fi * 2
            d.ellipse([16 - r, 16 - r, 16 + r, 16 + r], fill=(255, 255, 255, 230 - fi * 60))
        alpha = int(255 * (1.0 - t * 0.85))
        for ang, spd, sz in bits:
            dist = (2.0 + 13.5 * t) * spd
            bx = int(round(16 + math.cos(ang) * dist))
            by = int(round(16 + math.sin(ang) * dist))
            s = max(1, sz - fi // 3)
            d.rectangle([bx - s // 2, by - s // 2, bx + s // 2, by + s // 2], fill=(255, 255, 255, alpha))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "death_poof.png"))

    # 5. pickup_glint.png (4 frames of 32x32 -> 128x32)
    sheet = Image.new("RGBA", (32 * 4, 32), (0, 0, 0, 0))
    for fi in range(4):
        im = new32()
        arms = [3, 6, 9, 4][fi]
        a = [180, 255, 255, 140][fi]
        for k in range(-arms, arms + 1):
            px(im, 16 + k, 16, (255, 255, 255, a))
            px(im, 16, 16 + k, (255, 255, 255, a))
        for dx, dy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
            px(im, 16 + dx, 16 + dy, (255, 255, 255, int(a * 0.75)))
        sheet.paste(im, (fi * 32, 0))
    sheet.save(os.path.join(VFX_DIR, "pickup_glint.png"))
    print("Generated all 5 frame-by-frame pixel VFX sprite sheets.")


if __name__ == "__main__":
    gen_items()
    gen_skills()
    gen_vfx()
    print("ALL RETRO 32-BIT ITEMS, SKILLS & VFX GENERATED!")
