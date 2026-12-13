# -*- coding: utf-8 -*-
"""Generate retro 32-bit 3-frame door sprite sheets (192x32 -> 3 frames of 64x32)
for all 3 floors:
  - sprites/cyber_door_f1.png (Floor 1: Dark Cyber-Neon Bulkhead Gate)
  - sprites/cyber_door_f2.png (Floor 2: Motherboard PCB Bus Gate)
  - sprites/cyber_door_f3.png (Floor 3: Desktop Cyber-OS Portal Gate)

Frame 0 = OPEN
Frame 1 = CLOSED
Frame 2 = LOCKED (key required)

Crafted at 32x16 pixel art and upscaled 2x nearest-neighbor to 64x32 per frame.
"""
import os
from PIL import Image

ROOT = r"E:\ill-try"
SPRITES = os.path.join(ROOT, "sprites")


def px(im, x, y, col):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), col)


def fill_rect(im, x0, y0, x1, y1, col):
    for y in range(y0, y1):
        for x in range(x0, x1):
            px(im, x, y, col)


def draw_padlock(im, cx=16, cy=8):
    """Crisp centered golden pixel padlock (8x9) for LOCKED state."""
    GOLD_D = (156, 98, 18, 255)
    GOLD = (248, 198, 54, 255)
    GOLD_L = (255, 244, 152, 255)
    OUT = (20, 12, 18, 255)
    # Shackle arch
    fill_rect(im, cx - 3, cy - 5, cx + 3, cy - 1, OUT)
    fill_rect(im, cx - 2, cy - 4, cx + 2, cy - 1, GOLD_L)
    fill_rect(im, cx - 1, cy - 3, cx + 1, cy - 1, OUT)
    # Lock body
    fill_rect(im, cx - 4, cy - 1, cx + 4, cy + 5, OUT)
    fill_rect(im, cx - 3, cy, cx + 3, cy + 4, GOLD)
    fill_rect(im, cx - 3, cy, cx + 3, cy + 1, GOLD_L)
    fill_rect(im, cx - 3, cy + 3, cx + 3, cy + 4, GOLD_D)
    # Keyhole
    px(im, cx - 1, cy + 1, OUT)
    px(im, cx, cy + 1, OUT)
    px(im, cx - 1, cy + 2, OUT)
    px(im, cx, cy + 2, OUT)


