# -*- coding: utf-8 -*-
"""Generate 14 retro 32-bit frame-by-frame animated sprite & VFX sheets for
character skills and enemy/boss attacks (Fireball, Earth Wall, Tornado, Fire Bind,
Earth Pulse, Ice Lance, Wind Dash, Explosions, Bullets, Boss Orbs/Lasers/Debris,
Heal Aura, and Summon Portal).
"""
import math
import os
import random
from PIL import Image, ImageDraw

ROOT = r"E:\ill-try"
VFX_DIR = os.path.join(ROOT, "sprites", "vfx")
os.makedirs(VFX_DIR, exist_ok=True)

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


def add_outline(im, out_c=(14, 10, 22, 255)):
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


# 1. Fireball projectile (4 frames of 64x64 -> 256x64, facing +X)
def gen_fireball_proj():
    sheet = Image.new("RGBA", (64 * 4, 64), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        phase = fi * (math.tau / 4.0)
        # Roaring flame tail stretching left (x=3..20)
        for y in range(6, 26):
            for x in range(3, 28):
                # Comet teardrop distance
                dx = x - 20.5
                dy = y - 16.0
                if dx >= 0:
                    dist = math.sqrt((dx / 6.5) ** 2 + (dy / 6.5) ** 2)
                else:
                    # Tapering wavy flame tail
                    tail_t = -dx / 17.0
                    wave = math.sin(tail_t * 5.0 - phase) * 2.2 * tail_t
                    half_h = max(0.5, 6.4 * (1.0 - tail_t * 0.85))
                    dist = math.sqrt(tail_t * 0.62 + ((dy - wave) / half_h) ** 2)
                if dist <= 1.0:
                    if dist < 0.34 and dx > -3:
                        col = (255, 252, 226, 255)
                    elif dist < 0.58:
                        col = (255, 214, 68, 255)
                    elif dist < 0.80:
                        col = (255, 114, 30, 255)
                    else:
                        col = (204, 38, 24, 255)
                    px(im, x, y, col)
        add_outline(im, (46, 10, 12, 255))
        # Detaching ember sparks behind tail
        for ei in range(4):
            ex = 2 + ((ei * 4 + fi * 3) % 10)
            ey = 10 + ((ei * 5 + fi * 2) % 13)
            px(im, ex, ey, (255, 224, 96, 255) if (ei + fi) % 2 == 0 else (255, 104, 34, 220))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "fireball_proj.png"))


# 2. Fire Explosion (6 frames of 64x64 -> 384x64)
def gen_fire_explosion():
    sheet = Image.new("RGBA", (64 * 6, 64), (0, 0, 0, 0))
    rng = random.Random(404)
    puffs = [(rng.uniform(0, math.tau), rng.uniform(0.3, 0.9), rng.uniform(2.5, 5.2)) for _ in range(10)]
    for fi in range(6):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        t = fi / 5.0
        # Shockwave ring
        ring_r = 5.0 + t * 10.5
        if fi < 5:
            for a_deg in range(0, 360, 8):
                a = math.radians(a_deg)
                rx = int(round(16 + math.cos(a) * ring_r))
                ry = int(round(16 + math.sin(a) * ring_r))
                px(im, rx, ry, (255, 198, 72, int(230 * (1.0 - t * 0.7))))
        # Multi-lobed fiery clouds
        for ang, sp, rad in puffs:
            dist = (1.5 + t * 10.5) * sp
            cx = 16 + math.cos(ang) * dist
            cy = 16 + math.sin(ang) * dist
            r = rad * (1.25 - t * 0.65)
            if r < 0.8:
                continue
            if fi == 0:
                c = (255, 252, 220, 255)
            elif fi == 1:
                c = (255, 214, 72, 255)
            elif fi == 2:
                c = (255, 118, 32, 255)
            elif fi == 3:
                c = (212, 46, 28, 240)
            elif fi == 4:
                c = (128, 32, 36, 195)
            else:
                c = (68, 34, 48, 130)
            d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=c)
        # Bright center flash on early frames
        if fi < 3:
            cr = [8, 6, 3][fi]
            d.ellipse([16 - cr, 16 - cr, 16 + cr, 16 + cr], fill=(255, 252, 232, 255))
        if fi < 4:
            add_outline(im, (48, 12, 14, 230))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "fire_explosion.png"))


