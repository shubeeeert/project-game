# -*- coding: utf-8 -*-
"""Generate retro 32-bit 6-frame animated sprite sheets for all 11 enemies (384x64)
and all 3 bosses (768x128).

Every enemy keeps its exact canonical color, silhouette, face, and defining accessories
from враги.txt / боссы.txt, upgraded to crisp 32-bit pixel art with Bayer dithering,
hue-shifted shading, and genuine frame-by-frame animation.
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


def add_outline(img, outline_col):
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


def fill_slime_body(im, cx, cy, rx, ry, pal, wobble_phase=0.0, wobble_amp=0.06,
                    spiky=0, lobes=False, inner_face_scale=0.68):
    """Draw a 32-bit shaded jelly slime body with inner bright face mask & Bayer dithering."""
    deep, dark, mid, light, face, gloss = pal
    w, h = im.size
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            dx = (x - cx) / rx
            dy = (y - cy) / ry
            ang = math.atan2(dy, dx)
            r_mod = 1.0 + wobble_amp * math.sin(ang * 3.0 + wobble_phase)
            if spiky > 0:
                r_mod += 0.14 * max(0.0, math.cos(ang * spiky + wobble_phase))
            if lobes and dy < 0:
                # Boss1 twin-lobed top head silhouette
                r_mod += 0.12 * math.sin(abs(dx) * math.pi)
            dist = math.sqrt(dx * dx + dy * dy) / r_mod
            if dist <= 1.0:
                # Top-left light vector
                lval = -dx * 0.45 - dy * 0.55
                # Inner lighter face core (iconic style from original game!)
                fdist = math.sqrt((dx * 1.05) ** 2 + ((dy + 0.05) * 1.12) ** 2)
                if fdist < inner_face_scale and dist < 0.85:
                    col = dither_c(light, face, min(1.0, (inner_face_scale - fdist) * 3.0), x, y)
                elif dist > 0.84:
                    col = deep if dy > 0.2 else dark
                elif lval > 0.20:
                    col = dither_c(mid, light, (lval - 0.20) * 2.2, x, y)
                elif lval > -0.22:
                    col = dither_c(dark, mid, (lval + 0.22) / 0.42, x, y)
                else:
                    col = dither_c(deep, dark, (lval + 0.7) / 0.48, x, y)
                im.putpixel((x, y), col)

    # Iconic retro 32-bit glossy top-left highlight blob
    gx = int(round(cx - rx * 0.36))
    gy = int(round(cy - ry * 0.48))
    gr = max(1, int(round(rx * 0.18)))
    for dy in range(-gr, gr + 1):
        for dx in range(-gr, gr + 1):
            if dx * dx + dy * dy <= gr * gr:
                px(im, gx + dx, gy + dy, gloss)
    px(im, gx + gr + 2, gy + 1, gloss)


def draw_droplets(im, cx, bottom_y, col_fill, col_hi, fi, count=3, spread=7):
    for i in range(count):
        phase = (fi + i * 2) % 6
        ox = int(round((i - (count - 1) * 0.5) * spread))
        oy = bottom_y + (1 if phase in (1, 2) else (2 if phase == 3 else 0))
        px(im, cx + ox, oy, col_fill)
        px(im, cx + ox + 1, oy, col_fill)
        px(im, cx + ox, oy - 1, col_hi)


def draw_eyes(im, cx, cy, sep, style, fi, eye_col=(250, 252, 255, 255),
              pupil_col=(18, 12, 28, 255), brow_col=(24, 14, 34, 255)):
    blink = (fi == 5 and style in ("normal", "healer", "big"))
    for sx in (-1, 1):
        ex = int(round(cx + sx * sep))
        ey = int(round(cy))
        if blink:
            for dx in range(-2, 3):
                px(im, ex + dx, ey, pupil_col)
            continue
        r = 2
        if style == "crazy" and sx == 1:
            r = 3
        elif style == "big":
            r = 3
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if dx * dx + dy * dy <= r * r + 1:
                    px(im, ex + dx, ey + dy, eye_col)
        # Animated pupil shift
        pdx = 0
        pdy = 0
        if style == "crazy":
            pdx = (1 if (fi + sx) % 2 == 0 else -1)
            pdy = (1 if (fi // 2) % 2 == 0 else -1)
        elif style == "angry":
            pdx = sx * 0
            pdy = 1 if fi in (2, 3) else 0
        else:
            pdx = 1 if fi in (1, 2) else (-1 if fi in (4, 5) else 0)
        px(im, ex + pdx, ey + pdy, pupil_col)
        px(im, ex + pdx + (1 if r >= 3 else 0), ey + pdy, pupil_col)
        # Eye sparkle
        px(im, ex - 1, ey - 1, (255, 255, 255, 255))

        if style == "angry":
            for k in range(-2, 3):
                by = ey - 3 + (1 if (sx * k < 0) else 0)
                px(im, ex + k, by, brow_col)


def build_enemy_sheet(filename, spec):
    sheet = Image.new("RGBA", (64 * 6, 64), (0, 0, 0, 0))
    kind = spec["kind"]
    pal = spec["pal"]
    out_c = spec["outline"]

    for fi in range(6):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        t = fi / 6.0 * math.tau
        # Squash & stretch bounce per frame!
        if kind == "jumping":
            # Coil -> launch -> apex -> fall -> squash!
            sq_x = [1.15, 0.85, 0.88, 0.94, 1.20, 1.06][fi]
            sq_y = [0.82, 1.18, 1.10, 1.04, 0.78, 0.94][fi]
            y_off = [2.0, -3.5, -5.0, -2.0, 2.5, 0.5][fi]
        elif kind == "fast" or kind == "chaotic":
            sq_x = 1.0 + 0.10 * math.sin(t * 2.0)
            sq_y = 1.0 - 0.10 * math.sin(t * 2.0)
            y_off = -1.2 * abs(math.sin(t))
        elif kind == "charger":
            sq_x = [1.0, 1.08, 1.14, 1.10, 0.96, 1.0][fi]
            sq_y = [1.0, 0.94, 0.90, 0.94, 1.06, 1.0][fi]
            y_off = [0.0, 0.5, 0.8, 0.5, -0.5, 0.0][fi]
        else:
            sq_x = 1.0 + 0.08 * math.sin(t)
            sq_y = 1.0 - 0.08 * math.sin(t)
            y_off = -1.0 * math.sin(t)

        cx = 16.0 + (1.0 if (kind == "charger" and fi in (2, 3)) else 0.0)
        cy = 16.5 + y_off
        rx = spec.get("rx", 10.5) * sq_x
        ry = spec.get("ry", 9.5) * sq_y

        # Spinner rotating razor spikes behind body
        if kind == "spinner":
            d = ImageDraw.Draw(im)
            rot = fi * (math.tau / 12.0)
            for si in range(10):
                ang = rot + si * (math.tau / 10.0)
                bx = cx + math.cos(ang) * (rx * 0.88)
                by = cy + math.sin(ang) * (ry * 0.88)
                tx = cx + math.cos(ang) * (rx + 4.0)
                ty = cy + math.sin(ang) * (ry + 4.0)
                lx = cx + math.cos(ang - 0.18) * (rx * 0.85)
                ly = cy + math.sin(ang - 0.18) * (ry * 0.85)
                rxp = cx + math.cos(ang + 0.18) * (rx * 0.85)
                ryp = cy + math.sin(ang + 0.18) * (ry * 0.85)
                d.polygon([(lx, ly), (tx, ty), (rxp, ryp)], fill=(176, 238, 255, 255))
                px(im, int(round(tx)), int(round(ty)), (248, 254, 255, 255))

        # Main slime body
        fill_slime_body(
            im, cx, cy, rx, ry, pal,
            wobble_phase=t,
            wobble_amp=0.07 if kind != "chaotic" else 0.10,
            spiky=7 if kind == "chaotic" else 0,
            inner_face_scale=0.66 if kind != "shooting" else 0.60,
        )

        # Accessories BEFORE outline so they get unified crisp 32-bit outlines!
        if kind == "elite":
            # Gleaming golden 3-point crown
            cy_top = int(round(cy - ry))
            GOLD_D = (176, 110, 24, 255)
            GOLD = (248, 202, 58, 255)
            GOLD_L = (255, 248, 178, 255)
            for dx in range(-4, 5):
                px(im, int(cx) + dx, cy_top, GOLD_D)
                px(im, int(cx) + dx, cy_top - 1, GOLD)
            for p_x, p_h in ((-4, 3), (0, 4), (4, 3)):
                for h_i in range(2, p_h + 1):
                    px(im, int(cx) + p_x, cy_top - h_i, GOLD_L if (fi % 3 == 0 and p_x == 0) else GOLD)
            # Crown jewel pulse
            px(im, int(cx), cy_top - 1, (90, 240, 255, 255) if fi % 2 == 0 else (255, 92, 130, 255))

        elif kind == "bomber":
            # Coiled dark fuse + crackling animated spark at top-right!
            fx = int(round(cx + 2))
            fy = int(round(cy - ry))
            for k in range(5):
                px(im, fx + k, fy - k, (38, 26, 30, 255))
            sx, sy = fx + 5, fy - 5
            spark_c = (255, 248, 178, 255) if fi % 2 == 0 else (255, 162, 52, 255)
            px(im, sx, sy, (255, 255, 240, 255))
            for ddx, ddy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                px(im, sx + ddx, sy + ddy, spark_c)
            if fi % 2 == 0:
                for ddx, ddy in ((-2, -1), (2, 1), (-1, 2), (1, -2)):
                    px(im, sx + ddx, sy + ddy, (255, 118, 42, 255))

        elif kind == "charger":
            # Twin cyber-bull horns
            htop = int(round(cy - ry + 1))
            for sgn in (-1, 1):
                hx = int(round(cx + sgn * 6))
                for k in range(4):
                    px(im, hx + sgn * k, htop - k, (226, 242, 255, 255) if k >= 2 else (142, 178, 224, 255))
                    px(im, hx + sgn * k, htop - k + 1, (84, 114, 168, 255))
                if fi in (2, 3):
                    px(im, hx + sgn * 4, htop - 4, (96, 242, 255, 255))

        # Bouncing jelly droplets underneath
        draw_droplets(im, int(cx), min(30, int(round(cy + ry + 1))), pal[2], pal[3], fi)

        # Crisp dark pixel outline
        add_outline(im, out_c)

        # Face details AFTER outline
        ey = cy - 1.0
        draw_eyes(im, cx, ey, sep=spec.get("eye_sep", 4.0), style=spec["eye_style"], fi=fi,
                  brow_col=out_c)

        # Mouth / specialized emblem
        my = int(round(cy + 4.5))
        if kind == "normal":
            # Cheerful smile
            for dx in (-2, -1, 0, 1, 2):
                px(im, int(cx) + dx, my + (0 if abs(dx) == 2 else 1), out_c)
        elif kind in ("fast", "spinner"):
            # Zigzag manic mouth
            for dx in range(-3, 4):
                px(im, int(cx) + dx, my + (1 if dx % 2 == 0 else 0), out_c)
        elif kind == "shooting":
            # Glowing purple plasma cannon-mouth that pulses on frames 2-4!
            cr = 2 if fi in (2, 3) else 1
            for dy in range(-2, 3):
                for dx in range(-2, 3):
                    if dx * dx + dy * dy <= 5:
                        px(im, int(cx) + dx, my + dy, out_c)
            for dy in range(-cr, cr + 1):
                for dx in range(-cr, cr + 1):
                    if dx * dx + dy * dy <= cr * cr:
                        c = (242, 198, 255, 255) if (fi in (2, 3) and dx == 0 and dy == 0) else (196, 84, 255, 255)
                        px(im, int(cx) + dx, my + dy, c)
        elif kind == "healer":
            # Iconic glowing white medical cross!
            cross_c = (248, 255, 252, 255) if fi % 2 == 0 else (182, 255, 224, 255)
            for k in range(-3, 4):
                px(im, int(cx) + k, my, cross_c)
                px(im, int(cx) + k, my + 1, cross_c)
            for k in range(-2, 4):
                px(im, int(cx), my + k - 1, cross_c)
                px(im, int(cx) + 1, my + k - 1, cross_c)
            # Orbiting tiny heal plus sparkles
            sx = int(round(cx + math.cos(t) * 12))
            sy = int(round(cy + math.sin(t) * 11))
            px(im, sx, sy, (148, 255, 206, 255))
        elif kind == "summoner":
            # Forehead glowing violet third eye + orbiting arcane rune dots!
            te_y = int(round(cy - 4.5))
            for dy in (-2, -1, 0, 1, 2):
                for dx in (-2, -1, 0, 1, 2):
                    if dx * dx + dy * dy <= 4:
                        px(im, int(cx) + dx, te_y + dy, (250, 240, 255, 255) if dx * dx + dy * dy <= 2 else out_c)
            px(im, int(cx), te_y, (162, 54, 255, 255) if fi % 2 == 0 else (96, 244, 255, 255))
            # Small o-mouth
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    px(im, int(cx) + dx, my + dy, out_c if (dx != 0 or dy != 0) else (120, 44, 130, 255))
            # Orbiting rune particles
            for ri in range(6):
                ra = t + ri * (math.tau / 6.0)
                rxp = int(round(cx + math.cos(ra) * 13.5))
                ryp = int(round(cy + math.sin(ra) * 13.0))
                px(im, rxp, ryp, (238, 178, 255, 255) if (ri + fi) % 2 == 0 else (186, 98, 255, 220))
        elif kind in ("elite", "bomber", "charger"):
            # Round shouting O-mouth
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    px(im, int(cx) + dx, my + dy, out_c if (dx != 0 or dy != 0) else pal[1])
        elif kind == "jumping":
            # Happy wide grin
            for dx in (-3, -2, -1, 0, 1, 2, 3):
                px(im, int(cx) + dx, my + (0 if abs(dx) == 3 else 1), out_c)
        elif kind == "chaotic":
            # Wild jagged grin
            for dx in (-3, -2, -1, 0, 1, 2, 3):
                px(im, int(cx) + dx, my + (1 if dx % 2 == 0 else -1), out_c)

        sheet.paste(im.resize((64, 64), Image.Resampling.NEAREST), (fi * 64, 0))

    out = os.path.join(SPRITES, filename)
    sheet.save(out)
    print("Saved", out, sheet.size)


# ============================================================
# BOSSES (768x128 = 6 frames of 128x128, drawn at crisp 64x64 pixel art x2)
# ============================================================
def build_boss_sheet(filename, boss_id):
    sheet = Image.new("RGBA", (128 * 6, 128), (0, 0, 0, 0))

    if boss_id == 1:
        # Boss 1 «Блёб» — deep burgundy-crimson twin-lobed slime, amber eyes, snapping fangs
        pal = (
            (58, 12, 24, 255),
            (96, 20, 38, 255),
            (142, 30, 52, 255),
            (188, 52, 74, 255),
            (168, 42, 64, 255),
            (255, 198, 198, 255),
        )
        out_c = (24, 6, 14, 255)
        eye_iris = (255, 208, 48, 255)
        eye_rim = (232, 118, 28, 255)
        vein_c = (255, 86, 118, 255)
    elif boss_id == 2:
        # Boss 2 «Раствор» — vivid purple blob, glowing icy-cyan eyes, fanged grin
        pal = (
            (46, 22, 92, 255),
            (76, 44, 142, 255),
            (114, 72, 188, 255),
            (156, 114, 232, 255),
            (138, 96, 214, 255),
            (242, 248, 255, 255),
        )
        out_c = (22, 10, 42, 255)
        eye_iris = (158, 244, 255, 255)
        eye_rim = (72, 194, 232, 255)
        vein_c = (114, 238, 255, 255)
    else:
        # Boss 3 «Микросхема» — dark wine three-eyed cyber-blob, yellow eyes, glowing circuit traces!
        pal = (
            (44, 10, 28, 255),
            (76, 16, 44, 255),
            (112, 26, 62, 255),
            (156, 44, 86, 255),
            (134, 34, 74, 255),
            (255, 196, 222, 255),
        )
        out_c = (20, 6, 16, 255)
        eye_iris = (255, 212, 54, 255)
        eye_rim = (232, 128, 26, 255)
        vein_c = (68, 234, 255, 255)

    for fi in range(6):
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        t = fi / 6.0 * math.tau
        sq_x = 1.0 + 0.06 * math.sin(t)
        sq_y = 1.0 - 0.06 * math.sin(t)
        cx = 32.0
        cy = 31.0 - 1.5 * math.sin(t)
        rx = 23.0 * sq_x
        ry = 21.5 * sq_y

        fill_slime_body(
            im, cx, cy, rx, ry, pal,
            wobble_phase=t, wobble_amp=0.055,
            lobes=(boss_id == 1),
            inner_face_scale=0.58,
        )

        # Cyber microchip circuit veins on Boss 3 (and subtle glowing bio-pores on Boss 1/2)
        if boss_id == 3:
            pulse_c = (168, 250, 255, 255) if fi % 2 == 0 else vein_c
            d = ImageDraw.Draw(im)
            d.line([(16, 24), (20, 20), (20, 14)], fill=pulse_c, width=1)
            d.line([(48, 24), (44, 20), (44, 14)], fill=pulse_c, width=1)
            d.line([(14, 38), (18, 42), (18, 47)], fill=(224, 92, 255, 255), width=1)
            d.line([(50, 38), (46, 42), (46, 47)], fill=(224, 92, 255, 255), width=1)
            for nx, ny in ((20, 14), (44, 14), (18, 47), (46, 47)):
                px(im, nx, ny, (255, 255, 255, 255))
        elif boss_id == 1:
            # Iconic forehead dark warts/spots
            for wx, wy in ((20, 16), (44, 16), (17, 36), (47, 36)):
                for dy in (-2, -1, 0, 1, 2):
                    for dx in (-2, -1, 0, 1, 2):
                        if dx * dx + dy * dy <= 4:
                            px(im, wx + dx, wy + dy, pal[0] if dx + dy >= 0 else pal[2])

        # Dripping boss slime orbs underneath
        for di, ox in enumerate((-15, -8, 9, 15)):
            oy = int(round(cy + ry + 2 + ((fi + di) % 3)))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    if abs(dx) + abs(dy) <= 1:
                        px(im, int(cx) + ox + dx, oy + dy, pal[3] if (dx == 0 and dy == -1) else pal[1])

        add_outline(im, out_c)

        # Eyes!
        eye_positions = [(24, int(cy - 3)), (40, int(cy - 3))]
        if boss_id == 3:
            eye_positions = [(22, int(cy - 2)), (42, int(cy - 2)), (32, int(cy - 8))]

        for ei, (ex, ey) in enumerate(eye_positions):
            erx, ery = (6, 5) if boss_id != 3 else (5, 5)
            for dy in range(-ery, ery + 1):
                for dx in range(-erx, erx + 1):
                    d_norm = (dx / float(erx)) ** 2 + (dy / float(ery)) ** 2
                    if d_norm <= 1.0:
                        if d_norm > 0.72:
                            c = out_c
                        elif d_norm > 0.50:
                            c = eye_rim
                        else:
                            c = eye_iris
                        px(im, ex + dx, ey + dy, c)
            # Pupil
            pdx = 1 if fi in (1, 2) else (-1 if fi in (4, 5) else 0)
            for dy in (-2, -1, 0, 1, 2):
                for dx in (-1, 0, 1):
                    if abs(dx) + abs(dy) <= 2:
                        px(im, ex + pdx + dx, ey + dy, (16, 8, 22, 255))
            px(im, ex + pdx - 1, ey - 1, (255, 255, 255, 255))
            # Angry brow
            for dx in range(-5, 6):
                tilt = (1 if (ei == 0 and dx > 0) or (ei == 1 and dx < 0) else 0)
                if ei == 2:
                    tilt = 0
                px(im, ex + dx, ey - ery - 1 + tilt, out_c)
                px(im, ex + dx, ey - ery + tilt, out_c)

        # Animated chomping fanged maw!
        jaw_open = [6, 7, 8, 7, 5, 6][fi]
        m_top = int(round(cy + 6))
        m_bot = m_top + jaw_open * 2 - 2
        m_left, m_right = int(cx - 11), int(cx + 11)
        for y in range(m_top, m_bot + 1):
            for x in range(m_left, m_right + 1):
                if y in (m_top, m_bot) or x in (m_left, m_right):
                    px(im, x, y, out_c)
                else:
                    # Tongue at bottom center
                    if y > m_bot - 4 and abs(x - cx) < 6:
                        px(im, x, y, (218, 66, 92, 255) if y < m_bot - 1 else (158, 36, 58, 255))
                    else:
                        px(im, x, y, (28, 8, 16, 255))
        # Upper & lower sharp pixel fangs!
        for fx in range(m_left + 2, m_right - 1, 4):
            for fy in range(3):
                for dx in range(-(1 - fy // 2), (2 - fy // 2)):
                    px(im, fx + dx, m_top + 1 + fy, (252, 246, 222, 255))
                    px(im, fx + dx, m_bot - 1 - fy, (242, 234, 202, 255))

        sheet.paste(im.resize((128, 128), Image.Resampling.NEAREST), (fi * 128, 0))

    out = os.path.join(SPRITES, filename)
    sheet.save(out)
    print("Saved", out, sheet.size)


ENEMIES = [
    ("igorik.png", {
        "kind": "normal", "eye_style": "normal", "eye_sep": 4.0,
        "outline": (42, 10, 18, 255),
        "pal": ((118, 28, 42, 255), (168, 46, 60, 255), (218, 76, 84, 255),
                (244, 134, 138, 255), (255, 206, 208, 255), (255, 248, 248, 255)),
    }),
    ("fastenemy.png", {
        "kind": "fast", "eye_style": "crazy", "eye_sep": 4.2, "rx": 11.0, "ry": 8.8,
        "outline": (48, 36, 10, 255),
        "pal": ((128, 96, 22, 255), (178, 144, 42, 255), (226, 194, 72, 255),
                (248, 226, 128, 255), (255, 246, 198, 255), (255, 255, 242, 255)),
    }),
    ("eliteenemy.png", {
        "kind": "elite", "eye_style": "angry", "eye_sep": 4.2, "rx": 11.2, "ry": 9.8,
        "outline": (16, 18, 56, 255),
        "pal": ((44, 52, 138, 255), (68, 82, 188, 255), (96, 114, 228, 255),
                (152, 168, 248, 255), (212, 222, 255, 255), (248, 252, 255, 255)),
    }),
    ("shooting_enemy.png", {
        "kind": "shooting", "eye_style": "angry", "eye_sep": 3.8, "rx": 9.2, "ry": 11.0,
        "outline": (34, 12, 54, 255),
        "pal": ((78, 28, 124, 255), (118, 46, 174, 255), (158, 76, 218, 255),
                (198, 128, 244, 255), (234, 194, 255, 255), (252, 244, 255, 255)),
    }),
    ("jumping_enemy.png", {
        "kind": "jumping", "eye_style": "big", "eye_sep": 4.5, "rx": 11.2, "ry": 8.2,
        "outline": (12, 42, 24, 255),
        "pal": ((28, 108, 52, 255), (48, 158, 78, 255), (84, 214, 114, 255),
                (144, 242, 162, 255), (212, 255, 218, 255), (246, 255, 248, 255)),
    }),
    ("chaotic_enemy.png", {
        "kind": "chaotic", "eye_style": "crazy", "eye_sep": 4.0, "rx": 10.2, "ry": 9.8,
        "outline": (54, 20, 8, 255),
        "pal": ((142, 48, 18, 255), (196, 82, 28, 255), (242, 124, 44, 255),
                (255, 174, 96, 255), (255, 224, 182, 255), (255, 250, 236, 255)),
    }),
    ("bomber_enemy.png", {
        "kind": "bomber", "eye_style": "angry", "eye_sep": 4.0, "rx": 10.2, "ry": 9.6,
        "outline": (48, 14, 16, 255),
        "pal": ((124, 38, 38, 255), (174, 64, 58, 255), (218, 96, 86, 255),
                (244, 152, 142, 255), (255, 212, 206, 255), (255, 248, 246, 255)),
    }),
    ("healer_enemy.png", {
        "kind": "healer", "eye_style": "healer", "eye_sep": 3.8, "rx": 9.8, "ry": 10.5,
        "outline": (10, 48, 40, 255),
        "pal": ((24, 118, 96, 255), (46, 168, 138, 255), (82, 218, 182, 255),
                (148, 244, 218, 255), (212, 255, 242, 255), (248, 255, 252, 255)),
    }),
    ("charger_enemy.png", {
        "kind": "charger", "eye_style": "angry", "eye_sep": 4.4, "rx": 11.4, "ry": 8.6,
        "outline": (14, 26, 62, 255),
        "pal": ((42, 66, 146, 255), (68, 102, 196, 255), (102, 142, 232, 255),
                (156, 188, 248, 255), (214, 230, 255, 255), (246, 252, 255, 255)),
    }),
    ("summoner_enemy.png", {
        "kind": "summoner", "eye_style": "angry", "eye_sep": 4.0, "rx": 9.4, "ry": 10.8,
        "outline": (48, 10, 52, 255),
        "pal": ((118, 28, 124, 255), (168, 52, 174, 255), (214, 88, 214, 255),
                (242, 148, 238, 255), (255, 208, 252, 255), (255, 246, 255, 255)),
    }),
    ("spinner_enemy.png", {
        "kind": "spinner", "eye_style": "crazy", "eye_sep": 4.0, "rx": 9.4, "ry": 9.4,
        "outline": (52, 40, 12, 255),
        "pal": ((124, 98, 30, 255), (168, 138, 52, 255), (212, 182, 84, 255),
                (238, 218, 138, 255), (252, 242, 196, 255), (255, 254, 240, 255)),
    }),
]


if __name__ == "__main__":
    for fname, spec in ENEMIES:
        build_enemy_sheet(fname, spec)
    for b_id in (1, 2, 3):
        build_boss_sheet(f"boss{b_id}.png", b_id)
    print("ALL 11 ENEMY & 3 BOSS 6-FRAME 32-BIT SHEETS GENERATED!")
