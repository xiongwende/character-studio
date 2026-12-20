# -*- coding: utf-8 -*-
"""角色卡片 → 分件中模网格（3–10 万三角面 / 人）。

分件（可各自带动画变换）：legL legR torso skirt armL armR head held
中模密度：头 28×20 椭球 + 五官/耳/鼻/发束；躯干 36 段 × 10 环放样；袍摆 48 段起褶；
手臂 16 段宽袖 + 手 + 五指；每件都是独立可复用的参数化图元。
"""
import json, os
import numpy as np
from .math3d import hex_rgb
from . import mesh as M

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# 兼容两种布局：主工程 tools/character-studio/parts3d，以及打包后 rig-gen/parts3d
_cands = [os.path.join(HERE, "character-studio", "parts3d"), os.path.join(HERE, "parts3d")]
PARTS3D = next((p for p in _cands if os.path.isdir(p)), _cands[0])


def load_lib():
    out = {}
    for n in ("materials", "palettes", "outfits"):
        out[n] = json.load(open(os.path.join(PARTS3D, n + ".json"), encoding="utf-8"))
    return out


def _rel(geom, pivot):
    pivot = np.asarray(pivot, np.float32)
    g = dict(geom); g["v"] = (geom["v"] - pivot).astype(np.float32)
    return g


def _shift(geom, off):
    g = dict(geom); g["v"] = (geom["v"] + np.asarray(off, np.float32)).astype(np.float32)
    return g