def draw_door_f1(im, state):
    """Floor 1: Dark Cyber-Neon Armored Bulkhead Door (32x16)."""
    OUT = (8, 14, 24, 255)
    STEEL_D = (24, 42, 62, 255)
    STEEL = (48, 78, 108, 255)
    STEEL_L = (98, 142, 178, 255)
    CYAN = (56, 232, 255, 255)
    CYAN_D = (18, 118, 152, 255)
    EMERALD = (64, 248, 172, 255)
    RED = (244, 58, 78, 255)
    RED_D = (128, 22, 38, 255)
    GOLD = (248, 198, 54, 255)

    # Outer dark border
    fill_rect(im, 0, 1, 32, 15, OUT)
    # Heavy left & right armored jambs
    for jx0, jx1 in ((1, 6), (26, 31)):
        fill_rect(im, jx0, 2, jx1, 14, STEEL)
        fill_rect(im, jx0, 2, jx1, 4, STEEL_L)
        fill_rect(im, jx0, 12, jx1, 14, STEEL_D)
        # Rivets
        px(im, jx0 + 1, 3, OUT)
        px(im, jx1 - 2, 12, OUT)

    if state == 0:
        # OPEN: dark recessed threshold + glowing cyan-emerald entry rails & chevrons
        fill_rect(im, 6, 2, 26, 14, (10, 24, 34, 255))
        fill_rect(im, 6, 2, 26, 4, CYAN_D)
        fill_rect(im, 6, 12, 26, 14, CYAN_D)
        # Glowing vertical energy jamb edges
        fill_rect(im, 6, 3, 7, 13, EMERALD)
        fill_rect(im, 25, 3, 26, 13, EMERALD)
        # Entry chevron ticks
        for cx in (11, 16, 21):
            px(im, cx, 6, CYAN)
            px(im, cx - 1, 7, CYAN)
            px(im, cx + 1, 7, CYAN)
            px(im, cx - 2, 8, EMERALD)
            px(im, cx + 2, 8, EMERALD)
            px(im, cx, 9, (186, 255, 248, 255))
        # Open green LEDs on jambs
        fill_rect(im, 2, 6, 4, 10, EMERALD)
        fill_rect(im, 28, 6, 30, 10, EMERALD)
    elif state == 1:
        # CLOSED: heavy twin armored blast shutters sealed at center seam
        fill_rect(im, 6, 2, 26, 14, STEEL_D)
        fill_rect(im, 7, 3, 15, 13, STEEL)
        fill_rect(im, 17, 3, 25, 13, STEEL)
        fill_rect(im, 7, 3, 15, 5, STEEL_L)
        fill_rect(im, 17, 3, 25, 5, STEEL_L)
        # Center seam + crimson seal bar
        fill_rect(im, 15, 2, 17, 14, OUT)
        fill_rect(im, 10, 7, 22, 9, RED)
        fill_rect(im, 10, 9, 22, 10, RED_D)
        # Red warning LEDs on jambs
        fill_rect(im, 2, 6, 4, 10, RED)
        fill_rect(im, 28, 6, 30, 10, RED)
    else:
        # LOCKED: reinforced gold-trimmed security vault door + padlock
        fill_rect(im, 6, 2, 26, 14, (54, 42, 28, 255))
        fill_rect(im, 7, 3, 25, 13, (88, 68, 38, 255))
        fill_rect(im, 7, 3, 25, 4, GOLD)
        fill_rect(im, 7, 12, 25, 13, GOLD)
        fill_rect(im, 2, 6, 4, 10, GOLD)
        fill_rect(im, 28, 6, 30, 10, GOLD)
        draw_padlock(im, 16, 8)


def draw_door_f2(im, state):
    """Floor 2: Motherboard PCB Edge-Connector Bus Gate (32x16)."""
    OUT = (8, 18, 14, 255)
    PCB_D = (14, 48, 34, 255)
    PCB = (24, 88, 60, 255)
    PCB_L = (44, 146, 98, 255)
    GOLD_D = (164, 106, 24, 255)
    GOLD = (244, 194, 54, 255)
    GOLD_L = (255, 238, 136, 255)
    MINT = (82, 252, 176, 255)
    RED = (242, 72, 54, 255)

    fill_rect(im, 0, 1, 32, 15, OUT)
    # Gold-finger PCB edge connector jambs
    for jx0, jx1 in ((1, 6), (26, 31)):
        fill_rect(im, jx0, 2, jx1, 14, PCB)
        fill_rect(im, jx0, 2, jx1, 4, PCB_L)
        for py in (4, 7, 10):
            fill_rect(im, jx0 + 1, py, jx1 - 1, py + 2, GOLD)
            px(im, jx0 + 1, py, GOLD_L)

    if state == 0:
        # OPEN: glowing emerald-gold circuit trace threshold
        fill_rect(im, 6, 2, 26, 14, (10, 30, 22, 255))
        fill_rect(im, 6, 2, 26, 3, GOLD_D)
        fill_rect(im, 6, 13, 26, 14, GOLD_D)
        fill_rect(im, 6, 3, 7, 13, MINT)
        fill_rect(im, 25, 3, 26, 13, MINT)
        # Glowing PCB bus lines running through open gate
        for lx in (10, 14, 18, 22):
            fill_rect(im, lx, 3, lx + 1, 13, MINT if lx in (14, 18) else GOLD)
            px(im, lx, 7, (230, 255, 242, 255))
    elif state == 1:
        # CLOSED: copper/dark-silicon heatsink shutter clamped shut
        fill_rect(im, 6, 2, 26, 14, PCB_D)
        for sx in range(7, 25, 3):
            fill_rect(im, sx, 3, sx + 2, 13, (46, 58, 64, 255))
            fill_rect(im, sx, 3, sx + 2, 5, (92, 110, 118, 255))
        # Crimson thermal lock bar across center
        fill_rect(im, 8, 7, 24, 9, RED)
        fill_rect(im, 14, 6, 18, 10, (255, 168, 72, 255))
    else:
        # LOCKED: gold IC lock bridge + padlock
        fill_rect(im, 6, 2, 26, 14, PCB_D)
        fill_rect(im, 7, 3, 25, 13, GOLD_D)
        fill_rect(im, 8, 4, 24, 12, PCB)
        draw_padlock(im, 16, 8)


