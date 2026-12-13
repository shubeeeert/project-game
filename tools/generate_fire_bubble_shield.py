# -*- coding: utf-8 -*-
"""Generate retro 32-bit 4-frame Fire Bubble Shield sprite sheet (256x64)
at sprites/vfx/fire_bubble_shield.png for the "Огненные путы" skill.
Crafted at 32x32 pixel art per frame and upscaled 2x nearest-neighbor to 64x64.
"""
import math
import os
from PIL import Image

ROOT = r"E:\ill-try"
OUT = os.path.join(ROOT, "sprites", "vfx", "fire_bubble_shield.png")


def px(im, x, y, col):
    x = int(round(x))
    y = int(round(y))
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), col)


def draw_frame(im, fi):
    cx, cy = 15.5, 15.5
    r_outer = 13.4
    r_inner = 11.2
    phase = fi * (math.tau / 4.0)

    for y in range(32):
        for x in range(32):
            dx = x - cx
            dy = y - cy
            dist = math.sqrt(dx * dx + dy * dy)
            ang = math.atan2(dy, dx)
            # Subtle organic flame wobble along outer rim
            wobble = 0.65 * math.sin(ang * 5.0 + phase) + 0.35 * math.cos(ang * 3.0 - phase)
            r_eff = r_outer + wobble

            if dist <= r_eff:
                if dist >= r_inner:
                    # Bright fiery outer shell rim
                    t = (dist - r_inner) / max(0.1, (r_eff - r_inner))
                    if t > 0.72:
                        col = (255, 102, 26, 235)
                    elif t > 0.35:
                        col = (255, 178, 44, 245)
                    else:
                        col = (255, 242, 138, 230)
                    px(im, x, y, col)
                else:
                    # Translucent warm fiery interior so player remains clearly visible
                    edge_fade = dist / r_inner
                    alpha = int(34 + 46 * (edge_fade ** 2))
                    px(im, x, y, (255, 118, 32, alpha))

    # Crisp specular highlight arc on top-left of bubble
    for i in range(6):
        ang = -2.45 + i * 0.14 + (0.04 if fi % 2 == 0 else -0.04)
        hx = cx + math.cos(ang) * 9.3
        hy = cy + math.sin(ang) * 9.3
        px(im, hx, hy, (255, 252, 210, 235))
        if 1 <= i <= 4:
            px(im, hx + 0.6, hy + 0.6, (255, 224, 112, 190))

    # 4 orbiting pixel flame wisps around the bubble perimeter
    for k in range(4):
        ang = phase + k * (math.tau / 4.0)
        fx = cx + math.cos(ang) * 14.0
        fy = cy + math.sin(ang) * 14.0
        px(im, fx, fy, (255, 248, 178, 255))
        px(im, fx - math.sin(ang) * 1.1, fy + math.cos(ang) * 1.1, (255, 134, 34, 230))
        px(im, fx + math.cos(ang) * 1.0, fy + math.sin(ang) * 1.0, (255, 84, 24, 210))


def main():
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    sheet = Image.new("RGBA", (256, 64), (0, 0, 0, 0))
    for fi in range(4):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        draw_frame(im, fi)
        up = im.resize((64, 64), Image.NEAREST)
        sheet.paste(up, (fi * 64, 0))
    sheet.save(OUT)
    print(f"Saved {OUT}")


if __name__ == "__main__":
    main()
