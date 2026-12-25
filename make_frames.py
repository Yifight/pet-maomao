#!/usr/bin/env python3
"""把 build/cut 下四段 Vision 抠像帧统一裁切、缩放成桌宠素材帧。
输出: build/Resources/frames/{撒娇,舔爪子,伸懒腰,哈气}/f_%04d.png
"""
import glob, os, numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.abspath(__file__))
CUT = os.path.join(ROOT, "build", "cut")
OUT = os.path.join(ROOT, "build", "Resources", "frames")
NAMES = ["舔爪子", "撒娇", "伸懒腰", "哈气"]
CANVAS_H = 320          # 设计像素（Retina 2x → 屏幕约 160pt 高）
ALPHA_TH = 8

def union_bbox(files):
    x0 = y0 = 10**9; x1 = y1 = -1
    for f in files[::2]:
        a = np.asarray(Image.open(f).convert("RGBA"))[:, :, 3]
        ys, xs = np.where(a > ALPHA_TH)
        if len(xs) == 0: continue
        x0 = min(x0, int(xs.min())); y0 = min(y0, int(ys.min()))
        x1 = max(x1, int(xs.max())); y1 = max(y1, int(ys.max()))
    pad = 6
    return (max(0, x0 - pad), max(0, y0 - pad), x1 + 1 + pad, y1 + 1 + pad)

for name in NAMES:
    files = sorted(glob.glob(os.path.join(CUT, name, "*.png")))
    box = union_bbox(files)
    cw, ch = box[2] - box[0], box[3] - box[1]
    scale = CANVAS_H / ch
    out_w = max(1, round(cw * scale))
    out_dir = os.path.join(OUT, name)
    os.makedirs(out_dir, exist_ok=True)
    for i, f in enumerate(files):
        im = Image.open(f).convert("RGBA").crop(box).resize((out_w, CANVAS_H), Image.Resampling.LANCZOS)
        im.save(os.path.join(out_dir, f"f_{i:04d}.png"), optimize=True)
    print(f"{name}: {len(files)} frames, crop {cw}x{ch} -> {out_w}x{CANVAS_H}")

# 应用图标：用 哈气 f0 的抠像做 1024 圆角图标
src = Image.open(os.path.join(CUT, "哈气", "f_0000.png")).convert("RGBA")
a = np.asarray(src)[:, :, 3]; ys, xs = np.where(a > 8)
cat = src.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
cat.thumbnail((820, 820), Image.Resampling.LANCZOS)
icon = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
bg = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
d = ImageDraw.Draw(bg)
# 柔和渐变
grad = Image.new("RGBA", (1024, 1024))
gp = grad.load()
for y in range(1024):
    t = y / 1023
    r = int(255 * (0.93 + 0.02 * (1 - t))); g = int(235 * (0.92 + 0.03 * (1 - t))); b = int(225 * (0.90 + 0.04 * (1 - t)))
    for x in range(1024):
        gp[x, y] = (r, g, b, 255)
mask = Image.new("L", (1024, 1024), 0)
ImageDraw.Draw(mask).rounded_rectangle([40, 40, 984, 984], radius=200, fill=255)
icon.paste(grad, (0, 0), mask)
# 猫放底部中间
px = (1024 - cat.width) // 2
py = 984 - cat.height - 30
icon.alpha_composite(cat, (px, py))
icon.save(os.path.join(ROOT, "build", "icon_1024.png"))
print("icon ok")