def draw_door_f3(im, state):
    """Floor 3: Desktop Retro Cyber-OS Window Portal Gate (32x16)."""
    OUT = (12, 16, 36, 255)
    WIN_D = (86, 100, 126, 255)
    WIN = (176, 190, 212, 255)
    WIN_L = (238, 244, 255, 255)
    BLUE = (34, 98, 222, 255)
    SKY = (96, 224, 255, 255)
    RED = (236, 56, 74, 255)
    GOLD = (248, 198, 54, 255)

    fill_rect(im, 0, 1, 32, 15, OUT)
    # Classic 32-bit OS beveled silver window frame jambs
    for jx0, jx1 in ((1, 6), (26, 31)):
        fill_rect(im, jx0, 2, jx1, 14, WIN)
        fill_rect(im, jx0, 2, jx1, 3, WIN_L)
        fill_rect(im, jx0, 2, jx0 + 1, 14, WIN_L)
        fill_rect(im, jx0, 13, jx1, 14, WIN_D)
        fill_rect(im, jx1 - 1, 2, jx1, 14, WIN_D)

    if state == 0:
        # OPEN: glowing cyber-OS sky-blue window portal
        fill_rect(im, 6, 2, 26, 14, (14, 34, 78, 255))
        fill_rect(im, 6, 2, 26, 4, BLUE)
        fill_rect(im, 6, 12, 26, 14, BLUE)
        fill_rect(im, 6, 3, 7, 13, SKY)
        fill_rect(im, 25, 3, 26, 13, SKY)
        # Pixel portal chevrons
        for cx in (11, 16, 21):
            px(im, cx, 6, SKY)
            px(im, cx - 1, 7, (226, 250, 255, 255))
            px(im, cx + 1, 7, (226, 250, 255, 255))
            px(im, cx, 9, SKY)
    elif state == 1:
        # CLOSED: retro OS Access-Denied window shutter with red [X]
        fill_rect(im, 6, 2, 26, 14, WIN)
        fill_rect(im, 7, 3, 25, 6, BLUE)
        # Red [X] close box
        fill_rect(im, 21, 3, 25, 6, RED)
        px(im, 22, 4, WIN_L)
        px(im, 23, 4, WIN_L)
        # Dark client area with red denied bar
        fill_rect(im, 7, 7, 25, 13, (22, 28, 52, 255))
        fill_rect(im, 10, 9, 22, 11, RED)
    else:
        # LOCKED: Admin-Locked OS window with golden titlebar & padlock
        fill_rect(im, 6, 2, 26, 14, WIN)
        fill_rect(im, 7, 3, 25, 6, GOLD)
        fill_rect(im, 7, 7, 25, 13, (26, 30, 50, 255))
        draw_padlock(im, 16, 8)


def save_door_sheet(filename, draw_fn):
    sheet = Image.new("RGBA", (192, 32), (0, 0, 0, 0))
    for state in range(3):
        im = Image.new("RGBA", (32, 16), (0, 0, 0, 0))
        draw_fn(im, state)
        up = im.resize((64, 32), Image.NEAREST)
        sheet.paste(up, (state * 64, 0))
    out = os.path.join(SPRITES, filename)
    sheet.save(out)
    print(f"Saved {filename}")


def main():
    os.makedirs(SPRITES, exist_ok=True)
    save_door_sheet("cyber_door_f1.png", draw_door_f1)
    save_door_sheet("cyber_door_f2.png", draw_door_f2)
    save_door_sheet("cyber_door_f3.png", draw_door_f3)
    print("ALL 3 FLOOR DOOR SPRITE SHEETS GENERATED!")


if __name__ == "__main__":
    main()