def build_character(role, lib, detail=1.95):
    M.DETAIL = detail
    pal = lib["palettes"]["palettes"][role["palette"]]
    if role.get("colors"):
        pal = dict(pal); pal.update(role["colors"])
    outfit = lib["outfits"]["outfits"][role["outfit"]]
    age = role.get("age", "mid")
    build = role.get("build", "std")
    ghost = bool(role.get("ghost", False))
    G = hex_rgb

    def C(key):
        return G(pal[key])

    robe, robe_d, trouser, sash, trim = C("robe"), C("robe_dark"), C("trouser"), C("sash"), C("trim")
    skin, hair, hatc, shoe = C("skin"), C("hair"), C("hat"), C("shoe")
    if ghost:  # 煞气 / 幽魂：青灰肤色、墨青发色
        skin = skin * 0.62 + G("#9FB8C4") * 0.38
        hair = hair * 0.6 + G("#16303A") * 0.4
        robe = robe * 0.72 + G("#1E3A44") * 0.28
        trim = trim * 0.8 + G("#7FB6C4") * 0.2

    # 体型参数
    sw = {"slim": 0.185, "std": 0.215, "stout": 0.245}[build]
    crx = {"slim": 0.135, "std": 0.160, "stout": 0.190}[build]
    crz = {"slim": 0.100, "std": 0.118, "stout": 0.140}[build]
    wrx = {"slim": 0.105, "std": 0.128, "stout": 0.165}[build]
    wr = {"slim": 0.17, "std": 0.20, "stout": 0.24}[build]
    cut = outfit["cut"]
    hem_y = {"short": 0.60, "mid": 0.36, "long": 0.09}[cut]
    hem_r = {"short": wr * 1.08, "mid": wr * 1.30, "long": wr * 1.42}[cut]
    skin_m = "ghost" if ghost else "skin"
    cloth_m = "ghost" if ghost else "cloth"
    silk_m = "ghost" if ghost else "silk"
    hair_m = "ghost" if ghost else "hair"

    pivots = {"legL": np.array([0.085, 0.80, 0.0]), "legR": np.array([-0.085, 0.80, 0.0]),
              "torso": np.array([0.0, 0.92, 0.0]), "skirt": np.array([0.0, 0.92, 0.0]),
              "armL": np.array([sw + 0.005, 1.345, 0.0]), "armR": np.array([-(sw + 0.005), 1.345, 0.0]),
              "head": np.array([0.0, 1.44, 0.0]), "held": np.array([-(sw + 0.005), 1.345, 0.0])}
    groups = {}

    # ── 腿（含鞋、裤脚）────────────────────────────────────
    legs = []
    for sx in (1, -1):
        px = 0.085 * sx
        prof = [(0.80, 0.082, 0.084), (0.62, 0.076, 0.078), (0.44, 0.070, 0.072), (0.26, 0.060, 0.062), (0.10, 0.052, 0.054), (0.06, 0.054, 0.056)]
        g = M.loft([(y, r, rz, px, 0.0) for (y, r, rz) in prof], cloth_m, trouser, segs=18)
        if cut == "short":
            g2 = M.loft([(0.60, 0.086, 0.088, px, 0), (0.42, 0.080, 0.082, px, 0)], cloth_m, robe_d, segs=18, cap_top=False, cap_bottom=False)
            legs_g = M.merge([g, g2])
        else:
            legs_g = g
        shoe_g = M.ellipsoid((px, 0.038, 0.035), (0.055, 0.036, 0.105), "cloth", shoe, 16, 10)
        sole = M.box((px, 0.012, 0.03), (0.105, 0.022, 0.205), "ink", G("#1D1A17"))
        legs.append((sx, M.merge([legs_g, shoe_g, sole])))
    groups["legL"] = [{"key": "leg", "geom": _rel(legs[0][1], pivots["legL"])}]
    groups["legR"] = [{"key": "leg", "geom": _rel(legs[1][1], pivots["legR"])}]

    # ── 身躯（袍身 / 交领 / 腰带 / 垂穗 / 马甲 / 围裙）──────────
    tv = []
    body_prof = [(0.90, wrx * 1.0, crz * 0.96), (0.98, wrx * 1.02, crz * 0.98), (1.08, crx * 1.0, crz * 1.02),
                 (1.20, crx * 1.06, crz * 1.06), (1.30, sw + 0.012, crz * 0.98), (1.37, sw * 0.74, crz * 0.76),
                 (1.425, 0.072, 0.062)]
    tv.append(M.loft([(y, rx, rz, 0, 0) for (y, rx, rz) in body_prof], cloth_m, robe, segs=36, cap_bottom=False, cap_top=True))
    # 交领：左右两片斜襟 + 领缘
    if outfit["trim"]:
        for sgn in (1, -1):
            pts = [(sgn * 0.075, 1.405, 0.045), (sgn * 0.035, 1.33, crz * 0.99), (-sgn * 0.02, 1.20, crz * 1.07), (-sgn * 0.06, 1.08, crz * 1.0)]
            tv.append(M.tube(pts, 0.018, cloth_m, trim, segs=8))
        tv.append(M.torus((0, 1.415, 0.0), 0.085, 0.022, cloth_m, trim, 28, 8))
    # 腰带 + 结 + 垂穗
    belt = M.loft([(0.935, wrx * 1.06, crz * 1.04, 0, 0), (0.945, wrx * 1.10, crz * 1.08, 0, 0), (0.975, wrx * 1.10, crz * 1.08, 0, 0), (0.985, wrx * 1.06, crz * 1.04, 0, 0)], silk_m, sash, segs=36, cap_top=False, cap_bottom=False)
    tv.append(belt)
    tv.append(M.ellipsoid((0, 0.958, crz * 1.08 + 0.012), (0.036, 0.032, 0.022), silk_m, sash, 14, 10))
    tv.append(M.tube([(0.012, 0.94, crz * 1.08 + 0.016), (0.03, 0.84, crz * 1.05 + 0.03), (0.045, 0.72, crz * 1.0 + 0.05)], [0.018, 0.016, 0.012], silk_m, sash, segs=8))
    tv.append(M.tube([(-0.012, 0.94, crz * 1.08 + 0.016), (-0.025, 0.86, crz * 1.05 + 0.03), (-0.035, 0.76, crz * 1.0 + 0.048)], [0.017, 0.015, 0.011], silk_m, sash, segs=8))
    # 马甲（掌柜 / 里正 / 戏袍）
    if outfit.get("vest"):
        vprof = [(0.96, wrx * 1.04, crz * 1.04), (1.10, crx * 1.03, crz * 1.08), (1.26, crx * 1.09, crz * 1.10), (1.34, sw + 0.02, crz * 1.0)]
        tv.append(M.loft([(y, rx, rz, 0, 0) for (y, rx, rz) in vprof], silk_m, sash if cut != "long" else robe_d, segs=30, cap_top=False, cap_bottom=False))
    # 围裙（茶女 / 纸作 / 绣娘）：前片 + 腰带
    if outfit.get("apron"):
        ap = M.box((0, 0.62, crz * 1.02 + 0.055), (wrx * 1.5, 0.56, 0.016), cloth_m, trim, rot=np.array([[1, 0, 0], [0, 1, 0.04], [0, -0.04, 1]]))
        tv.append(ap)
    torso_geom = M.merge(tv)
    groups["torso"] = [{"key": "torso", "geom": _rel(torso_geom, pivots["torso"])}]

    # ── 袍摆 / 裙（起褶放样 + 下摆滚边）──────────────────────
    sv = []
    if cut in ("mid", "long"):
        rings = []
        n_r = 10 if cut == "long" else 7
        for i in range(n_r):
            t = i / (n_r - 1)
            y = 0.93 + (hem_y - 0.93) * t
            r = wrx * 1.04 + (hem_r - wrx * 1.04) * (t ** 0.85)
            rz = crz * 1.02 + (hem_r * 0.82 - crz * 1.02) * (t ** 0.85)
            rings.append((y, r, rz, 0, 0))
        sv.append(M.loft(rings, silk_m if outfit["sleeve"] == "wide" else cloth_m, robe, segs=48, cap_top=False, cap_bottom=False, pleat=0.055 if cut == "long" else 0.04, pleat_n=9))
        sv.append(M.torus((0, hem_y + 0.02, 0), hem_r * 0.98, 0.022, cloth_m, sash if outfit["trim"] else robe_d, 44, 8))
    else:
        rings = [(0.93, wrx * 1.05, crz * 1.03, 0, 0), (0.80, wr * 1.04, crz * 1.08, 0, 0), (0.66, hem_r * 1.06, crz * 1.14, 0, 0), (0.60, hem_r * 1.08, crz * 1.16, 0, 0)]
        sv.append(M.loft(rings, cloth_m, robe, segs=40, cap_top=False, cap_bottom=False, pleat=0.035, pleat_n=7))
        sv.append(M.torus((0, 0.605, 0), hem_r * 1.05, 0.018, cloth_m, robe_d, 40, 8))
    # 蓑衣（船工）：外披草编大摆
    if outfit.get("cape"):
        cp = [(1.36, 0.10, 0.09), (1.28, sw + 0.06, crz + 0.07), (1.14, sw + 0.10, crz + 0.11), (1.00, sw + 0.14, crz + 0.14), (0.93, sw + 0.15, crz + 0.15)]
        sv.append(M.loft([(y, rx, rz, 0, 0) for (y, rx, rz) in cp], "straw", G("#A88C5A"), segs=40, cap_top=False, cap_bottom=False, pleat=0.10, pleat_n=14))
    # 衣摆飘带
    sv.append(M.tube([(0.05, 0.90, -crz * 1.02 - 0.02), (0.10, 0.70, -crz * 1.3 - 0.07), (0.14, 0.50, -crz * 1.6 - 0.10)], [0.026, 0.03, 0.022], silk_m, sash, segs=8))
    skirt_geom = M.merge(sv)
    groups["skirt"] = [{"key": "skirt", "geom": _rel(skirt_geom, pivots["torso"])}]

    # ── 手臂（宽袖放样 + 袖口 + 手 + 五指）────────────────────
    def arm_geom(sx):
        # 局部：肩在原点，向下 -Y；袖长 0.50，手在 -0.56
        sleeve = outfit["sleeve"]
        if sleeve == "wide":
            prof = [(0.02, 0.082, 0.082), (-0.10, 0.078, 0.080), (-0.26, 0.080, 0.082), (-0.44, 0.098, 0.100), (-0.50, 0.104, 0.104)]
        elif sleeve == "rolled":
            prof = [(0.02, 0.080, 0.080), (-0.10, 0.074, 0.076), (-0.24, 0.070, 0.072), (-0.28, 0.074, 0.075)]
        else:
            prof = [(0.02, 0.080, 0.080), (-0.10, 0.074, 0.076), (-0.26, 0.068, 0.070), (-0.44, 0.062, 0.064), (-0.50, 0.060, 0.062)]
        parts = [M.loft([(y, r, rz, 0, 0) for (y, r, rz) in prof], cloth_m, robe, segs=16)]
        cuff_y = prof[-1][0]
        parts.append(M.torus((0, cuff_y - 0.005, 0), prof[-1][1], 0.016, cloth_m, trim if outfit["trim"] else robe_d, 18, 6))
        if sleeve == "rolled":
            # 露出的小臂 + 手
            parts.append(M.loft([(-0.27, 0.052, 0.054, 0, 0), (-0.42, 0.045, 0.047, 0, 0), (-0.50, 0.040, 0.042, 0, 0)], skin_m, skin, segs=14))
        hand_y = -0.535
        parts.append(M.ellipsoid((0, hand_y, 0.02), (0.040, 0.052, 0.032), skin_m, skin, 16, 10))
        for fi in range(4):
            fx = (-0.027 + fi * 0.018)
            parts.append(M.tube([(fx, hand_y - 0.035, 0.022), (fx, hand_y - 0.075, 0.03), (fx * 0.9, hand_y - 0.098, 0.036)], [0.010, 0.009, 0.007], skin_m, skin, segs=7))
        parts.append(M.tube([(sx * -0.036, hand_y - 0.01, 0.03), (sx * -0.062, hand_y - 0.04, 0.05), (sx * -0.058, hand_y - 0.064, 0.06)], [0.012, 0.010, 0.008], skin_m, skin, segs=7))
        return M.merge(parts)

    groups["armL"] = [{"key": "arm", "geom": arm_geom(1)}]
    groups["armR"] = [{"key": "arm", "geom": arm_geom(-1)}]

    # ── 头（颅 / 颌 / 耳 / 鼻 / 颈 / 发 / 帽 / 五官表情件）─────
    hv = []
    hv.append(("neck", M.loft([(1.40, 0.058, 0.056, 0, 0), (1.46, 0.054, 0.052, 0, 0), (1.50, 0.058, 0.056, 0, 0)], skin_m, skin, segs=18, cap_top=False, cap_bottom=False)))
    hv.append(("skull", M.ellipsoid((0, 1.575, 0), (0.098, 0.118, 0.104), skin_m, skin, 28, 20)))
    hv.append(("jaw", M.ellipsoid((0, 1.512, 0.014), (0.079, 0.074, 0.084), skin_m, skin, 24, 16)))
    for sx in (1, -1):
        hv.append(("ear", M.ellipsoid((sx * 0.100, 1.566, 0.0), (0.020, 0.038, 0.024), skin_m, skin, 12, 8)))
    hv.append(("nose", M.ellipsoid((0, 1.552, 0.104), (0.015, 0.030, 0.024), skin_m, skin, 12, 8)))
    # 头发：发盖 + 后发 + 鬓发（按 hat 区分造型）
    hat = role.get("hat", "bun")
    hair_col = hair.copy()
    if age == "old":
        hair_col = hair * 0.45 + G("#C9C6BE") * 0.55
    hv.append(("haircap", M.ellipsoid((0, 1.592, -0.012), (0.108, 0.112, 0.112), hair_m, hair_col, 26, 16)))
    if hat in ("bun",) or hat == "kerchief":
        hv.append(("bun", M.ellipsoid((0, 1.700, -0.025), (0.050, 0.048, 0.050), hair_m, hair_col, 16, 10)))
        hv.append(("hairpin", M.tube([(-0.09, 1.705, -0.02), (0.09, 1.715, -0.03)], 0.008, "jade", G("#7FB09A"), segs=8)))
    if hat in ("bun", "kerchief"):
        # 女式长发：三股垂背发束
        for k in (-1, 0, 1):
            hv.append(("hairlock", M.tube([(k * 0.045, 1.58, -0.09), (k * 0.055, 1.40, -0.12), (k * 0.060, 1.20, -0.125), (k * 0.06, 1.08, -0.12)], [0.035, 0.032, 0.024, 0.010], hair_m, hair_col, segs=10)))
    if hat in ("topknot", "cloth_cap", "official_cap", "opera_crown", "felt_cap", "straw"):
        hv.append(("topknot", M.ellipsoid((0, 1.705, -0.01), (0.042, 0.042, 0.042), hair_m, hair_col, 16, 10)))
    # 帽子
    if hat == "straw":
        cap = [(1.700, 0.30, 0.30), (1.735, 0.235, 0.235), (1.79, 0.15, 0.15), (1.845, 0.055, 0.055), (1.865, 0.012, 0.012)]
        hv.append(("hat", M.loft([(y, r, r, 0, 0) for (y, r, r) in cap], "straw", G("#C2A468"), segs=36, cap_bottom=True, cap_top=True)))
        hv.append(("hatband", M.torus((0, 1.705, 0), 0.295, 0.015, "straw", G("#8E7444"), 36, 6)))
    elif hat == "cloth_cap":
        hv.append(("hat", M.loft([(1.64, 0.112, 0.115, 0, -0.005), (1.70, 0.105, 0.108, 0, 0), (1.755, 0.085, 0.082, 0, -0.005), (1.78, 0.05, 0.045, 0, -0.01)], cloth_m, hatc, segs=24)))
        hv.append(("hatwing", M.box((0, 1.69, -0.10), (0.05, 0.10, 0.02), cloth_m, hatc)))
    elif hat == "official_cap":
        hv.append(("hat", M.loft([(1.63, 0.112, 0.116, 0, -0.005), (1.72, 0.105, 0.108, 0, 0), (1.785, 0.070, 0.070, 0, -0.01)], "silk", G("#1F2328"), segs=24)))
        for sx in (1, -1):
            hv.append(("hatwing", M.box((sx * 0.19, 1.705, -0.03), (0.17, 0.030, 0.012), "silk", G("#1F2328"), rot=np.array([[1, 0, 0], [0, 1, 0], [0, -0.12 * sx, 1]]))))
    elif hat == "opera_crown":
        hv.append(("crown", M.torus((0, 1.68, 0), 0.105, 0.022, "silk", sash, 28, 8)))
        for k in range(7):
            a = -0.9 + k * 0.3
            hv.append(("bead", M.ellipsoid((np.sin(a) * 0.105, 1.735 + 0.024 * np.cos(a * 2), np.cos(a) * 0.095 - 0.01), (0.021, 0.021, 0.021), "jade", G("#E8D8A0") if k % 2 else G("#D0503C"), 12, 8)))
        for sx in (1, -1):
            hv.append(("plume", M.tube([(sx * 0.09, 1.74, 0.0), (sx * 0.20, 1.88, -0.04), (sx * 0.34, 1.96, -0.10), (sx * 0.42, 1.90, -0.14)], [0.016, 0.014, 0.010, 0.004], "straw", G("#D8C078"), segs=8)))
    elif hat == "kerchief":
        hv.append(("kerchief", M.ellipsoid((0, 1.60, -0.018), (0.112, 0.104, 0.112), cloth_m, hatc, 24, 14)))
        hv.append(("knot", M.ellipsoid((0, 1.58, -0.13), (0.04, 0.035, 0.026), cloth_m, hatc, 12, 8)))
    elif hat == "felt_cap":
        hv.append(("hat", M.loft([(1.64, 0.112, 0.114, 0, -0.005), (1.72, 0.108, 0.108, 0, 0), (1.765, 0.085, 0.082, 0, -0.005), (1.785, 0.04, 0.04, 0, -0.005)], "straw", hatc, segs=24)))
        hv.append(("hatbrim", M.torus((0, 1.645, 0), 0.112, 0.018, "straw", hatc * 0.85, 26, 6)))
    # 表情件（k 键名由表情变换驱动）：眉、眼、嘴
    ink = G("#1E1A18")
    for sx, nm in ((1, "browL"), (-1, "browR")):
        hv.append((nm, M.tube([(sx * 0.018, 1.612, 0.094), (sx * 0.040, 1.618, 0.091), (sx * 0.062, 1.612, 0.082)], 0.0075, "ink", hair_col, segs=6)))
    for sx, nm in ((1, "eyeL"), (-1, "eyeR")):
        hv.append((nm, M.ellipsoid((sx * 0.038, 1.586, 0.092), (0.017, 0.0115, 0.010), "ink", ink, 14, 8)))
    hv.append(("mouth", M.tube([(-0.022, 1.512, 0.092), (0.0, 1.508, 0.096), (0.022, 1.512, 0.092)], 0.0075, "ink", G("#7A3A34"), segs=6)))
    hv.append(("mouthOpen", M.ellipsoid((0.0, 1.503, 0.094), (0.018, 0.012, 0.010), "ink", G("#6E2A26"), 14, 10)))
    head_items = [{"key": k, "geom": _rel(g, pivots["head"])} for (k, g) in hv]
    groups["head"] = head_items

    # ── 手持物（挂在右手：局部原点 = 右肩）──────────────────
    prop = role.get("prop", "")
    held_items = []
    if prop:
        held_items = [{"key": "held", "geom": prop_geom(prop, G)}]
    groups["held"] = held_items

    total = 0
    for items in groups.values():
        for it in items:
            total += M.tri_count(it["geom"])
    # 发型/表情等小件名称映射，供随机卡片描述
    return {"groups": groups, "pivots": pivots, "tris": total, "ghost": ghost, "outfit": role["outfit"], "hat": hat, "prop": prop}