# 3. Fire Bind Rune (4 frames of 64x64 -> 256x64)
def gen_fire_bind_rune():
    sheet = Image.new("RGBA", (64 * 4, 64), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        rot = fi * (math.tau / 16.0)
        # Outer blazing circle
        for a_deg in range(0, 360, 6):
            a = math.radians(a_deg)
            rx = int(round(16 + math.cos(a) * 13.5))
            ry = int(round(16 + math.sin(a) * 13.5))
            c = (255, 212, 74, 255) if (a_deg // 12 + fi) % 2 == 0 else (255, 92, 32, 255)
            px(im, rx, ry, c)
        # Inner rotating flame-chain diamond
        pts = [(16 + math.cos(rot + k * math.pi * 0.5) * 11.0,
                16 + math.sin(rot + k * math.pi * 0.5) * 11.0) for k in range(4)]
        d.polygon(pts, outline=(255, 138, 42, 255))
        pts2 = [(16 + math.cos(-rot + math.pi * 0.25 + k * math.pi * 0.5) * 9.0,
                 16 + math.sin(-rot + math.pi * 0.25 + k * math.pi * 0.5) * 9.0) for k in range(4)]
        d.polygon(pts2, outline=(255, 224, 96, 255))
        # 4 pulsing corner embers
        for k in range(4):
            a = rot + k * math.pi * 0.5
            ex = int(round(16 + math.cos(a) * 12.5))
            ey = int(round(16 + math.sin(a) * 12.5))
            d.rectangle([ex - 1, ey - 1, ex + 1, ey + 1], fill=(255, 252, 216, 255))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "fire_bind_rune.png"))


# 4. Earth Wall Pillar Segment (4 frames of 64x64 -> 256x64, tiled 3x horizontally for 192px Earth Wall!)
def gen_earth_wall_pillar():
    sheet = Image.new("RGBA", (64 * 4, 64), (0, 0, 0, 0))
    OUT = (18, 12, 16, 255)
    DEEP = (58, 38, 26, 255)
    DARK = (96, 62, 38, 255)
    MID = (144, 96, 54, 255)
    LIGHT = (196, 140, 78, 255)
    RIM = (242, 198, 122, 255)
    RUNE_DIM = (224, 152, 46, 255)
    RUNE_HOT = (255, 238, 128, 255)
    CYAN = (82, 234, 255, 255)

    for fi in range(4):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        # Armored cyber-basalt slab (y=7..25, x=1..30)
        for y in range(7, 25):
            for x in range(1, 31):
                # Craggy rock notch profile on top/bottom
                if y == 7 and (x % 7 in (0, 6)):
                    continue
                if y == 24 and (x % 8 in (0, 7)):
                    continue
                if y <= 9:
                    col = RIM if x < 24 else LIGHT
                elif y == 10:
                    col = LIGHT
                elif y >= 22:
                    col = DEEP
                elif y >= 19:
                    col = DARK if bayer(x, y) > 0.35 else DEEP
                else:
                    col = MID if bayer(x, y) > 0.35 else DARK
                # Vertical armored stone seam cracks
                if x in (10, 21) and 9 <= y <= 22:
                    col = DEEP
                elif x in (11, 22) and 10 <= y <= 21:
                    col = LIGHT
                px(im, x, y, col)
        # Glowing cyber-seismic runes pulsing across frames!
        rune_c = RUNE_HOT if fi in (1, 2) else RUNE_DIM
        edge_c = CYAN if fi % 2 == 0 else (44, 168, 206, 255)
        for rx in (5, 16, 26):
            for ry in range(12, 20):
                px(im, rx, ry, rune_c if ((rx + ry + fi) % 3 != 0) else RIM)
            px(im, rx - 1, 15, rune_c); px(im, rx + 1, 15, rune_c)
        # Glowing cyber-conduit strip along top edge
        for x in range(3, 29, 2):
            px(im, x, 8, edge_c)
        add_outline(im, OUT)
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "earth_wall_pillar.png"))


