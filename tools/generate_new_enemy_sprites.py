# -*- coding: utf-8 -*-
"""Генерация спрайтов 5 новых врагов.

Каждый враг получает уникальный цвет, форму и выражение лица.
Стиль общий: желеобразное тело, блик, глаза, тёмный контур.

Запуск: python tools/generate_new_enemy_sprites.py
Выход: sprites/spike_enemy.png, sprites/ice_enemy.png, sprites/ghost_enemy.png,
       sprites/tank_enemy.png, sprites/healer_enemy.png
"""
import colorsys
import math
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "sprites")
SIZE = 512
CX, CY = SIZE // 2, SIZE // 2 + 20


def hsv(h, s, v, a=255):
    r, g, b = colorsys.hsv_to_rgb(h % 1.0, s, v)
    return (int(r * 255), int(g * 255), int(b * 255), a)


def blob_points(rng, rx, ry, amp, spikes, squash_bottom):
    phases = [rng.uniform(0, math.tau) for _ in range(spikes)]
    freqs = [rng.randint(2, 5) for _ in range(spikes)]
    amps = [rng.uniform(0.4, 1.0) for _ in range(spikes)]
    pts = []
    for i in range(180):
        t = math.tau * i / 180
        noise = sum(a * math.sin(f * t + p) for a, f, p in zip(amps, freqs, phases))
        r = 1.0 + amp * noise / sum(amps)
        x = CX + math.cos(t) * rx * r
        y = CY + math.sin(t) * ry * r
        if math.sin(t) > 0:
            y = CY + (y - CY) * squash_bottom
        pts.append((x, y))
    return pts


def draw_slime(path, hue, rx, ry, amp, spikes, squash_bottom, eye_style, seed, crown=False, spikes_on_body=False):
    rng = random.Random(seed)
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    body = blob_points(rng, rx, ry, amp, spikes, squash_bottom)
    outline = hsv(hue, 0.75, 0.35)
    fill = hsv(hue, 0.62, 0.82, 240)
    d.polygon(body, fill=fill, outline=outline, width=7)

    # Внутреннее свечение.
    inner = blob_points(random.Random(seed + 1), rx * 0.72, ry * 0.68, amp * 0.6, spikes, squash_bottom)
    inner = [(x, y - 18) for x, y in inner]
    d.polygon(inner, fill=hsv(hue, 0.45, 0.95, 110))

    # Блик.
    d.ellipse((CX - rx * 0.55, CY - ry * 0.85, CX - rx * 0.05, CY - ry * 0.35),
              fill=(255, 255, 255, 130))
    d.ellipse((CX + rx * 0.25, CY - ry * 0.55, CX + rx * 0.45, CY - ry * 0.3),
              fill=(255, 255, 255, 80))

    # Глаза.
    ex, ey = rx * 0.34, ry * 0.18
    if eye_style == "angry":
        for sx in (-1, 1):
            d.ellipse((CX + sx * ex - 34, CY - ey - 30, CX + sx * ex + 34, CY - ey + 34), fill=(255, 255, 255, 255))
            d.ellipse((CX + sx * ex - 12 + sx * 6, CY - ey - 8, CX + sx * ex + 16 + sx * 6, CY - ey + 20), fill=(25, 15, 35, 255))
            d.line((CX + sx * ex - 36, CY - ey - 40 + sx * 8, CX + sx * ex + 30, CY - ey - 34 - sx * 8), fill=outline, width=9)
    elif eye_style == "big":
        for sx in (-1, 1):
            d.ellipse((CX + sx * ex - 40, CY - ey - 40, CX + sx * ex + 40, CY - ey + 40), fill=(255, 255, 255, 255))
            d.ellipse((CX + sx * ex - 16, CY - ey - 14, CX + sx * ex + 16, CY - ey + 18), fill=(20, 30, 20, 255))
            d.ellipse((CX + sx * ex - 4, CY - ey - 10, CX + sx * ex + 8, CY - ey + 2), fill=(255, 255, 255, 255))
    elif eye_style == "crazy":
        sizes = (30, 46)
        for sx, r in zip((-1, 1), sizes):
            d.ellipse((CX + sx * ex - r, CY - ey - r, CX + sx * ex + r, CY - ey + r), fill=(255, 255, 255, 255))
            px, py = rng.randint(-10, 10), rng.randint(-8, 8)
            d.ellipse((CX + sx * ex - 12 + px, CY - ey - 12 + py, CX + sx * ex + 12 + px, CY - ey + 12 + py), fill=(35, 15, 10, 255))
    elif eye_style == "ghost":
        # Пустые глаза-овалa с зрачками-точками.
        for sx in (-1, 1):
            d.ellipse((CX + sx * ex - 30, CY - ey - 35, CX + sx * ex + 30, CY - ey + 35), fill=(200, 220, 255, 200))
            d.ellipse((CX + sx * ex - 10, CY - ey - 8, CX + sx * ex + 10, CY - ey + 12), fill=(255, 255, 255, 255))
            d.ellipse((CX + sx * ex - 4, CY - ey - 4, CX + sx * ex + 4, CY - ey + 4), fill=(40, 40, 80, 255))
    elif eye_style == "tank":
        # Маленькие злые глазки.
        for sx in (-1, 1):
            d.ellipse((CX + sx * ex - 22, CY - ey - 25, CX + sx * ex + 22, CY - ey + 25), fill=(255, 255, 255, 255))
            d.ellipse((CX + sx * ex - 10, CY - ey - 12, CX + sx * ex + 10, CY - ey + 12), fill=(20, 10, 5, 255))
            d.line((CX + sx * ex - 24, CY - ey - 28, CX + sx * ex + 18, CY - ey - 22), fill=outline, width=5)
    elif eye_style == "healer":
        # Мягкие спокойные глаза.
        for sx in (-1, 1):
            d.ellipse((CX + sx * ex - 30, CY - ey - 30, CX + sx * ex + 30, CY - ey + 30), fill=(255, 255, 255, 255))
            d.ellipse((CX + sx * ex - 14, CY - ey - 14, CX + sx * ex + 14, CY - ey + 14), fill=(180, 240, 200, 255))
            d.ellipse((CX + sx * ex - 6, CY - ey - 6, CX + sx * ex + 6, CY - ey + 6), fill=(255, 255, 255, 255))

    # Спайки на теле (для spike_enemy).
    if spikes_on_body:
        spike_count = 12
        for i in range(spike_count):
            angle = math.tau * i / spike_count
            tip_dist = rx * 1.15
            base_dist = rx * 0.95
            tip_x = CX + math.cos(angle) * tip_dist
            tip_y = CY + math.sin(angle) * tip_dist * 0.85
            base_x = CX + math.cos(angle) * base_dist
            base_y = CY + math.sin(angle) * base_dist * 0.85
            d.polygon([(base_x, base_y), (tip_x, tip_y),
                       (CX + math.cos(angle + 0.15) * base_dist, CY + math.sin(angle + 0.15) * base_dist * 0.85)],
                      fill=outline, outline=outline, width=2)

    # Корона (для tank_enemy).
    if crown:
        top = CY - ry - 10
        cw, ch = 46, 34
        d.polygon([
            (CX - cw, top + ch),
            (CX - cw, top),
            (CX - cw * 0.5, top + ch * 0.45),
            (CX, top - ch * 0.35),
            (CX + cw * 0.5, top + ch * 0.45),
            (CX + cw, top),
            (CX + cw, top + ch),
        ], fill=(255, 205, 70, 255), outline=outline, width=5)

    # Рот для healer (крест).
    if eye_style == "healer":
        d.line([(CX - 18, CY + ry * 0.25), (CX + 18, CY + ry * 0.25)], fill=(255, 255, 255, 200), width=4)
        d.line([(CX, CY + ry * 0.25 - 12), (CX, CY + ry * 0.25 + 12)], fill=(255, 255, 255, 200), width=4)

    # Капли снизу.
    for _ in range(3):
        dx = rng.randint(-int(rx * 0.7), int(rx * 0.7))
        dy = rng.randint(int(ry * 0.72), int(ry * 0.95))
        r = rng.randint(8, 16)
        d.ellipse((CX + dx - r, CY + dy - r, CX + dx + r, CY + dy + r), fill=fill, outline=outline, width=4)

    img.save(path)
    print("saved", path)


