#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""从 Windows 版 WeaselSetup.ico 里提取「k」字形，重绘成 macOS 图标。

产出：
  Rime.icon/Assets/logo.svg   铺满画布的黄色底 + 黑色 k（Icon Composer 图层）
  resources/RimeIcon.icns     旧系统兜底的多尺寸 icns（CFBundleIconFile 用）

依赖：Pillow、numpy、opencv-python-headless
用法（在仓库根目录）：python3 tools/gen_icon.py [源 ico 路径]
"""

import io
import json
import os
import struct
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICO = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "tools", "WeaselSetup.ico")
CANVAS = 1024
YELLOW = (249, 204, 25)  # 取样自 256px 原图的主色
BLACK = (0, 0, 0)
# 圆角比例：macOS 自带遮罩约为边长的 22.4%，icns 里自己画也要对齐
RADIUS_RATIO = 0.2237


def load_source(path):
    """取出 ico 里最大的那一帧，做二值化，返回 (k 掩码, 尺寸)。"""
    im = Image.open(path)
    sizes = im.info.get("sizes") or [(im.width, im.height)]
    best = max(sizes, key=lambda s: s[0])
    im.size = best
    rgba = np.array(im.convert("RGBA")).astype(np.int16)
    alpha = rgba[..., 3:4] / 255.0
    # 先合到黄色底上再判黑，避免描边被二值化吃掉一圈
    over = rgba[..., :3] * alpha + np.array(YELLOW) * (1 - alpha)
    luma = over @ np.array([0.299, 0.587, 0.114])
    dark = (luma < 110) & (alpha[..., 0] > 0.5)
    return dark, rgba.shape[0]


def trace(mask, scale, offset, canvas):
    """把位图轮廓转成画布坐标下的多边形（含内孔）。mask 已在画布分辨率上。"""
    contours, hierarchy = cv2.findContours(
        mask.astype(np.uint8), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE
    )
    if hierarchy is None:
        raise SystemExit("源图里没找到 k 的轮廓")
    polys = []
    for cnt, hier in zip(contours, hierarchy[0]):
        if cv2.contourArea(cnt) < 20:  # 丢掉噪点
            continue
        approx = cv2.approxPolyDP(cnt, 2.5, True).reshape(-1, 2).astype(np.float64)
        pts = chaikin(approx, 1)  # 轻微磨圆，抵消折线感又不缩形
        polys.append((pts, hier[3] != -1))
    return polys


def chaikin(pts, rounds):
    """Chaikin 细分：把折线磨圆，比贝塞尔拟合简单且足够稳。"""
    closed = np.vstack([pts, pts[0]])
    for _ in range(rounds):
        new = []
        for i in range(len(closed) - 1):
            p, q = closed[i], closed[i + 1]
            new.append(0.75 * p + 0.25 * q)
            new.append(0.25 * p + 0.75 * q)
        closed = np.array(new + [new[0]])
    return closed


def svg_path(polys):
    parts = []
    for pts, _hole in polys:
        d = "M" + " L".join(f"{x:.2f},{y:.2f}" for x, y in pts[:-1]) + " Z"
        parts.append(d)
    # 内外轮廓都走 nonzero 也行：内孔方向相反，用 evenodd 更直观
    return " ".join(parts)


def build_geometry():
    dark, size = load_source(ICO)
    # 先把掩码放大到画布分辨率再做轮廓，边缘更顺、也不会因缩小丢一圈
    big = cv2.resize(dark.astype(np.float32), (size * 4, size * 4), interpolation=cv2.INTER_CUBIC) > 0.5
    ys, xs = np.nonzero(big)
    bw, bh = xs.max() - xs.min() + 1, ys.max() - ys.min() + 1
    # 目标：k 高占画布 59%，居中
    target_h = CANVAS * 0.59
    scale = target_h / bh
    left = (CANVAS - bw * scale) / 2 - xs.min() * scale
    top = (CANVAS - target_h) / 2 - ys.min() * scale
    return big, scale, (left, top)


def write_svg(polys, path):
    d = svg_path(polys)
    svg = f"""<?xml version="1.0" encoding="UTF-8"?>
<svg width="100%" height="100%" viewBox="0 0 {CANVAS} {CANVAS}" xmlns="http://www.w3.org/2000/svg">
  <!-- 黄色底铺满画布，圆角由 macOS 图标遮罩负责 -->
  <rect x="0" y="0" width="{CANVAS}" height="{CANVAS}" fill="#F9CC19"/>
  <!-- 取形自 WeaselSetup.ico 的 k -->
  <path d="{d}" fill="#000000" fill-rule="evenodd"/>
</svg>
"""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(svg)


def write_icon_json(path):
    data = {
        "color-space-for-untagged-svg-colors": "display-p3",
        "groups": [
            {
                "blur-material": None,
                "layers": [{"image-name": "logo.svg", "name": "logo", "glass": False}],
                "shadow": {"kind": "neutral", "opacity": 0.5},
                "specular": False,
                "translucency": {"enabled": False, "value": 0.5},
            }
        ],
        "supported-platforms": {"squares": ["macOS"]},
    }
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def render_png(polys, size):
    """自己栅格化：4 倍超采样画圆角底 + k，缩到目标尺寸。"""
    ss = 4
    W = size * ss
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    r = int(round(W * RADIUS_RATIO))
    draw.rounded_rectangle([0, 0, W - 1, W - 1], radius=r, fill=YELLOW + (255,))
    for pts, hole in polys:
        scaled = [(x * size / CANVAS * ss, y * size / CANVAS * ss) for x, y in pts]
        if len(scaled) < 3:
            continue
        if hole:
            draw.polygon(scaled, fill=YELLOW + (255,))
        else:
            draw.polygon(scaled, fill=BLACK + (255,))
    return img.resize((size, size), Image.LANCZOS)


def write_icns(polys, path):
    """手写 icns：省掉 macOS 上的 iconutil，任何平台都能生成。"""
    entries = [
        (b"ic07", 128), (b"ic08", 256), (b"ic09", 512), (b"ic10", 1024),
        (b"ic11", 32), (b"ic12", 64), (b"ic13", 256), (b"ic14", 512),
    ]
    # 同一尺寸可能重复，按类型去重
    seen, chunks = set(), []
    for typ, size in entries:
        if typ in seen:
            continue
        seen.add(typ)
        buf = io.BytesIO()
        render_png(polys, size).save(buf, format="PNG")
        data = buf.getvalue()
        chunks.append(typ + struct.pack(">I", len(data) + 8) + data)
    body = b"".join(chunks)
    with open(path, "wb") as f:
        f.write(b"icns" + struct.pack(">I", len(body) + 8) + body)


def main():
    dark, scale, offset = build_geometry()
    polys = trace(dark, scale, offset, CANVAS)
    write_svg(polys, os.path.join(ROOT, "Rime.icon", "Assets", "logo.svg"))
    write_icns(polys, os.path.join(ROOT, "resources", "RimeIcon.icns"))
    render_png(polys, 512).save(os.path.join(ROOT, "tools", "icon-preview.png"))
    print("ok: logo.svg / RimeIcon.icns / tools/icon-preview.png")


if __name__ == "__main__":
    main()
