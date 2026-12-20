#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""云溪铺面 A · 更精细的 GLB 建筑件（2026-12-19，国风手绘资产包 v0.2 配套）
纯程序化拼装：粉墙 + 黛瓦（曲面举折 + 瓦垄肋）+ 深色木构梁柱 + 木格门窗 + 匾额 + 灯笼 + 马头墙 + 石台基/台阶。
规格：1 单位 = 1 m；脚底 y = 0；正面朝 +Z；包围盒约 5.5 × 5.0 × 4.3 m；目标 1000–8000 三角面。
输出：assets/art/stage/models/model_shop.glb
"""
import json
import math
import os
import struct

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "art", "stage", "models", "model_shop.glb")

MATS = {
    "shop_plaster": {"color": [0.80, 0.74, 0.62, 1.0], "rough": 0.94},
    "shop_roof_tile": {"color": [0.105, 0.125, 0.12, 1.0], "rough": 0.72},
    "shop_wood_dark": {"color": [0.105, 0.052, 0.030, 1.0], "rough": 0.70},
    "shop_wood_warm": {"color": [0.42, 0.20, 0.080, 1.0], "rough": 0.72},
    "shop_stone": {"color": [0.36, 0.37, 0.355, 1.0], "rough": 0.86},
    "shop_lantern_red": {"color": [0.62, 0.085, 0.035, 1.0], "rough": 0.60, "emissive": [0.30, 0.03, 0.01]},
    "shop_paper_glow": {"color": [0.92, 0.74, 0.38, 1.0], "rough": 0.60, "emissive": [0.55, 0.36, 0.14]},
    "shop_gold": {"color": [0.72, 0.48, 0.16, 1.0], "rough": 0.35, "metal": 0.6},
}

# 每个材质一份几何缓存
GEO = {m: {"pos": [], "nrm": [], "uv": [], "idx": []} for m in MATS}


def _norm(v):
    l = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    if l < 1e-9:
        return (0.0, 1.0, 0.0)
    return (v[0] / l, v[1] / l, v[2] / l)


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def add_quad(p0, p1, p2, p3, mat, up_only=False, uv_scale=1.0):
    """四边面 p0→p1→p2→p3；up_only=True 时若法线朝下则自动翻面（屋面/瓦垄用）。"""
    n = _norm(_cross(_sub(p1, p0), _sub(p2, p0)))
    if up_only and n[1] < 0.0:
        p0, p1, p2, p3 = p3, p2, p1, p0
        n = (-n[0], -n[1], -n[2])
    g = GEO[mat]
    base = len(g["pos"])
    w = math.sqrt(sum(c * c for c in _sub(p1, p0))) * uv_scale
    h = math.sqrt(sum(c * c for c in _sub(p3, p0))) * uv_scale
    for p, uv in ((p0, (0.0, 0.0)), (p1, (w, 0.0)), (p2, (w, h)), (p3, (0.0, h))):
        g["pos"].append(p)
        g["nrm"].append(n)
        g["uv"].append(uv)
    g["idx"].extend([base, base + 1, base + 2, base, base + 2, base + 3])


def add_tri(p0, p1, p2, mat, up_only=False):
    n = _norm(_cross(_sub(p1, p0), _sub(p2, p0)))
    if up_only and n[1] < 0.0:
        p0, p1, p2 = p2, p1, p0
        n = (-n[0], -n[1], -n[2])
    g = GEO[mat]
    base = len(g["pos"])
    for p, uv in ((p0, (0.0, 0.0)), (p1, (1.0, 0.0)), (p2, (0.0, 1.0))):
        g["pos"].append(p)
        g["nrm"].append(n)
        g["uv"].append(uv)
    g["idx"].extend([base, base + 1, base + 2])


def add_box(x0, x1, y0, y1, z0, z1, mat):
    add_quad((x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1), mat)
    add_quad((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0), mat)
    add_quad((x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0), mat)
    add_quad((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), mat)
    add_quad((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), mat)
    add_quad((x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0), mat)


def add_prism_y(cx, cz, r, y0, y1, sides, mat, cap_top=True, cap_bottom=False, phase=0.0):
    pts0, pts1 = [], []
    for i in range(sides):
        a = phase + 2.0 * math.pi * i / sides
        pts0.append((cx + r * math.cos(a), y0, cz + r * math.sin(a)))
        pts1.append((cx + r * math.cos(a), y1, cz + r * math.sin(a)))
    for i in range(sides):
        j = (i + 1) % sides
        add_quad(pts0[i], pts1[i], pts1[j], pts0[j], mat)
    if cap_top:
        c = (cx, y1, cz)
        for i in range(sides):
            j = (i + 1) % sides
            add_tri(c, pts1[j], pts1[i], mat, up_only=True)
    if cap_bottom:
        c = (cx, y0, cz)
        for i in range(sides):
            j = (i + 1) % sides
            add_tri(c, pts1[i] if False else pts0[i], pts0[j], mat, up_only=False)


def add_lantern(cx, cy, cz, rx, ry, seg=8, rings=5):
    mat = "shop_lantern_red"
    lat0, lat1 = math.radians(-72.0), math.radians(72.0)
    grid = []
    for i in range(rings + 1):
        lat = lat0 + (lat1 - lat0) * i / rings
        row = []
        for j in range(seg):
            lon = 2.0 * math.pi * j / seg
            row.append((cx + rx * math.cos(lat) * math.cos(lon), cy + ry * math.sin(lat), cz + rx * math.cos(lat) * math.sin(lon)))
        grid.append(row)
    for i in range(rings):
        for j in range(seg):
            k = (j + 1) % seg
            add_quad(grid[i][j], grid[i + 1][j], grid[i + 1][k], grid[i][k], mat)
    # 上下装饰小盖（木色小圆台）
    top_y = cy + ry * math.sin(lat1)
    bot_y = cy + ry * math.sin(lat0)
    add_prism_y(cx, cz, rx * 0.42, top_y - 0.015, top_y + 0.05, seg, "shop_wood_dark", True, False)
    add_prism_y(cx, cz, rx * 0.42, bot_y - 0.05, bot_y + 0.015, seg, "shop_wood_dark", False, True)


# ---------------------------------------------------------------------------
# 尺寸基准
# ---------------------------------------------------------------------------
HALF_W = 2.10      # 墙身半宽
HALF_D = 1.30      # 墙身半深
BASE_Y = 0.28      # 台基顶面
WALL_TOP = 2.85
ROOF_HALF_W = 2.68
ROOF_EAVE_Z = 1.98
ROOF_EAVE_Y = 3.12
ROOF_RIDGE_Y = 4.72
ROOF_UPTURN = 0.24


def roof_y(x, t):
    """屋面高度：t=0 檐口 → t=1 屋脊；1.35 次幂做举折凹曲线；两端檐口微翘。"""
    y = ROOF_EAVE_Y + (ROOF_RIDGE_Y - ROOF_EAVE_Y) * (t ** 1.35)
    y += ROOF_UPTURN * ((abs(x) / ROOF_HALF_W) ** 5) * ((1.0 - t) ** 2)
    return y


def roof_z(t, front=True):
    z = ROOF_EAVE_Z * (1.0 - t)
    return z if front else -z


def build():
    # ---- 1. 石台基与台阶 ----
    add_box(-2.30, 2.30, 0.0, BASE_Y, -1.55, 1.55, "shop_stone")
    add_box(-1.00, 1.00, 0.0, 0.19, 1.55, 1.85, "shop_stone")
    add_box(-1.12, 1.12, 0.0, 0.095, 1.85, 2.16, "shop_stone")

    # ---- 2. 粉墙：侧墙 / 后墙 / 前墙两垛 ----
    add_box(-HALF_W, -HALF_W + 0.20, BASE_Y, WALL_TOP, -HALF_D, HALF_D, "shop_plaster")
    add_box(HALF_W - 0.20, HALF_W, BASE_Y, WALL_TOP, -HALF_D, HALF_D, "shop_plaster")
    add_box(-HALF_W + 0.20, HALF_W - 0.20, BASE_Y, WALL_TOP, -HALF_D, -HALF_D + 0.20, "shop_plaster")
    add_box(-HALF_W + 0.20, -1.36, BASE_Y, WALL_TOP, 1.08, HALF_D, "shop_plaster")
    add_box(1.36, HALF_W - 0.20, BASE_Y, WALL_TOP, 1.08, HALF_D, "shop_plaster")

    # ---- 3. 木柱与柱础 ----
    pillar_pts = [(-2.18, 1.36), (2.18, 1.36), (-2.18, -1.36), (2.18, -1.36), (-1.40, 1.34), (1.40, 1.34)]
    for px, pz in pillar_pts:
        add_prism_y(px, pz, 0.165, BASE_Y, BASE_Y + 0.17, 8, "shop_stone", True, False, math.pi / 8.0)
        add_prism_y(px, pz, 0.108 if abs(px) < 2.0 else 0.118, BASE_Y + 0.17, 3.08, 8, "shop_wood_dark", True, False, math.pi / 8.0)

    # ---- 4. 梁枋与檐檩 ----
    add_box(-2.32, 2.32, 2.92, 3.10, 1.24, 1.42, "shop_wood_dark")
    add_box(-2.32, 2.32, 2.92, 3.10, -1.42, -1.24, "shop_wood_dark")
    add_box(-2.24, -2.08, 2.92, 3.08, -1.42, 1.42, "shop_wood_dark")
    add_box(2.08, 2.24, 2.92, 3.08, -1.42, 1.42, "shop_wood_dark")
    add_box(-2.42, 2.42, 3.06, 3.20, 1.66, 1.80, "shop_wood_dark")
    add_box(-2.42, 2.42, 3.06, 3.20, -1.80, -1.66, "shop_wood_dark")
    # 门楣
    add_box(-1.40, 1.40, 2.46, 2.92, 1.05, 1.19, "shop_wood_dark")
    # 雀替（柱侧小撑）4 个
    for sx in (-1.0, 1.0):
        add_box(sx * 1.40 - 0.24, sx * 1.40 + 0.24, 2.72, 2.92, 1.26, 1.38, "shop_wood_warm")

    # ---- 5. 铺面门扇（四扇）+ 纸心 + 木格 ----
    door_w = 0.63
    gap = 0.035
    x0 = -(4 * door_w + 3 * gap) / 2.0
    for i in range(4):
        dx0 = x0 + i * (door_w + gap)
        dx1 = dx0 + door_w
        add_box(dx0, dx1, BASE_Y, 2.46, 1.03, 1.11, "shop_wood_warm")
        # 门扇边框（深色）
        add_box(dx0, dx1, BASE_Y, BASE_Y + 0.14, 1.11, 1.145, "shop_wood_dark")
        add_box(dx0, dx1, 2.32, 2.46, 1.11, 1.145, "shop_wood_dark")
        add_box(dx0, dx0 + 0.075, BASE_Y, 2.46, 1.11, 1.145, "shop_wood_dark")
        add_box(dx1 - 0.075, dx1, BASE_Y, 2.46, 1.11, 1.145, "shop_wood_dark")
        # 纸心（暖黄宣纸，透光）
        cx0, cx1 = dx0 + 0.10, dx1 - 0.10
        add_quad((cx0, 1.42, 1.128), (cx1, 1.42, 1.128), (cx1, 2.26, 1.128), (cx0, 2.26, 1.128), "shop_paper_glow")
        # 木格：2 竖 3 横
        mid = (dx0 + dx1) / 2.0
        for vx in (mid - 0.11, mid + 0.11):
            add_box(vx - 0.022, vx + 0.022, 1.42, 2.26, 1.13, 1.165, "shop_wood_dark")
        for vy in (1.64, 1.84, 2.04):
            add_box(cx0, cx1, vy - 0.022, vy + 0.022, 1.13, 1.165, "shop_wood_dark")
        # 门心板腰线（下半扇）
        add_box(cx0, cx1, 0.98, 1.02, 1.11, 1.15, "shop_wood_dark")
        add_box(cx0, cx1, 0.56, 0.60, 1.11, 1.15, "shop_wood_dark")

    # ---- 6. 两侧前窗（纸心 + 格）----
    for sx in (-1.0, 1.0):
        wx0 = sx * 1.66 - 0.23
        wx1 = sx * 1.66 + 0.23
        add_quad((wx0, 1.50, 1.292), (wx1, 1.50, 1.292), (wx1, 2.20, 1.292), (wx0, 2.20, 1.292), "shop_paper_glow")
        add_box(wx0 - 0.06, wx1 + 0.06, 1.44, 1.50, 1.27, 1.33, "shop_wood_dark")
        add_box(wx0 - 0.06, wx1 + 0.06, 2.20, 2.26, 1.27, 1.33, "shop_wood_dark")
        add_box(wx0 - 0.06, wx0, 1.44, 2.26, 1.27, 1.33, "shop_wood_dark")
        add_box(wx1, wx1 + 0.06, 1.44, 2.26, 1.27, 1.33, "shop_wood_dark")
        for vx in (sx * 1.66 - 0.115, sx * 1.66 + 0.115):
            add_box(vx - 0.020, vx + 0.020, 1.50, 2.20, 1.295, 1.33, "shop_wood_dark")
        for vy in (1.67, 1.85, 2.03):
            add_box(wx0, wx1, vy - 0.020, vy + 0.020, 1.295, 1.33, "shop_wood_dark")

    # ---- 7. 匾额（木底 + 描金边 + 吊杆）----
    add_box(-0.98, 0.98, 2.20, 2.82, 1.345, 1.415, "shop_gold")
    add_box(-0.92, 0.92, 2.26, 2.76, 1.415, 1.445, "shop_wood_dark")
    for sx in (-0.62, 0.62):
        add_box(sx - 0.022, sx + 0.022, 2.88, 3.10, 1.35, 1.394, "shop_wood_dark")

    # ---- 8. 两盏檐下灯笼 ----
    for sx in (-1.95, 1.95):
        add_box(sx - 0.016, sx + 0.016, 2.72, 3.08, 1.47, 1.502, "shop_wood_dark")
        add_lantern(sx, 2.50, 1.49, 0.21, 0.25)

    # ---- 9. 黛瓦屋面（举折曲面，前后两坡）----
    nx, nt = 8, 8
    for front in (True, False):
        xs = [-ROOF_HALF_W + 2.0 * ROOF_HALF_W * i / nx for i in range(nx + 1)]
        ts = [i / nt for i in range(nt + 1)]
        for i in range(nx):
            for j in range(nt):
                p00 = (xs[i], roof_y(xs[i], ts[j]), roof_z(ts[j], front))
                p10 = (xs[i + 1], roof_y(xs[i + 1], ts[j]), roof_z(ts[j], front))
                p11 = (xs[i + 1], roof_y(xs[i + 1], ts[j + 1]), roof_z(ts[j + 1], front))
                p01 = (xs[i], roof_y(xs[i], ts[j + 1]), roof_z(ts[j + 1], front))
                add_quad(p00, p10, p11, p01, "shop_roof_tile", up_only=True)

    # ---- 10. 瓦垄肋（13 条 × 前后两坡 × 8 段）----
    n_ribs = 13
    for ri in range(n_ribs):
        rx = -2.48 + 4.96 * ri / (n_ribs - 1)
        for front in (True, False):
            prev = None
            for j in range(nt + 1):
                t = j / nt
                yc = roof_y(rx, t) + 0.055
                yl = roof_y(rx - 0.042, t) + 0.008
                yr = roof_y(rx + 0.042, t) + 0.008
                z = roof_z(t, front)
                cur = ((rx - 0.042, yl, z), (rx, yc, z), (rx + 0.042, yr, z))
                if prev is not None:
                    add_quad(prev[0], prev[1], cur[1], cur[0], "shop_roof_tile", up_only=True)
                    add_quad(prev[1], prev[2], cur[2], cur[1], "shop_roof_tile", up_only=True)
                prev = cur

    # ---- 11. 正脊与翘角 ----
    add_box(-2.74, 2.74, ROOF_RIDGE_Y - 0.03, ROOF_RIDGE_Y + 0.17, -0.13, 0.13, "shop_roof_tile")
    for sx in (-1.0, 1.0):
        add_box(sx * 2.70 - 0.07, sx * 2.70 + 0.07, ROOF_RIDGE_Y + 0.05, ROOF_RIDGE_Y + 0.34, -0.09, 0.09, "shop_roof_tile")

    # ---- 12. 马头墙（两侧三叠，粉墙 + 黛瓦压顶）----
    steps = [(-1.55, 1.55, 2.85, 3.35), (-1.05, 1.05, 3.35, 3.96), (-0.50, 0.50, 3.96, 4.80)]
    for sx in (-1.0, 1.0):
        gx0 = sx * 2.14 - 0.08
        gx1 = sx * 2.14 + 0.08
        cx0 = sx * 2.14 - 0.125
        cx1 = sx * 2.14 + 0.125
        for z0, z1, y0, y1 in steps:
            add_box(gx0, gx1, y0, y1, z0, z1, "shop_plaster")
            add_box(cx0, cx1, y1, y1 + 0.07, z0 - 0.08, z1 + 0.08, "shop_roof_tile")


def export_glb():
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    buf = bytearray()
    buffer_views = []
    accessors = []
    primitives = []
    mat_names = list(MATS.keys())
    tri_count = 0
    vert_count = 0

    def add_view(data, target):
        while len(buf) % 4 != 0:
            buf.append(0)
        off = len(buf)
        buf.extend(data)
        buffer_views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data), "target": target})
        return len(buffer_views) - 1

    for mi, mname in enumerate(mat_names):
        g = GEO[mname]
        n = len(g["pos"])
        if n == 0:
            continue
        vert_count += n
        tri_count += len(g["idx"]) // 3
        pos_bytes = b"".join(struct.pack("<3f", *p) for p in g["pos"])
        nrm_bytes = b"".join(struct.pack("<3f", *v) for v in g["nrm"])
        uv_bytes = b"".join(struct.pack("<2f", *t) for t in g["uv"])
        idx_bytes = b"".join(struct.pack("<I", i) for i in g["idx"])
        bv_p = add_view(pos_bytes, 34962)
        bv_n = add_view(nrm_bytes, 34962)
        bv_u = add_view(uv_bytes, 34962)
        bv_i = add_view(idx_bytes, 34963)
        xs = [p[0] for p in g["pos"]]
        ys = [p[1] for p in g["pos"]]
        zs = [p[2] for p in g["pos"]]
        a_p = len(accessors)
        accessors.append({"bufferView": bv_p, "componentType": 5126, "count": n, "type": "VEC3",
                          "min": [min(xs), min(ys), min(zs)], "max": [max(xs), max(ys), max(zs)]})
        a_n = len(accessors)
        accessors.append({"bufferView": bv_n, "componentType": 5126, "count": n, "type": "VEC3"})
        a_u = len(accessors)
        accessors.append({"bufferView": bv_u, "componentType": 5126, "count": n, "type": "VEC2"})
        a_i = len(accessors)
        accessors.append({"bufferView": bv_i, "componentType": 5125, "count": len(g["idx"]), "type": "SCALAR"})
        primitives.append({"attributes": {"POSITION": a_p, "NORMAL": a_n, "TEXCOORD_0": a_u}, "indices": a_i, "material": mi})

    materials = []
    for mname in mat_names:
        d = MATS[mname]
        m = {"name": mname, "pbrMetallicRoughness": {"baseColorFactor": d["color"], "metallicFactor": d.get("metal", 0.0), "roughnessFactor": d["rough"]}}
        if "emissive" in d:
            m["emissiveFactor"] = d["emissive"]
        if mname in ("shop_roof_tile", "shop_paper_glow"):
            m["doubleSided"] = True
        materials.append(m)

    doc = {
        "asset": {"version": "2.0", "generator": "yifang-shuitu procedural GLB builder (make_jiangnan_shop_glb.py)"},
        "scene": 0,
        "scenes": [{"name": "jiangnan_shop_a", "nodes": [0]}],
        "nodes": [{"name": "jiangnan_shop_a", "mesh": 0}],
        "meshes": [{"name": "jiangnan_shop_a_mesh", "primitives": primitives}],
        "materials": materials,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(buf)}],
    }
    json_bytes = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "
    while len(buf) % 4 != 0:
        buf.append(0)
    total = 12 + 8 + len(json_bytes) + 8 + len(buf)
    with open(OUT, "wb") as fh:
        fh.write(struct.pack("<III", 0x46546C67, 2, total))
        fh.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        fh.write(json_bytes)
        fh.write(struct.pack("<II", len(buf), 0x004E4942))
        fh.write(bytes(buf))
    print("glb", OUT, os.path.getsize(OUT), "tris", tri_count, "verts", vert_count, "mats", len(materials))


if __name__ == "__main__":
    build()
    export_glb()