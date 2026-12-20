# -*- coding: utf-8 -*-
"""CharacterStudio v2.0 · ArtPack 数据生成器（纯 Python 标准库）。

生成：
  artpack/prompts/builtin/*.json                 9 张国风 2.5D 配方卡
  stage/samples/glb/sample_lantern.glb           示例 GLB（灯笼，供 GLB 校验/回填演示）
  artpack/packs/guofeng_base_v0_1/               示例资源包展开目录（pack.json + files/ + prompts/）
  stage/samples/packs/guofeng_base_v0_1.guofengpack.zip   示例资源包 zip
可重复运行：覆盖上述生成物；不改其它文件。
"""
import hashlib
import io
import json
import os
import shutil
import struct
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.dirname(HERE)
PLUGIN = os.path.dirname(ART)
PROMPTS_DIR = os.path.join(ART, "prompts", "builtin")
PACK_NAME = "guofeng_base_v0_1"
PACK_DIR = os.path.join(ART, "packs", PACK_NAME)
SAMPLES = os.path.join(PLUGIN, "stage", "samples")
ZIP_PATH = os.path.join(SAMPLES, "packs", PACK_NAME + ".guofengpack.zip")
GLB_PATH = os.path.join(SAMPLES, "glb", "sample_lantern.glb")
PROC = os.path.join(PLUGIN, "stage", "textures", "procedural")

NEG_ZH = "像素化，像素点阵，卡通平涂，硬边黑描线，低模粗糙块面，文字水印，logo，签名，错误透视，裁切，强方向烘焙阴影，过曝死白，脏乱噪点"
NEG_EN = "pixel art, pixelated, flat cartoon, hard outlines, crude low-poly blocks, text, watermark, logo, signature, wrong perspective, cropped, baked directional shadows, blown highlights, dirty noise"


def vars_of(**kw):
    base = {
        "subject": ("主体", kw.get("subject", "")),
        "style": ("风格", kw.get("style", "国风 2.5D 厚涂，宋画青绿山水与界画楼阁气质，电影感强明暗光影")),
        "era": ("朝代元素", kw.get("era", "宋明江南市井")),
        "material": ("材质", kw.get("material", "手绘厚涂质感")),
        "color": ("主色", kw.get("color", "石青 #3E7C8F、石绿 #5E9A78、朱砂 #B5432F、泥金 #C9A24B、黛墨 #2A2A2E、宣纸白 #EFE7D6")),
        "light": ("光照", kw.get("light", "自然冷暖对比，体积雾中的柔和斜射光")),
        "camera": ("构图/机位", kw.get("camera", "")),
        "resolution": ("分辨率", kw.get("resolution", "1024x1024")),
        "tris": ("面数预算", kw.get("tris", "—")),
    }
    return {k: {"label": v[0], "default": v[1]} for k, v in base.items()}


def card(cid, title, typ, tags, use, slot, variables, pzh, pen, spec, notes, version="1.0.0", ref="", result=""):
    return {
        "id": cid, "title": title, "type": typ, "version": version, "favorite": False, "tags": tags,
        "use": use, "slot": slot, "variables": variables,
        "positive_zh": pzh, "positive_en": pen,
        "negative_zh": NEG_ZH, "negative_en": NEG_EN,
        "spec": spec, "license": "待登记（仅使用自有或可商用授权素材）", "source": "CharacterStudio 内置配方",
        "output": "", "ref_image": ref, "result_image": result, "notes": notes,
    }