def prop_geom(prop, G):
    """手持道具（右手局部：肩在原点，手在 (0,-0.56,0.03)）。"""
    hy = -0.56
    wood = G("#7A5A3A"); wood_d = G("#4E3A26"); metal = G("#B9BEC4"); red = G("#B8432F"); paper = G("#E6D8B8")
    if prop == "hoe":
        return M.merge([M.tube([(0, hy + 0.28, 0.02), (0, hy - 0.55, 0.10)], 0.024, "wood", wood, segs=10),
                        M.box((0, hy - 0.56, 0.115), (0.16, 0.055, 0.03), "metal", metal, rot=np.array([[1, 0, 0], [0, 0.5, -0.86], [0, 0.86, 0.5]]))])
    if prop == "rod":
        return M.merge([M.tube([(0, hy + 0.05, 0.0), (0.05, hy + 0.30, 0.02), (0.12, hy + 2.4, 0.35)], [0.014, 0.012, 0.004], "wood", wood, segs=8),
                        M.tube([(0.12, hy + 2.4, 0.35), (0.14, hy + 0.6, 0.42)], 0.003, "paper", G("#D8D4C8"), segs=4)])
    if prop == "lantern":
        return M.merge([M.tube([(0, hy + 0.05, 0.02), (0.0, hy - 0.12, 0.05)], 0.012, "wood", wood_d, segs=8),
                        M.torus((0, hy - 0.15, 0.05), 0.045, 0.010, "wood", wood_d, 16, 6),
                        M.ellipsoid((0, hy - 0.30, 0.05), (0.085, 0.095, 0.085), "paper", red, 20, 14),
                        M.torus((0, hy - 0.30, 0.05), 0.085, 0.010, "wood", wood_d, 20, 6),
                        M.tube([(0, hy - 0.40, 0.05), (0, hy - 0.52, 0.04)], 0.010, "silk", G("#D8B45A"), segs=6)])
    if prop == "book":
        return M.merge([M.box((0, hy - 0.05, 0.06), (0.16, 0.22, 0.035), "paper", paper, rot=np.array([[1, 0, 0], [0, 1, -0.25], [0, 0.25, 1]])),
                        M.box((0, hy - 0.05, 0.078), (0.14, 0.045, 0.012), "paper", G("#3A3A40"), rot=np.array([[1, 0, 0], [0, 1, -0.25], [0, 0.25, 1]]))])
    if prop == "abacus":
        parts = [M.box((0, hy - 0.22, 0.07), (0.26, 0.18, 0.025), "wood", wood_d)]
        for i in range(7):
            parts.append(M.tube([(-0.115 + i * 0.038, hy - 0.31, 0.088), (-0.115 + i * 0.038, hy - 0.13, 0.088)], 0.006, "wood", wood, segs=5))
            for j in range(3):
                parts.append(M.ellipsoid((-0.115 + i * 0.038, hy - 0.30 + j * 0.055, 0.09), (0.014, 0.02, 0.012), "wood", wood, 8, 6))
        return M.merge(parts)
    if prop == "gong":
        return M.merge([M.tube([(0, hy, 0.02), (0, hy - 0.10, 0.05)], 0.012, "wood", wood, segs=8),
                        M.ellipsoid((0, hy - 0.20, 0.07), (0.16, 0.16, 0.03), "metal", G("#C9A84C"), 24, 12),
                        M.ellipsoid((0, hy - 0.20, 0.10), (0.05, 0.05, 0.03), "metal", G("#E0C068"), 12, 8)])
    if prop == "blade":
        return M.merge([M.tube([(0, hy, 0.02), (0, hy - 0.22, 0.04)], 0.022, "wood", wood_d, segs=8),
                        M.torus((0, hy - 0.20, 0.04), 0.04, 0.010, "metal", metal, 14, 6),
                        M.box((0, hy + 0.48, 0.02), (0.075, 0.62, 0.022), "metal", metal),
                        M.box((0, hy + 0.80, 0.02), (0.045, 0.16, 0.020), "metal", G("#D8DEE4"), rot=np.array([[1, 0, 0], [0, 1, 0], [0, 0, 1]]))])
    if prop == "fan":
        return M.merge([M.tube([(0, hy, 0.02), (0, hy + 0.02, 0.04)], 0.014, "wood", wood_d, segs=6),
                        M.ellipsoid((0, hy - 0.10, 0.08), (0.16, 0.14, 0.02), "paper", paper, 20, 10),
                        M.tube([(0, hy - 0.02, 0.07), (0, hy - 0.16, 0.10)], 0.008, "wood", wood, segs=5)])
    if prop == "basket":
        return M.merge([M.torus((0, hy - 0.22, 0.05), 0.15, 0.015, "straw", G("#A88C5A"), 22, 6),
                        M.loft([(hy - 0.30, 0.11, 0.11, 0, 0.05), (hy - 0.20, 0.155, 0.155, 0, 0.05), (hy - 0.14, 0.16, 0.16, 0, 0.05)], "straw", G("#B89C64"), segs=22, cap_bottom=True, cap_top=False)])
    if prop == "hammer":
        return M.merge([M.tube([(0, hy + 0.05, 0.02), (0, hy - 0.26, 0.06)], 0.016, "wood", wood, segs=8),
                        M.box((0, hy - 0.27, 0.06), (0.14, 0.07, 0.09), "wood", wood_d)])
    if prop == "brush":
        return M.merge([M.tube([(0, hy - 0.02, 0.03), (0, hy + 0.22, 0.06)], 0.011, "wood", wood_d, segs=8),
                        M.tube([(0, hy - 0.02, 0.03), (0, hy - 0.10, 0.04), (0, hy - 0.16, 0.045)], [0.011, 0.018, 0.0], "ink", G("#222222"), segs=8)])
    if prop == "staff":
        return M.merge([M.tube([(0, hy + 0.14, 0.02), (0, hy - 0.44, 0.06)], [0.024, 0.028, 0.022], "wood", wood_d, segs=10),
                        M.ellipsoid((0, hy + 0.16, 0.02), (0.04, 0.045, 0.04), "wood", wood, 12, 8)])
    return M.ellipsoid((0, hy - 0.05, 0.05), (0.05, 0.05, 0.05), "wood", wood, 10, 8)