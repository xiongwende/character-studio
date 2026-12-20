#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""国风手绘资产包 v0.2 · 组装 `.guofengpack.zip` 资源包（2026-12-19）
把已落外部槽的成品贴图 / 角色厚涂立绘 / 铺面 GLB 复制进资源包目录，生成 pack.json 清单与提示词记录，
并打 zip 到 dist/guofeng_painted_v0_2.guofengpack.zip。不改动外部槽与其它资源。
"""
import hashlib
import json
import os
import shutil
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
PACK_DIR = os.path.join(ROOT, "addons", "character_studio", "artpack", "packs", "guofeng_painted_v0_2")
DIST_ZIP = os.path.join(ROOT, "dist", "guofeng_painted_v0_2.guofengpack.zip")
STAGE = os.path.join(ROOT, "assets", "art", "stage")

TEXTURE_PROMPT_HEAD = "国风2.5D厚涂游戏无缝平铺材质贴图，俯视正投影/平面满幅，均匀散射光、无强方向阴影、无文字无水印，seamless tileable albedo texture；"
TAGS = "；题材："
ITEMS = [
    ("plaster", "texture", "白墙灰泥", os.path.join(STAGE, "textures", "plaster.png"), "files/plaster.png",
     TEXTURE_PROMPT_HEAD + "宣纸白（#EFE7D6 基底）灰泥旧墙、灰青水渍、细裂纹、少量青苔" + TAGS + "白墙灰泥",
     "https://aka.doubaocdn.com/s/g4OsxSMs9L", "1536×1536 → 1024×1024，半幅滚动+四周羽化无缝"),
    ("roof_tile", "texture", "黛瓦屋面", os.path.join(STAGE, "textures", "roof_tile.png"), "files/roof_tile.png",
     TEXTURE_PROMPT_HEAD + "青黛色传统瓦片屋面、竖向瓦垄排列整齐、瓦面磨损与淡苔" + TAGS + "黛瓦屋面",
     "https://aka.doubaocdn.com/s/zd0Licxbg9", "1536×1536 → 1024×1024，半幅滚动+四周羽化无缝"),
    ("stone_slab", "texture", "青石板路面", os.path.join(STAGE, "textures", "stone_slab.png"), "files/stone_slab.png",
     TEXTURE_PROMPT_HEAD + "青灰色石板路面、错缝铺砌、石面微湿反光、缝隙青苔" + TAGS + "青石板路",
     "https://aka.doubaocdn.com/s/VXG9H13Es1", "1536×1536 → 1024×1024，半幅滚动+四周羽化无缝"),
    ("ground_grass", "texture", "草坡地表", os.path.join(STAGE, "textures", "ground_grass.png"), "files/ground_grass.png",
     TEXTURE_PROMPT_HEAD + "低对比青绿色草坡地表、细密草簇、颜色柔和不抢主街" + TAGS + "草坡地表",
     "https://aka.doubaocdn.com/s/FwHPUfUpIq", "1536×1536 → 1024×1024，半幅滚动+四周羽化无缝"),
    ("earth", "texture", "土路 / 路缘", os.path.join(STAGE, "textures", "earth.png"), "files/earth.png",
     TEXTURE_PROMPT_HEAD + "暖褐色夯土路、细砂砾与浅车辙纹" + TAGS + "土路路面",
     "https://aka.doubaocdn.com/s/CVcmVQKy3R", "1536×1536 → 1024×1024，半幅滚动+四周羽化无缝"),
    ("wood_dark", "texture", "深色木构", os.path.join(STAGE, "textures", "wood_dark.png"), "files/wood_dark.png",
     TEXTURE_PROMPT_HEAD + "深赭色老木构、竖向木纹与木节、哑光" + TAGS + "深色木构",
     "https://aka.doubaocdn.com/s/Uklx2uCrHs", "1536×1536 → 512×512，半幅滚动+四周羽化无缝"),
    ("wood_warm", "texture", "暖木板", os.path.join(STAGE, "textures", "wood_warm.png"), "files/wood_warm.png",
     TEXTURE_PROMPT_HEAD + "暖金褐色木板、竖向木纹、清漆微弱反光" + TAGS + "暖木板",
     "https://aka.doubaocdn.com/s/tSlIek0P8g", "1536×1536 → 512×512，半幅滚动+四周羽化无缝"),
    ("water", "texture", "溪水水纹（登记/参考）", os.path.join(STAGE, "textures", "water.png"), "files/water.png",
     "国风厚涂游戏无缝平铺水纹贴图，俯视正投影平面满幅，青碧色溪水底色，细腻的手绘水波纹与柔和的水面反光高光，零散白色泡沫拉丝与几处浅色涟漪圆圈，色彩清透低对比，均匀散射光无强方向阴影，画面四边可无缝平铺；无岸边无石头无荷叶无文字无水印，seamless tileable albedo texture",
     "https://aka.doubaocdn.com/s/dz1vxYOwIJ", "1536×1536 → 1024×1024，半幅滚动+四周羽化无缝；舞台水面仍由 water.gdshader 程序化渲染，不采样此图"),
    ("ahe", "character", "阿禾 · 厚涂纸片人", os.path.join(STAGE, "characters", "ahe", "idle_down.png"), "files/ahe.png",
     "国风2.5D厚涂角色立绘，阿禾：青年，青绿交领短袍+赭色袖缘+白色围裙+布鞋，梳发髻插木簪，手提竹篮；正面全身站姿，脚底对齐画幅底部中心，人物占画幅高度约80%，柔和侧逆电影光，透明背景，无文字无水印",
     "https://aka.doubaocdn.com/s/iouCDB8tak", "1254×1881 RGBA → 裁透明边 → 768×1152 RGBA（人物占高 84%，脚底距底 8px，水平居中）"),
    ("res_gu", "character", "顾婶 · 厚涂纸片人", os.path.join(STAGE, "characters", "res_gu", "idle_down.png"), "files/res_gu.png",
     "国风2.5D厚涂角色立绘，顾婶：温厚中年妇人，藕紫色交领长袍+淡青袖缘+白色围裙+深色裙，挽髻，手提竹篮；正面全身站姿，脚底对齐画幅底部中心，人物占画幅高度约80%，柔和侧逆电影光，透明背景，无文字无水印",
     "https://aka.doubaocdn.com/s/lOnLkxfWHn", "1254×1881 RGBA → 裁透明边 → 768×1152 RGBA（人物占高 84%，脚底距底 8px，水平居中）"),
    ("model_shop", "glb", "云溪铺面 A（GLB 建筑件）", os.path.join(STAGE, "models", "model_shop.glb"), "files/model_shop.glb",
     "程序化拼装（非 AI 生成）：粉墙 + 黛瓦曲面举折屋面（含瓦垄肋、正脊、翘角）+ 深色木构梁柱 + 木格门窗纸心 + 描金匾额 + 两盏檐下灯笼 + 三叠马头墙 + 石台基台阶；1 单位=1m，脚底 y=0，正面 +Z",
     "", "make_jiangnan_shop_glb.py 生成，2892 三角面 / 8 材质槽 / 约 5.5×4.3×4.3 m"),
]


def sha256_of(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    files_dir = os.path.join(PACK_DIR, "files")
    prompts_dir = os.path.join(PACK_DIR, "prompts")
    for d in (files_dir, prompts_dir):
        if os.path.isdir(d):
            shutil.rmtree(d)
        os.makedirs(d, exist_ok=True)
    files, slots, prompt_items = [], {}, []
    for slot, kind, label, src, rel, prompt, url, note in ITEMS:
        if not os.path.isfile(src):
            raise SystemExit("缺少成品文件：" + src)
        dst = os.path.join(PACK_DIR, rel)
        shutil.copyfile(src, dst)
        ftype = "glb" if kind == "glb" else "texture"
        meta = {"path": rel, "type": ftype, "slot": slot, "name": label, "slot_kind": kind,
                "source_name": os.path.basename(src), "bytes": os.path.getsize(dst), "sha256": sha256_of(dst)}
        if kind != "glb":
            from PIL import Image
            im = Image.open(dst)
            meta["width"], meta["height"] = im.size
            meta["has_alpha"] = im.mode in ("RGBA", "LA")
        meta["source"] = "AI 生成（豆包生图 image_gen，2026-12-19）" if url else "本工程程序化生成（Python，确定可复现）"
        meta["source_url"] = url
        meta["postprocess"] = note
        files.append(meta)
        slots[slot] = rel
        prompt_items.append({"slot": slot, "title": label, "kind": kind, "prompt": prompt, "source_url": url, "note": note})
    prompt_doc = {
        "id": "painted_batch_v0_2", "title": "国风手绘资产包 v0.2 · 生成记录（豆包生图 image_gen + 程序化 GLB）",
        "created": "2026-12-19", "tool": "豆包 image_gen（AI 生图；透明底项使用 transparent=true）；GLB 由本工程 Python 脚本程序化拼装",
        "license_note": "AI 生成厚涂素材，非人工手绘；本项目自用，未使用任何第三方或原版 Elin 素材。提示词为要点记录（贴图/角色项由生成时指令整理，水纹/远山为原样提示词）。",
        "items": prompt_items,
    }
    prompt_rel = "prompts/painted_batch_v0_2.json"
    prompt_abs = os.path.join(PACK_DIR, prompt_rel)
    with open(prompt_abs, "w", encoding="utf-8") as fh:
        json.dump(prompt_doc, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    pack = {
        "format": "guofengpack", "formatVersion": 1,
        "name": "云溪主街 · 国风手绘资产包", "version": "0.2.0",
        "author": "一方水土 · 本地生成（豆包 image_gen）",
        "license": "AI 生成（豆包 image_gen，2026-12-19），本项目自用；未使用第三方与原版 Elin 素材；对外发行前请复核生成平台条款",
        "description": "国风手绘资产包 v0.2 第一批：8 张无缝贴图（白墙/黛瓦/青石板/草坡/土路/深木/暖木/水纹登记）+ 2 张透明底厚涂角色纸片人（阿禾/顾婶）+ 1 件程序化铺面 GLB；远山/近山透明卡片与 3 套实拍在外部槽与 build/stage_studio/painted_art/。",
        "created": "2026-12-19", "dependencies": ["Godot 4.8（CharacterStudio v2.0）"],
        "slots": slots, "files": files,
        "prompts": [{"id": "painted_batch_v0_2", "title": "国风手绘资产包 v0.2 生成记录", "path": prompt_rel,
                     "bytes": os.path.getsize(prompt_abs), "sha256": sha256_of(prompt_abs)}],
    }
    with open(os.path.join(PACK_DIR, "pack.json"), "w", encoding="utf-8") as fh:
        json.dump(pack, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    os.makedirs(os.path.dirname(DIST_ZIP), exist_ok=True)
    with zipfile.ZipFile(DIST_ZIP, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.write(os.path.join(PACK_DIR, "pack.json"), "pack.json")
        for f in files:
            zf.write(os.path.join(PACK_DIR, f["path"]), f["path"])
        zf.write(prompt_abs, prompt_rel)
    print("pack_dir", PACK_DIR)
    print("zip", DIST_ZIP, os.path.getsize(DIST_ZIP), "bytes; files", len(files), "slots", len(slots))


if __name__ == "__main__":
    main()