def build_cards():
    cards = []
    # 1 白墙灰泥
    cards.append(card(
        "tex_plaster_wall", "白墙灰泥贴图", "贴图", ["贴图", "建筑", "墙面", "无缝", "江南"],
        "江南粉墙的旧灰泥底纹，铺面墙体基色（albedo），可无缝平铺。", "plaster",
        vars_of(subject="江南旧白墙灰泥", material="白灰泥抹面、石灰刷痕、细裂、雨渍与青苔小点", color="宣纸白 #EFE7D6 基底，灰青水渍与淡赭旧痕",
                light="均匀阴天散射光，无强方向阴影", camera="正对墙面平视，无透视，满幅材质平面", resolution="1024x1024"),
        "{subject}，{style}，{era}，{material}，主色{color}，{light}，{camera}，{resolution}，无缝平铺 tileable，厚涂笔触细腻，灰泥颗粒与旧墙水渍自然分布，仅材质平面，游戏 albedo 贴图",
        "{subject}, {style}, {era} architectural style, {material}, palette {color}, {light}, {camera}, {resolution}, seamless tileable texture, painterly impasto brushwork, fine plaster grain and weathered water stains, flat albedo game texture",
        {"size": "1024x1024（可平铺 512–1024）", "tileable": True, "channels": "albedo sRGB；另配 normal / roughness 线性", "format": "PNG / JPG", "camera": "无透视平面"},
        "生成后拖入资源槽 plaster，检查 3×3 平铺是否露缝；不烘焙强方向阴影。"))
    # 2 黛瓦
    cards.append(card(
        "tex_roof_tile", "黛瓦 / 青瓦屋面材质", "材质", ["材质", "建筑", "屋顶", "瓦", "无缝"],
        "江南黛瓦屋面的瓦垄重复纹样，做坡屋顶与檐口材质。", "roof_tile",
        vars_of(subject="江南黛青小瓦屋面", material="筒瓦与板瓦交替、搭接阴影、少量青苔与雨渍", color="黛青 #3E4C55 与墨灰，苔绿点染",
                light="柔和顶侧漫射光，瓦垄自身凹凸有致，无死黑", camera="正对屋面俯视平铺，无透视", resolution="1024x1024"),
        "{subject}，{style}，{era}，{material}，主色{color}，{light}，{camera}，{resolution}，无缝平铺 tileable，瓦垄纵向重复清晰，边缘轻微磨损，厚涂质感，仅材质平面",
        "{subject}, {style}, {era}, {material}, palette {color}, {light}, {camera}, {resolution}, seamless tileable, repeating vertical tile ridges, worn edges, painterly impasto, flat material texture",
        {"size": "1024x1024（可平铺 512–1024）", "tileable": True, "channels": "albedo sRGB；normal / roughness 线性另出", "format": "PNG / JPG", "camera": "正俯视平面"},
        "拖入资源槽 roof_tile；3×3 预览看瓦垄节距是否一致。"))
    # 3 青石板
    cards.append(card(
        "tex_stone_slab", "青石板路面（干 / 湿两版）", "贴图", ["贴图", "地表", "青石板", "街道", "无缝"],
        "云溪主街的青石板路面，干湿两版可切换；边缘可衔接土路。", "stone_slab",
        vars_of(subject="江南古镇青石板街面", material="长短错缝的青石条石，石面凿痕、边角磨损、缝隙苔土", color="青灰石色 #5E6E72 与淡青苔，湿润处抿深",
                light="阴天散射光，湿润版带柔和天光反射与浅水膜高光", camera="正俯视平铺，石板长边横向", resolution="1024x1024"),
        "{subject}，{style}，{era}，{material}，主色{color}，{light}，{camera}，{resolution}，无缝平铺 tileable，错缝铺砌，石纹与湿润反光自然，厚涂质感，仅地面材质平面",
        "{subject}, {style}, {era}, {material}, palette {color}, {light}, {camera}, {resolution}, seamless tileable, staggered stone paving, natural wear and wet sheen, painterly impasto, ground material texture only",
        {"size": "1024x1024（可平铺 512–1024）", "tileable": True, "channels": "albedo sRGB；wet 版可加 roughness 0.25–0.4", "format": "PNG / JPG", "camera": "正俯视平面"},
        "干版与湿版各生成一张；拖入 stone_slab 槽后舞台预设的 wetness 仍会叠湿地面高光。"))
    # 4 溪水
    cards.append(card(
        "tex_water_foam", "溪水水面法线与泡沫贴图", "贴图", ["贴图", "水", "水面", "泡沫", "无缝"],
        "溪水水面细波、岸边白沫与浅滩纹路，用于水面细节贴图或材质参考。", "water",
        vars_of(subject="江南溪水水面细波与岸边白沫", material="流动细波、浅滩水纹、石岸白边泡沫、碎光", color="石青 #3E7C8F 深水、石绿 #5E9A78 浅水、宣纸白 #EFE7D6 泡沫",
                light="晨雾天光斜照，水面细碎高光，冷青主调", camera="正俯视，溪流自左向右横贯", resolution="1024x1024"),
        "{subject}，{style}，{era}，{material}，主色{color}，{light}，{camera}，{resolution}，无缝平铺 tileable，水面清透有流动感，泡沫沿边缘成带不糊成块，游戏水面贴图",
        "{subject}, {style}, {era}, {material}, palette {color}, {light}, {camera}, {resolution}, seamless tileable, clear flowing water, delicate foam bands along edges, game water texture",
        {"size": "1024x1024（可平铺）", "tileable": True, "channels": "albedo / foam mask sRGB；normal 线性", "format": "PNG", "camera": "正俯视"},
        "当前舞台水面由程序化 water.gdshader 渲染；此槽贴图先用于记录/打包与后续接法线。"))
    # 5 远山云雾
    cards.append(card(
        "backdrop_mountain_mist", "远山 / 云雾背景板", "氛围", ["氛围", "远景", "背景板", "远山", "云雾"],
        "2.5D 远景层：青绿远山剪影与横向雾带，作舞台天幕与远景卡片素材。", "mountain_far",
        vars_of(subject="江南层叠远山与晨雾", style="宋代青绿山水长卷意境，水墨留白叠加厚涂笔触", material="层叠山脊剪影、山腰横雾、淡云带，上虚下实",
                color="远山石青 #3E7C8F 淡化、近山石绿 #5E9A78、雾带宣纸白 #EFE7D6", light="晨光漫射，空气透视明显，远淡近浓",
                camera="横向长卷，山脊位于画面下半部，上方留出天空与云带", resolution="2048x1024"),
        "{subject}，{style}，{era}，{material}，主色{color}，{light}，{camera}，{resolution}，背景板素材，山体下方可被前景遮挡，上方通透可叠天色，空气透视，无建筑无人物",
        "{subject}, {style}, {era}, {material}, palette {color}, {light}, {camera}, {resolution}, backdrop layer asset, lower part opaque for foreground masking, upper part airy for sky blending, atmospheric perspective, no buildings, no people",
        {"size": "2048x1024（主视觉背板 ≤2048）", "tileable": False, "channels": "RGBA（含透明度）sRGB", "format": "PNG", "camera": "横向长卷"},
        "舞台随包远山为程序化占位；此卡对应远景参考槽 mountain_far。"))
    # 6 江南铺面 GLB
    cards.append(card(
        "model_jiangnan_shop_glb", "江南 / 徽派铺面建筑件 GLB", "建筑", ["模型", "建筑", "GLB", "铺面", "江南"],
        "白墙黛瓦两层铺面模块：飞檐、木格窗、木柱、匾额位与灯笼挂点，供 3D 舞台替换/扩景。", "model_shop",
        vars_of(subject="江南徽派两层铺面模块", material="白粉墙、黛瓦坡屋顶、飞檐翘角、深木柱梁、木格窗与木门、空白匾额位、灯笼挂点", color="宣纸白墙、黛青瓦、深褐木构、泥金小饰",
                light="中性白模光照，贴图不烘焙方向阴影", camera="正交 45° 斜俯视预览，原点在建筑底面中心，朝向 +Z 为店门", resolution="2048 贴图，单栋 1000–8000 三角面", tris="1000–8000 三角面（单栋）；单件上限 20 万"),
        "生成低中模 3D 建筑资产：{subject}，{style}，{era}，{material}，{color}，{light}，{camera}，{resolution}，结构规整可拼接，白墙黛瓦比例准确，门窗木构清晰，UV 展开无重叠，游戏可用 GLB",
        "Low-to-mid poly 3D building asset: {subject}, {style}, {era}, {material}, {color}, {light}, {camera}, {resolution}, modular and tileable structure, accurate white-wall dark-tile proportions, clean UVs without overlap, game-ready GLB",
        {"format": "GLB（glTF 2.0 二进制）", "tris": "1000–8000 / 栋；单件 >20 万告警", "unit": "米，1 单位 = 1m", "origin": "底面中心，脚底 y=0", "facing": "+Z 为店门正方向", "textures": "albedo sRGB；可附带 roughness / normal（线性）"},
        "生成后拖入模型槽 model_shop 做面数/尺寸/材质槽校验；舞台当前建筑为程序化模块。"))
    # 7 国风居民立绘
    cards.append(card(
        "char_guofeng_resident", "国风居民 2D 厚涂立绘 / 行走帧", "角色", ["角色", "立绘", "厚涂", "透明底", "纸片人"],
        "舞台纸片人用国风居民厚涂立绘（待机/行走），透明底，四向或单朝正面；也可产出半身立绘。", "ahe",
        vars_of(subject="江南茶肆少女阿禾，青绿襦裙、白围裙、发髻木簪，手提竹篮", material="工笔重彩人物加上厚涂笔触，衣料垂坠有层次，眼神生动", color="石绿、鹅黄与朱砂点缀，肤色温润",
                light="柔和侧逆电影光，轮廓清晰，面部干净通透", camera="正面全身站姿，脚底对齐画幅底部中心，人物占画幅高度约 78%", resolution="单帧 ≥512×768（推荐 768×1152），RGBA 透明底"),
        "国风 2.5D 厚涂角色立绘：{subject}，{style}，{era}，{material}，{color}，{light}，{camera}，{resolution}，透明背景 PNG，完整全身含手脚不裁切，清晰外轮廓，游戏纸片人立绘",
        "Chinese guofeng painterly character standee: {subject}, {style}, {era}, {material}, {color}, {light}, {camera}, {resolution}, transparent background PNG, full body with hands and feet uncropped, clean silhouette, game billboard character art",
        {"format": "PNG（RGBA 透明底）", "size": "≥512×768（推荐 768×1152）；半身立绘 ≥768×960", "directions": "正面 1 张优先；四向/行走帧按槽位约定命名", "anchor": "脚底中心对齐底边", "naming": "assets/art/stage/characters/<id>/idle_down.png 或资源包角色槽"},
        "旧 192×288 图集仅做兜底；厚涂立绘放入角色槽后舞台纸片人立即替换。"))
    # 8 氛围概念图
    cards.append(card(
        "mood_morning_rain", "晨雾 / 雨夜氛围概念图与光照参考", "氛围", ["氛围", "光照", "概念图", "晨雾", "雨夜"],
        "为舞台三套预设定调的厚涂氛围概念图：晨雾、黄昏、雨夜；也用于校准太阳角度、雾色与灯火色温。", "mood_ref",
        vars_of(subject="江南古镇主街的晨雾（或雨夜）氛围概念图", material="白墙黛瓦铺面沿青石街排开，溪水石桥、红灯笼、幌子摊位、纸片人穿行", color="晨雾淡青与米白，灯火暖橙；雨夜深蓝青与暖黄灯池",
                light="晨雾：冷青低角度晨光穿过薄雾；雨夜：青蓝夜色下灯笼暖光点亮湿地", camera="45° 等距斜俯视一屏构图，层次从前景枝叶—街面—屋顶—远山雾气展开", resolution="2048×1152（16:9）"),
        "{subject}，{style}，{era}，{material}，{color}，{light}，{camera}，{resolution}，电影感镜头，空气透视与体积光雾，厚涂油画笔触，国风色彩体系",
        "Atmosphere concept art: {subject}, {style}, {era}, {material}, {color}, {light}, {camera}, {resolution}, cinematic framing, atmospheric perspective with volumetric mist and light, oil-painting impasto brushwork, Chinese guofeng palette",
        {"size": "2048×1152（16:9）", "tileable": False, "channels": "sRGB 参考图", "format": "PNG / JPG", "usage": "参考图：不入舞台贴图，用校准预设参数"},
        "生成后登记为参考图；实际画面仍以舞台 SubViewport 实拍为准。"))
    # 9 绢本 UI
    cards.append(card(
        "ui_silk_gold", "绢本 UI 纹理 / 描金边", "UI", ["UI", "绢本", "描金", "纹理", "边框"],
        "绢本宣纸底纹与描金细边九宫格，用于面板/卡片/按钮底图（本卡只产素材，不改主游戏 UI）。", "ui_silk",
        vars_of(subject="宋代绢本册页底纹与描金边饰", material="米色绢本细织纹、淡墨云纹角饰、细泥金描边、岁月微黄", color="宣纸白 #EFE7D6 底、泥金 #C9A24B 边、黛墨 #2A2A2E 细线",
                light="均匀柔和室内光，无强反光", camera="正视平面，四边描金边对称，可九宫格裁切", resolution="512×512"),
        "{subject}，{style}，{era}，{material}，{color}，{light}，{camera}，{resolution}，无缝或九宫格友好，留白充足，低对比不抢文字，游戏 UI 底图素材",
        "{subject}, {style}, {era}, {material}, {color}, {light}, {camera}, {resolution}, tileable or 9-slice friendly, generous negative space, low contrast for readable UI text, game UI texture asset",
        {"size": "512×512（九宫格边角 48–64px）", "tileable": True, "channels": "RGBA sRGB", "format": "PNG", "usage": "参考/登记槽；主游戏 UI 接入另开卡"},
        "作为 ArtPack 资源槽参考与打包示例，不直接替换主游戏面板。"))
    return cards


