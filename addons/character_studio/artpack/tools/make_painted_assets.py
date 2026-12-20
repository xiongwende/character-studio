#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""国风手绘资产包 v0.2 · 第一批（2026-12-19）
把 build/stage_studio/painted_art/raw/ 里由豆包生图生成的原始图，加工成插件外部槽
需要的成品：无缝平铺贴图（半幅滚动 + 四周羽化混合）+ RGBA 透明底全身立绘（裁边、居中、脚底对齐）。
产物：
  assets/art/stage/textures/{plaster,roof_tile,stone_slab,ground_grass,earth,wood_dark,wood_warm,water,mountain_far,mountain_near}.png
  assets/art/stage/characters/{ahe,res_gu}/idle_down.png
  assets/art/stage/manifest.json
不改动任何原有素材；重复运行结果确定（无时间戳）。
"""
import hashlib
import json
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
RAW = os.path.join(ROOT, "build", "stage_studio", "painted_art", "raw")
OUT_TEX = os.path.join(ROOT, "assets", "art", "stage", "textures")
OUT_CHAR = os.path.join(ROOT, "assets", "art", "stage", "characters")

# 贴图槽：名字 -> (原始文件, 成品边长, 镜像用的基准边长)
TEXTURES = [
    ("plaster", "plaster.png", 1024, 512),
    ("roof_tile", "roof_tile.png", 1024, 512),
    ("stone_slab", "stone_slab.png", 1024, 512),
    ("ground_grass", "ground_grass.png", 1024, 512),
    ("earth", "earth.png", 1024, 512),
    ("wood_dark", "wood_dark.png", 512, 256),
    ("wood_warm", "wood_warm.png", 512, 256),
    ("water", "water_raw.png", 1024, 512),
]

# 远山 / 近山透明卡片：名字 -> (原始文件, 成品宽, 成品高)
MOUNTAINS = [
    ("mountain_far", "mountain_far_raw.png", 1536, 448),
    ("mountain_near", "mountain_near_raw.png", 1536, 448),
]

# 角色纸片人：id -> (原始文件, 画布宽, 画布高, 人物占画幅高度比例)
CHARACTERS = [
    ("ahe", "char_ahe_raw.png", 768, 1152, 0.84),
    ("res_gu", "char_res_gu_raw.png", 768, 1152, 0.84),
]

SRC_URLS = {
    "plaster": "https://aka.doubaocdn.com/s/g4OsxSMs9L",
    "roof_tile": "https://aka.doubaocdn.com/s/zd0Licxbg9",
    "stone_slab": "https://aka.doubaocdn.com/s/VXG9H13Es1",
    "ground_grass": "https://aka.doubaocdn.com/s/FwHPUfUpIq",
    "earth": "https://aka.doubaocdn.com/s/CVcmVQKy3R",
    "wood_dark": "https://aka.doubaocdn.com/s/Uklx2uCrHs",
    "wood_warm": "https://aka.doubaocdn.com/s/tSlIek0P8g",
    "ahe": "https://aka.doubaocdn.com/s/iouCDB8tak",
    "res_gu": "https://aka.doubaocdn.com/s/lOnLkxfWHn",
    "water": "https://aka.doubaocdn.com/s/dz1vxYOwIJ",
    "mountain_far": "https://aka.doubaocdn.com/s/znHdd4QA8E",
    "mountain_near": "https://aka.doubaocdn.com/s/hTgOBVaG8l",
}


def sha256_of(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def seamless_tile(src: str, out_size: int, margin_ratio: float = 0.14) -> Image.Image:
    """把任意方图做成无缝可平铺：中心保留原图，四周与“半幅错位滚动图”做平滑羽化过渡。
    - 滚动图（roll 半幅）跨瓦片边界天然连续；
    - 原图在中部自然无接缝；
    - 两者在距边缘 margin 的环带内按 smoothstep 权重混合，结果无镜像对称感、四边严格连续。"""
    a = np.asarray(Image.open(src).convert("RGB").resize((out_size, out_size), Image.LANCZOS)).astype(np.float32)
    h, w = a.shape[:2]
    rolled = np.roll(a, (h // 2, w // 2), axis=(0, 1))
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)).astype(np.float32)
    m = max(8.0, out_size * margin_ratio)
    t = np.clip(d / m, 0.0, 1.0)
    weight = (t * t * (3.0 - 2.0 * t))[:, :, None]
    out = a * weight + rolled * (1.0 - weight)
    return Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8), "RGB")


def make_character(src: str, w: int, h: int, height_ratio: float) -> Image.Image:
    im = Image.open(src).convert("RGBA")
    a = np.asarray(im)[:, :, 3]
    ys, xs = np.where(a > 16)
    im = im.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))
    target_h = int(round(h * height_ratio))
    scale = target_h / float(im.height)
    nw = max(1, int(round(im.width * scale)))
    im2 = im.resize((nw, target_h), Image.LANCZOS)
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    x = (w - nw) // 2
    y = h - target_h - 8  # 脚底留 8px 贴住画幅底部
    canvas.paste(im2, (x, y), im2)
    return canvas


def main() -> None:
    os.makedirs(OUT_TEX, exist_ok=True)
    manifest = {"pack": "guofeng_handpainted_v0_2", "version": "0.2.0", "date": "2026-12-19",
                "source": "豆包生图（image_gen 工具，2026-12-19）；AI 生成厚涂，非人工手绘", "items": []}
    for name, raw, size, _base in TEXTURES:
        src = os.path.join(RAW, raw)
        img = seamless_tile(src, size)
        dst = os.path.join(OUT_TEX, name + ".png")
        img.save(dst, "PNG", optimize=True)
        manifest["items"].append({"slot": name, "kind": "texture", "file": "textures/%s.png" % name,
                                  "width": size, "height": size, "seamless": "半幅滚动+四周 smoothstep 羽化混合（无镜像）",
                                  "source_url": SRC_URLS.get(name, ""), "sha256": sha256_of(dst)})
        print("tex", name, img.size, os.path.getsize(dst))
    for rid, raw, w, h, ratio in CHARACTERS:
        src = os.path.join(RAW, raw)
        img = make_character(src, w, h, ratio)
        d = os.path.join(OUT_CHAR, rid)
        os.makedirs(d, exist_ok=True)
        dst = os.path.join(d, "idle_down.png")
        img.save(dst, "PNG", optimize=True)
        manifest["items"].append({"slot": rid, "kind": "character", "file": "characters/%s/idle_down.png" % rid,
                                  "width": w, "height": h, "anchor": "脚底中心对齐底边，人物占高 %.0f%%" % (ratio * 100),
                                  "source_url": SRC_URLS.get(rid, ""), "sha256": sha256_of(dst)})
        print("char", rid, img.size, os.path.getsize(dst))
    for name, raw, w, h in MOUNTAINS:
        src = os.path.join(RAW, raw)
        img = Image.open(src).convert("RGBA").resize((w, h), Image.LANCZOS)
        dst = os.path.join(OUT_TEX, name + ".png")
        img.save(dst, "PNG", optimize=True)
        manifest["items"].append({"slot": name, "kind": "mountain_card", "file": "textures/%s.png" % name,
                                  "width": w, "height": h, "note": "RGBA 透明底剪影卡片，供 mountain_card.gdshader 的 t.a 使用",
                                  "source_url": SRC_URLS.get(name, ""), "sha256": sha256_of(dst)})
        print("mtn", name, img.size, os.path.getsize(dst))
    out = os.path.join(ROOT, "assets", "art", "stage", "manifest.json")
    with open(out, "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    print("manifest", out)


if __name__ == "__main__":
    main()