# 5. Earth Pulse Quake (5 frames of 64x64 -> 320x64)
def gen_earth_pulse_quake():
    sheet = Image.new("RGBA", (64 * 5, 64), (0, 0, 0, 0))
    for fi in range(5):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        t = fi / 4.0
        r_ring = 4.0 + t * 11.0
        a_ring = clamp(255 * (1.0 - t * 0.65))
        # Jagged rocky shockwave ring
        pts = []
        for k in range(16):
            ang = k * math.tau / 16.0
            rr = r_ring + (2.0 if k % 2 == 0 else -1.2)
            pts.append((16 + math.cos(ang) * rr, 16 + math.sin(ang) * rr))
        d.polygon(pts, outline=(242, 186, 86, a_ring))
        # Rising basalt spike triangles around ring
        for k in range(8):
            ang = k * math.tau / 8.0 + 0.2
            bx = 16 + math.cos(ang) * (r_ring * 0.85)
            by = 16 + math.sin(ang) * (r_ring * 0.85)
            tx = 16 + math.cos(ang) * (r_ring + 3.5 - t * 2.0)
            ty = 16 + math.sin(ang) * (r_ring + 3.5 - t * 2.0)
            perp_x, perp_y = -math.sin(ang) * 2.0, math.cos(ang) * 2.0
            c = (218, 154, 72, a_ring) if k % 2 == 0 else (158, 102, 52, a_ring)
            d.polygon([(bx - perp_x, by - perp_y), (tx, ty), (bx + perp_x, by + perp_y)], fill=c)
            px(im, int(round(tx)), int(round(ty)), (255, 238, 168, a_ring))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "earth_pulse_quake.png"))


# 6. Tornado Vortex (6 frames of 64x64 -> 384x64)
def gen_tornado_vortex():
    sheet = Image.new("RGBA", (64 * 6, 64), (0, 0, 0, 0))
    for fi in range(6):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        phase = fi * (math.tau / 6.0)
        # Concentric spiral wind arcs + bright core
        for y in range(2, 30):
            for x in range(2, 30):
                dx, dy = x - 15.5, y - 15.5
                r = math.sqrt(dx * dx + dy * dy)
                if r < 1.5 or r > 14.5:
                    continue
                ang = math.atan2(dy, dx)
                spiral = math.sin(ang * 3.0 - r * 0.65 - phase)
                if spiral > 0.35:
                    if r < 5.5:
                        c = (232, 255, 246, 240)
                    elif r < 10.0:
                        c = (116, 252, 194, 215)
                    else:
                        c = (56, 206, 152, 165)
                    px(im, x, y, c)
        # Orbiting wind-debris pixel flecks
        for di in range(6):
            da = phase * 1.5 + di * (math.tau / 6.0)
            dr = 7.0 + (di % 3) * 3.0
            px(im, int(round(16 + math.cos(da) * dr)), int(round(16 + math.sin(da) * dr)), (242, 255, 250, 255))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "tornado_vortex.png"))


# 7. Ice Lance Spear (4 frames of 64x64 -> 256x64, facing +X)
def gen_ice_lance_spear():
    sheet = Image.new("RGBA", (64 * 4, 64), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Crystalline lance shaft & piercing diamond tip pointing right
        d.polygon([(30, 16), (20, 10), (16, 13), (3, 14), (3, 18), (16, 19), (20, 22)], fill=(56, 188, 244, 245))
        d.polygon([(28, 16), (20, 12), (6, 15), (6, 17), (20, 20)], fill=(154, 238, 255, 255))
        d.line([(8, 16), (28, 16)], fill=(246, 254, 255, 255), width=2)
        add_outline(im, (14, 48, 86, 255))
        # Shimmering frost shards trailing behind
        for si in range(5):
            sx = 2 + ((si * 5 + fi * 3) % 14)
            sy = 9 + ((si * 7 + fi * 2) % 15)
            px(im, sx, sy, (226, 252, 255, 255) if (si + fi) % 2 == 0 else (94, 224, 255, 210))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "ice_lance_spear.png"))