def write_prompts(cards):
    os.makedirs(PROMPTS_DIR, exist_ok=True)
    for c in cards:
        p = os.path.join(PROMPTS_DIR, c["id"] + ".json")
        with io.open(p, "w", encoding="utf-8", newline="\n") as f:
            json.dump(c, f, ensure_ascii=False, indent=2, sort_keys=True)
            f.write("\n")
    return PROMPTS_DIR


def make_lantern_glb(path):
    """程序化写一个合法 GLB（灯笼：旋转椭球红纸面 + 顶部金环 + 底部穗杆）。"""
    import math
    verts, norms, idx, prim = [], [], [], []
    def add_lat_lon(cx, cy, cz, rx, ry, rz, seg_u, seg_v, mat_idx):
        base = len(verts) // 3
        start = len(idx)
        for iv in range(seg_v + 1):
            th = math.pi * iv / seg_v
            for iu in range(seg_u + 1):
                ph = 2 * math.pi * iu / seg_u
                x = math.sin(th) * math.cos(ph); y = math.cos(th); z = math.sin(th) * math.sin(ph)
                verts.extend([cx + x * rx, cy + y * ry, cz + z * rz])
                nx, ny, nz = x / rx, y / ry, z / rz
                ln = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
                norms.extend([nx / ln, ny / ln, nz / ln])
        for iv in range(seg_v):
            for iu in range(seg_u):
                a = base + iv * (seg_u + 1) + iu; b = a + 1; c = a + (seg_u + 1); d = c + 1
                idx.extend([a, c, b, b, c, d])
        prim.append((start, len(idx), mat_idx))
    add_lat_lon(0, 0.5, 0, 0.42, 0.52, 0.42, 18, 12, 0)      # 红纸灯身
    add_lat_lon(0, 1.04, 0, 0.22, 0.07, 0.22, 16, 6, 1)      # 金顶盖
    add_lat_lon(0, -0.04, 0, 0.22, 0.07, 0.22, 16, 6, 1)     # 金底盖
    add_lat_lon(0, -0.40, 0, 0.035, 0.24, 0.035, 8, 4, 2)    # 流苏杆
    vbytes = struct.pack("<%df" % len(verts), *verts)
    nbytes = struct.pack("<%df" % len(norms), *norms)
    ibytes = struct.pack("<%dH" % len(idx), *idx)
    # 对齐 4 字节
    def pad4(b):
        return b + b"\x00" * ((4 - len(b) % 4) % 4)
    vbytes = pad4(vbytes); nbytes = pad4(nbytes); ibytes = pad4(ibytes)
    bin_blob = vbytes + nbytes + ibytes
    v_off = 0; n_off = len(vbytes); i_off = len(vbytes) + len(nbytes)
    accessors = [
        {"bufferView": 0, "componentType": 5126, "count": len(verts) // 3, "type": "VEC3", "min": [-0.46, -0.66, -0.46], "max": [0.46, 1.12, 0.46]},
        {"bufferView": 1, "componentType": 5126, "count": len(norms) // 3, "type": "VEC3"},
        {"bufferView": 2, "componentType": 5123, "count": len(idx), "type": "SCALAR"},
    ]
    buffer_views = [
        {"buffer": 0, "byteOffset": v_off, "byteLength": len(vbytes), "target": 34962},
        {"buffer": 0, "byteOffset": n_off, "byteLength": len(nbytes), "target": 34962},
        {"buffer": 0, "byteOffset": i_off, "byteLength": len(ibytes), "target": 34963},
    ]
    primitives = [{"attributes": {"POSITION": 0, "NORMAL": 1}, "indices": 2, "material": 0}]
    gltf = {
        "asset": {"version": "2.0", "generator": "CharacterStudio ArtPack sample_lantern"},
        "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"name": "SampleLantern", "mesh": 0}],
        "meshes": [{"name": "LanternMesh", "primitives": primitives}],
        "materials": [{"name": "lantern_red_paper", "pbrMetallicRoughness": {"baseColorFactor": [0.78, 0.24, 0.16, 1.0], "roughnessFactor": 0.82, "metallicFactor": 0.0}}],
        "accessors": accessors, "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(bin_blob)}],
    }
    jbytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    jbytes += b" " * ((4 - len(jbytes) % 4) % 4)
    total = 12 + 8 + len(jbytes) + 8 + len(bin_blob)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(jbytes), 0x4E4F534A)); f.write(jbytes)
        f.write(struct.pack("<II", len(bin_blob), 0x004E4942)); f.write(bin_blob)
    return {"tris": len(idx) // 3, "verts": len(verts) // 3, "bytes": total}


def sha256_bytes(b):
    return hashlib.sha256(b).hexdigest()


def make_sample_pack(cards):
    src_names = ["plaster.png", "roof_tile.png", "stone_slab.png"]
    slot_map = {"plaster": "files/plaster.png", "roof_tile": "files/roof_tile.png", "stone_slab": "files/stone_slab.png"}
    files_dir = os.path.join(PACK_DIR, "files")
    prompts_out = os.path.join(PACK_DIR, "prompts")
    os.makedirs(files_dir, exist_ok=True)
    os.makedirs(prompts_out, exist_ok=True)
    files_meta = []
    for nm in src_names:
        src = os.path.join(PROC, nm)
        if not os.path.exists(src):
            raise SystemExit("缺少示例贴图 " + src)
        data = open(src, "rb").read()
        dst = os.path.join(files_dir, nm)
        with open(dst, "wb") as f:
            f.write(data)
        files_meta.append({"path": "files/" + nm, "type": "texture", "slot": nm.replace(".png", ""), "bytes": len(data), "sha256": sha256_bytes(data)})
    sample_ids = ["tex_plaster_wall", "tex_roof_tile", "tex_stone_slab", "char_guofeng_resident", "mood_morning_rain"]
    chosen = [c for c in cards if c["id"] in sample_ids]
    for c in chosen:
        with io.open(os.path.join(prompts_out, c["id"] + ".json"), "w", encoding="utf-8", newline="\n") as f:
            json.dump(c, f, ensure_ascii=False, indent=2, sort_keys=True); f.write("\n")
    prompts_meta = []
    for c in chosen:
        pb = io.open(os.path.join(prompts_out, c["id"] + ".json"), "rb").read()
        prompts_meta.append({"id": c["id"], "title": c["title"], "path": "prompts/" + c["id"] + ".json", "bytes": len(pb), "sha256": sha256_bytes(pb)})
    pack = {
        "format": "guofengpack", "formatVersion": 1,
        "name": "国风基础示例包", "version": "0.1.0", "author": "一方水土 · CharacterStudio",
        "license": "示例贴图由本工程程序化生成，可随本工程自由使用；外部生成素材请自行登记来源与许可",
        "description": "云溪主街基础贴图（白墙灰泥 / 黛瓦 / 青石板）+ 5 张常用配方卡；导入后这些贴图与随包兜底一致，用于演示资源包导入校验与槽位绑定，不改变默认画面。",
        "created": "2026-12-19", "dependencies": ["Godot 4.8（插件运行环境）"],
        "slots": slot_map, "files": files_meta, "prompts": prompts_meta,
    }
    with io.open(os.path.join(PACK_DIR, "pack.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(pack, f, ensure_ascii=False, indent=2, sort_keys=True); f.write("\n")
    os.makedirs(os.path.dirname(ZIP_PATH), exist_ok=True)
    with zipfile.ZipFile(ZIP_PATH, "w", zipfile.ZIP_DEFLATED) as z:
        z.write(os.path.join(PACK_DIR, "pack.json"), "pack.json")
        for fm in files_meta:
            z.write(os.path.join(PACK_DIR, fm["path"]), fm["path"])
        for pm in prompts_meta:
            z.write(os.path.join(PACK_DIR, pm["path"]), pm["path"])
    return pack, ZIP_PATH


def main():
    cards = build_cards()
    write_prompts(cards)
    os.makedirs(os.path.dirname(GLB_PATH), exist_ok=True)
    info = make_lantern_glb(GLB_PATH)
    pack, zpath = make_sample_pack(cards)
    print("prompts:", len(cards), "→", PROMPTS_DIR)
    print("glb:", info, "→", GLB_PATH)
    print("pack:", pack["name"], pack["version"], "files", len(pack["files"]), "prompts", len(pack["prompts"]), "zip", os.path.getsize(zpath), "bytes →", zpath)


if __name__ == "__main__":
    main()