os.makedirs(OUT, exist_ok=True)

# 1. SpikeEnemy — серебристо-серый слайм с шипами, злые глаза
draw_slime(os.path.join(OUT, "spike_enemy.png"), hue=0.0, rx=155, ry=165,
           amp=0.12, spikes=5, squash_bottom=0.85, eye_style="angry", seed=101,
           spikes_on_body=True)

# 2. IceEnemy — бледно-голубой полупрозрачный слайм, спокойные глаза
draw_slime(os.path.join(OUT, "ice_enemy.png"), hue=0.55, rx=145, ry=155,
           amp=0.08, spikes=3, squash_bottom=0.80, eye_style="ghost", seed=202)

# 3. GhostEnemy — полупрозрачный фиолетовый слайм, призрачные глаза
draw_slime(os.path.join(OUT, "ghost_enemy.png"), hue=0.82, rx=130, ry=140,
           amp=0.15, spikes=4, squash_bottom=0.75, eye_style="ghost", seed=303)

# 4. TankEnemy — большой тёмно-красный слайм с короной, маленькие злые глаза
draw_slime(os.path.join(OUT, "tank_enemy.png"), hue=0.0, rx=190, ry=175,
           amp=0.18, spikes=7, squash_bottom=0.90, eye_style="tank", seed=404,
           crown=True)

# 5. HealerEnemy — зелёно-белый слайм, мягкие глаза, крест-рот
draw_slime(os.path.join(OUT, "healer_enemy.png"), hue=0.33, rx=150, ry=160,
           amp=0.10, spikes=4, squash_bottom=0.82, eye_style="healer", seed=505)