# 8. Wind Dash Gust (4 frames of 64x64 -> 256x64, facing +X)
def gen_wind_dash_gust():
    sheet = Image.new("RGBA", (64 * 4, 64), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        shift = fi * 2
        a = [245, 230, 180, 110][fi]
        for ox, col in ((6 + shift, (56, 204, 148, a)), (12 + shift, (124, 252, 196, a)), (18 + shift, (236, 255, 246, a))):
            if ox < 26:
                d.line([(ox - 4, 8), (ox + 4, 16), (ox - 4, 24)], fill=col, width=2)
        for y in (11, 16, 21):
            d.line([(2 + fi * 2, y), (10 + fi * 2, y)], fill=(142, 255, 208, a), width=1)
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "wind_dash_gust.png"))


# 9. Enemy Bullet Orb (4 frames of 32x32 -> 128x32, white/light-core tintable via modulate!)
def gen_enemy_bullet_orb():
    sheet = Image.new("RGBA", (32 * 4, 32), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        r = [5.2, 5.8, 5.2, 4.7][fi]
        for y in range(16):
            for x in range(16):
                dist = math.sqrt((x - 7.5) ** 2 + (y - 7.5) ** 2)
                if dist <= r:
                    if dist < 2.1:
                        col = (255, 255, 255, 255)
                    elif dist < 3.7:
                        col = (228, 228, 242, 255)
                    else:
                        col = (165, 165, 195, 245)
                    px(im, x, y, col)
        add_outline(im, (24, 14, 36, 255))
        # Orbiting tiny spark pixel
        ang = fi * math.pi * 0.5
        px(im, int(round(7.5 + math.cos(ang) * 6.5)), int(round(7.5 + math.sin(ang) * 6.5)), (255, 255, 255, 230))
        sheet.paste(im.resize((32, 32), Image.Resampling.NEAREST), (fi * 32, 0))
    sheet.save(os.path.join(VFX_DIR, "enemy_bullet_orb.png"))


# 10. Boss Homing Orb (4 frames of 48x48 -> 192x48)
def gen_boss_homing_orb():
    sheet = Image.new("RGBA", (48 * 4, 48), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
        phase = fi * math.pi * 0.5
        for y in range(24):
            for x in range(24):
                dx, dy = x - 11.5, y - 11.5
                dist = math.sqrt(dx * dx + dy * dy)
                if dist <= 8.2:
                    if dist < 3.0:
                        c = (255, 252, 255, 255)
                    elif dist < 5.8:
                        c = (228, 128, 255, 255)
                    else:
                        c = (138, 42, 196, 255)
                    px(im, x, y, c)
        add_outline(im, (28, 8, 44, 255))
        # 3 rotating cyan-violet plasma satellites
        for k in range(3):
            a = phase + k * (math.tau / 3.0)
            sx = int(round(11.5 + math.cos(a) * 9.5))
            sy = int(round(11.5 + math.sin(a) * 9.5))
            px(im, sx, sy, (148, 244, 255, 255))
            px(im, sx + 1, sy, (216, 112, 255, 210))
        sheet.paste(im.resize((48, 48), Image.Resampling.NEAREST), (fi * 48, 0))
    sheet.save(os.path.join(VFX_DIR, "boss_homing_orb.png"))


# 11. Boss Debris Microchip (4 frames of 48x48 -> 192x48)
def gen_boss_debris_chip():
    sheet = Image.new("RGBA", (48 * 4, 48), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Metallic contact pins
        pin_c = (182, 224, 240, 255) if fi % 2 == 0 else (98, 242, 198, 255)
        for p in (7, 11, 15):
            d.line([(p, 2), (p, 5)], fill=pin_c, width=1)
            d.line([(p, 18), (p, 21)], fill=pin_c, width=1)
            d.line([(2, p), (5, p)], fill=pin_c, width=1)
            d.line([(18, p), (21, p)], fill=pin_c, width=1)
        # Dark silicon body
        d.rectangle([5, 5, 18, 18], fill=(14, 44, 42, 255), outline=(72, 236, 178, 255))
        d.rectangle([7, 7, 16, 16], fill=(22, 68, 60, 255))
        # Glowing core + animated trace pulse
        core_c = (244, 255, 250, 255) if fi in (0, 2) else (106, 255, 206, 255)
        d.rectangle([10, 10, 13, 13], fill=core_c)
        px(im, 8 + fi * 2, 8, (255, 92, 168, 255))
        px(im, 15 - fi * 2, 15, (86, 238, 255, 255))
        add_outline(im, (8, 14, 18, 255))
        sheet.paste(im.resize((48, 48), Image.Resampling.NEAREST), (fi * 48, 0))
    sheet.save(os.path.join(VFX_DIR, "boss_debris_chip.png"))


# 12. Boss Laser Beam Bolt (4 frames of 64x32 -> 256x32, facing +X, head near right)
def gen_boss_laser_beam():
    sheet = Image.new("RGBA", (64 * 4, 32), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (32, 16), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Crackling crimson-magenta energy bolt
        d.rectangle([2, 5, 26, 10], fill=(255, 58, 118, 170))
        d.rectangle([4, 6, 27, 9], fill=(255, 112, 158, 240))
        d.rectangle([6, 7, 28, 8], fill=(255, 248, 252, 255))
        # Energy flare head
        r = 4 if fi % 2 == 0 else 3
        d.ellipse([26 - r, 8 - r, 26 + r, 8 + r], fill=(255, 92, 146, 245))
        d.ellipse([24, 6, 28, 10], fill=(255, 252, 255, 255))
        # Crackling spark arcs along shaft
        for x in range(4 + fi * 2, 24, 6):
            px(im, x, 4 if (x + fi) % 2 == 0 else 11, (255, 224, 242, 255))
        sheet.paste(im.resize((64, 32), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "boss_laser_beam.png"))


# 13. Healer Aura (4 frames of 64x64 -> 256x64)
def gen_healer_aura():
    sheet = Image.new("RGBA", (64 * 4, 64), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        a = [235, 255, 210, 130][fi]
        # Expanding green ring
        rad = 7.0 + fi * 2.2
        for deg in range(0, 360, 8):
            ang = math.radians(deg)
            px(im, int(round(16 + math.cos(ang) * rad)), int(round(16 + math.sin(ang) * rad)), (92, 255, 168, a))
        # Rising tiny pixel '+' symbols
        for cx, cy in ((10, 20), (16, 16), (22, 19)):
            yy = cy - fi * 3
            for k in (-2, -1, 0, 1, 2):
                px(im, cx + k, yy, (198, 255, 222, a))
                px(im, cx, yy + k, (198, 255, 222, a))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "healer_aura.png"))


# 14. Summon Portal (6 frames of 64x64 -> 384x64)
def gen_summon_portal():
    sheet = Image.new("RGBA", (64 * 6, 64), (0, 0, 0, 0))
    for fi in range(6):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        phase = fi * (math.tau / 6.0)
        scale = [0.45, 0.78, 1.0, 1.0, 0.85, 0.50][fi]
        alpha = [200, 245, 255, 255, 200, 120][fi]
        for y in range(2, 30):
            for x in range(2, 30):
                dx, dy = (x - 15.5) / scale, (y - 15.5) / scale
                r = math.sqrt(dx * dx + dy * dy)
                if r > 13.5:
                    continue
                ang = math.atan2(dy, dx)
                swirl = math.sin(ang * 4.0 + r * 0.6 - phase)
                if r < 4.0:
                    px(im, x, y, (248, 224, 255, alpha))
                elif abs(r - 12.0) < 1.3:
                    px(im, x, y, (226, 98, 255, alpha))
                elif swirl > 0.25:
                    px(im, x, y, (172, 66, 242, int(alpha * 0.85)))
                elif r < 11.5:
                    px(im, x, y, (44, 12, 68, int(alpha * 0.7)))
        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))
    sheet.save(os.path.join(VFX_DIR, "summon_portal.png"))


if __name__ == "__main__":
    gen_fireball_proj()
    gen_fire_explosion()
    gen_fire_bind_rune()
    gen_earth_wall_pillar()
    gen_earth_pulse_quake()
    gen_tornado_vortex()
    gen_ice_lance_spear()
    gen_wind_dash_gust()
    gen_enemy_bullet_orb()
    gen_boss_homing_orb()
    gen_boss_debris_chip()
    gen_boss_laser_beam()
    gen_healer_aura()
    gen_summon_portal()
    print("GENERATED ALL 14 RETRO 32-BIT SKILL & ENEMY ATTACK VFX SHEETS!")
