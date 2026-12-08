"""Make the printed parts of the MATE 2027 PIONEER props for the sim:
transect number plates (Task 1.1), the current seagrass grid (Task 1.1),
the docking AprilTag (Task 2.4) and the solar panel with its damage strip (Task 2.1).

Run from anywhere:  python tools/make_mate2027_textures.py
Writes PNGs to scenery/mate2027/. The level loads them at run time, so no Godot import step is needed.
"""
import os
import random

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scenery", "mate2027")
os.makedirs(OUT, exist_ok=True)
FONT = "C:/Windows/Fonts/arialbd.ttf" if os.path.exists("C:/Windows/Fonts/arialbd.ttf") else None


def font(size):
    return ImageFont.truetype(FONT, size) if FONT else ImageFont.load_default()


# Task 1.1: ten 2-inch numbers (0-9) on white corrugated plastic
for n in range(10):
    im = Image.new("RGB", (128, 128), "white")
    d = ImageDraw.Draw(im)
    d.text((64, 64), str(n), fill="black", font=font(100), anchor="mm")
    im.save(os.path.join(OUT, f"number_{n}.png"))

# Task 1.1: the "current" seagrass bed, a 10x10 grid of green (seagrass) and white (none) boxes.
# Seeded, so the answer is fixed: the count is printed and written next to the image.
rng = random.Random(2027)
cells = [[rng.random() < 0.6 for _ in range(10)] for _ in range(10)]
cell = 40
im = Image.new("RGB", (cell * 10 + 2, cell * 10 + 2), "black")
d = ImageDraw.Draw(im)
for r in range(10):
    for c in range(10):
        x, y = 1 + c * cell, 1 + r * cell
        d.rectangle([x + 1, y + 1, x + cell - 2, y + cell - 2], fill=(40, 170, 60) if cells[r][c] else "white")
im.save(os.path.join(OUT, "seagrass_grid.png"))
green = sum(map(sum, cells))
with open(os.path.join(OUT, "seagrass_grid_answer.txt"), "w") as f:
    f.write(f"Green squares in seagrass_grid.png: {green} of 100\n")

# Task 2.4: AprilTag (tag36h11, id 0) for the end of the cargo payload's 2-inch pipe
dic = cv2.aruco.getPredefinedDictionary(cv2.aruco.DICT_APRILTAG_36h11)
tag = cv2.aruco.generateImageMarker(dic, 0, 200)
tag = cv2.copyMakeBorder(tag, 28, 28, 28, 28, cv2.BORDER_CONSTANT, value=255)  # white quiet zone
cv2.imwrite(os.path.join(OUT, "apriltag_36h11_id0.png"), tag)

# Task 2.1: solar panel (corrugated plastic) with the 3 cm x 0.5 cm black damage strip
w, h = 400, 300  # 40 cm x 30 cm panel at 1 px/mm
im = Image.new("RGB", (w, h), (30, 60, 140))
d = ImageDraw.Draw(im)
for x in range(0, w, 50):
    d.line([(x, 0), (x, h)], fill=(200, 200, 210), width=2)
for y in range(0, h, 50):
    d.line([(0, y), (w, y)], fill=(200, 200, 210), width=2)
d.rectangle([260, 110, 290, 115], fill="black")
im.save(os.path.join(OUT, "solar_panel_damaged.png"))
d.rectangle([260, 110, 290, 115], fill=(30, 60, 140))
im.save(os.path.join(OUT, "solar_panel_new.png"))

print("wrote textures to", os.path.normpath(OUT), "| seagrass green squares:", green)
