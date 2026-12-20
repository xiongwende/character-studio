# -*- coding: utf-8 -*-
"""CharacterStudio v2.0 · 中模网格导出桥（给 Godot 插件角色工坊的 3D 预览用）。

把 character.build_character() 的分件参数化网格（绑定姿态）合并导出为单个 JSON：
    build/mesh3d/<role>.json
结构（schema=1）：
    id / name / title / schema / generator / defaultPose / triCount / vertexCount / height
    bounds {min:[x,y,z], max:[x,y,z]}
    materials [{name, color:"#rrggbb"}]
    buckets [{material, color:"#rrggbb", positions:[...], normals:[...], indices:[...]}]
Godot 侧 `role_mesh_bridge.gd` 读取本 JSON，逐 bucket 组装 ArrayMesh（每材质一个 Surface）。
不引入新依赖，不改原有烘焙产物（assets/art/npc3d/** 只读）。
"""
import io
import json
import os

import numpy as np

from . import character, mesh as M

SCHEMA = 1
GENERATOR = "rig_gen.py export-mesh (CharacterStudio v2.0)"
DEFAULT_DETAIL = 1.95
# 表情件里默认闭嘴：不导出张口的嘴球，其余表情件按常态保留
SKIP_KEYS = ("mouthOpen",)
# 导出材质表（与 modules/parts3d/materials.json 的渲染名对应）
MATERIAL_ORDER = ["cloth", "silk", "skin", "hair", "wood", "metal", "jade", "paper", "straw", "ink", "ghost"]


def _hex(col):
    c = np.clip(np.asarray(col, np.float32).reshape(3), 0.0, 1.0)
    return "#%02x%02x%02x" % (int(round(float(c[0]) * 255)), int(round(float(c[1]) * 255)), int(round(float(c[2]) * 255)))


def _bucket_key(mat, col):
    return (mat, _hex(col))


def _rounded3(v):
    return tuple(round(float(x), 5) for x in v)


def export_role_mesh(role, out_path, detail=DEFAULT_DETAIL):
    """把一个角色卡导出为静态中模网格 JSON；返回摘要 dict。"""
    M.DETAIL = detail
    lib = character.load_lib()
    built = character.build_character(role, lib, detail=detail)
    groups = built["groups"]
    pivots = built["pivots"]

    buckets = {}
    order = []
    for gname, items in groups.items():
        pivot = np.asarray(pivots.get(gname, np.zeros(3)), np.float32)
        for it in items:
            key_name = str(it.get("key", ""))
            if key_name in SKIP_KEYS:
                continue
            geom = it["geom"]
            v = (np.asarray(geom["v"], np.float32) + pivot).astype(np.float64)
            n = np.asarray(geom["n"], np.float32)
            tris = np.asarray(geom["t"], np.int32)
            mats = geom.get("mats") or [geom.get("mat", "cloth")]
            tmat = geom.get("tmat")
            tcol = geom.get("tcol")
            if tcol is None:
                tcol = np.repeat(np.asarray(geom.get("col", (0.7, 0.7, 0.7)), np.float32)[None, :], len(tris), axis=0)
            if len(tris) == 0:
                continue
            for ti in range(len(tris)):
                mi = int(tmat[ti]) if tmat is not None else 0
                mi = max(0, min(mi, len(mats) - 1))
                mat = str(mats[mi]) if isinstance(mats, (list, tuple)) else str(mats)
                col = tcol[ti]
                bkey = _bucket_key(mat, col)
                b = buckets.get(bkey)
                if b is None:
                    b = {"positions": [], "normals": [], "indices": [], "index": {}, "material": mat, "color": _hex(col), "tris": 0}
                    buckets[bkey] = b
                    order.append(bkey)
                a, bb, c = int(tris[ti][0]), int(tris[ti][1]), int(tris[ti][2])
                # 去掉退化三角形
                if a == bb or bb == c or a == c:
                    continue
                for vi in (a, bb, c):
                    pk = _rounded3(v[vi])
                    nk = _rounded3(n[vi])
                    vk = (pk, nk)
                    idx = b["index"].get(vk)
                    if idx is None:
                        idx = len(b["positions"]) // 3
                        b["index"][vk] = idx
                        b["positions"].extend(pk)
                        b["normals"].extend(nk)
                    b["indices"].append(idx)
                b["tris"] += 1

    # 按材质表顺序稳定输出 bucket
    def _mat_rank(mat):
        return MATERIAL_ORDER.index(mat) if mat in MATERIAL_ORDER else len(MATERIAL_ORDER)

    ordered = sorted(order, key=lambda k: (_mat_rank(k[0]), k[1]))
    out_buckets = []
    materials = []
    seen_mats = set()
    all_pos = []
    tri_total = 0
    vert_total = 0
    for k in ordered:
        b = buckets[k]
        if b["tris"] == 0:
            continue
        pos = b["positions"]
        nrm = b["normals"]
        idx = b["indices"]
        out_buckets.append({"material": b["material"], "color": b["color"], "positions": pos, "normals": nrm, "indices": idx})
        if b["material"] not in seen_mats:
            seen_mats.add(b["material"])
            materials.append({"name": b["material"], "color": b["color"]})
        all_pos.extend(pos)
        tri_total += b["tris"]
        vert_total += len(pos) // 3
    if not out_buckets:
        raise RuntimeError(f"角色 {role.get('id')} 没有可导出的三角面")
    arr = np.asarray(all_pos, np.float64).reshape(-1, 3)
    mn = [round(float(x), 4) for x in arr.min(axis=0)]
    mx = [round(float(x), 4) for x in arr.max(axis=0)]
    payload = {
        "schema": SCHEMA,
        "schemaVersion": SCHEMA,
        "generatedBy": GENERATOR,
        "generator": GENERATOR,
        "id": str(role.get("id", "")),
        "name": str(role.get("name", "")),
        "title": str(role.get("title", "")),
        "outfit": str(role.get("outfit", "")),
        "hat": str(role.get("hat", "")),
        "prop": str(role.get("prop", "")),
        "palette": str(role.get("palette", "")),
        "defaultPose": "idle",
        "detail": float(detail),
        "triCount": int(tri_total),
        "vertexCount": int(vert_total),
        "height": round(float(mx[1] - mn[1]), 4),
        "bounds": {"min": mn, "max": mx},
        "materials": materials,
        "buckets": out_buckets,
    }
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    with io.open(out_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(payload, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    return {
        "id": payload["id"], "name": payload["name"], "path": out_path,
        "triCount": payload["triCount"], "vertexCount": payload["vertexCount"],
        "materials": len(materials), "buckets": len(out_buckets), "height": payload["height"],
        "bytes": os.path.getsize(out_path),
    }