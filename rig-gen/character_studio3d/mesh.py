# -*- coding: utf-8 -*-
"""中模参数化网格：椭球 / 放样 / 管 / 环 / 盒 / 片。所有图元输出相同结构：
    {"v": (N,3) float32, "n": (N,3) float32, "t": (M,3) int32, "mat": str, "col": (3,) float32}
坐标单位：身高 ≈ 1.72。三角面数由分段数决定，合计落在 3–10 万中模档。
"""
import numpy as np
from .math3d import normalize

DETAIL = 1.0  # 中模细分倍率（character.build_character 按 detail 设定；1.0 为 2D 版基础段数）


def _d(n):
    return max(3, int(round(n * DETAIL)))


def _grid_tris(rows, cols, flip=False):
    """rows×cols 顶点格的四边形 → 三角形索引。"""
    i = np.arange(rows - 1)[:, None]
    j = np.arange(cols - 1)[None, :]
    a = (i * cols + j).ravel()
    b = a + 1
    c = a + cols
    d = c + 1
    if flip:
        t = np.concatenate([np.stack([a, c, b], 1), np.stack([b, c, d], 1)], 0)
    else:
        t = np.concatenate([np.stack([a, b, c], 1), np.stack([b, d, c], 1)], 0)
    return t.astype(np.int32)


def _make(v, n, t, mat, col):
    t = np.asarray(t, np.int32).reshape(-1, 3)
    col = np.asarray(col, np.float32).reshape(3)
    m = len(t)
    return {"v": np.asarray(v, np.float32).reshape(-1, 3), "n": normalize(np.asarray(n, np.float32).reshape(-1, 3)),
            "t": t, "mat": mat, "col": col,
            "mats": [mat], "tmat": np.zeros(m, np.int16), "tcol": np.repeat(col[None, :], m, axis=0)}


def ellipsoid(c, r, mat, col, seg_u=24, seg_v=16):
    """经纬椭球。c=(x,y,z)，r=(rx,ry,rz)。"""
    seg_u, seg_v = _d(seg_u), _d(seg_v)
    c = np.asarray(c, np.float64); r = np.asarray(r, np.float64)
    u = np.linspace(0, 2 * np.pi, seg_u + 1); v = np.linspace(0, np.pi, seg_v + 1)
    uu, vv = np.meshgrid(u, v)  # (seg_v+1, seg_u+1)
    x = np.sin(vv) * np.cos(uu); y = np.cos(vv); z = np.sin(vv) * np.sin(uu)
    p = np.stack([x * r[0], y * r[1], z * r[2]], -1) + c
    nrm = np.stack([x / r[0], y / r[1], z / r[2]], -1)
    return _make(p, nrm, _grid_tris(seg_v + 1, seg_u + 1), mat, col)


def loft(rings, mat, col, segs=24, cap_top=True, cap_bottom=True, pleat=0.0, pleat_n=8, twist=0.0):
    """水平椭圆环放样。rings: [(y, rx, rz, cx, cz)] 自下而上。pleat>0 时按角度起褶（袍摆/裙）。"""
    segs = _d(segs)
    th = np.linspace(0, 2 * np.pi, segs + 1)
    vs, ns = [], []
    for k, (y, rx, rz, cx, cz) in enumerate(rings):
        ph = twist * k
        wob = 1.0 + pleat * np.cos(pleat_n * th + ph) if pleat > 0 else 1.0
        x = cx + rx * wob * np.cos(th); z = cz + rz * wob * np.sin(th)
        vs.append(np.stack([x, np.full_like(th, y), z], -1))
    p = np.concatenate(vs, 0)
    nrm = _numeric_normals(p, len(rings), segs + 1)
    tris = _grid_tris(len(rings), segs + 1, flip=True)
    parts = [p]; alln = [nrm]; allt = [tris]; off = len(p)
    if cap_bottom and rings[0][1] > 1e-5:
        y, rx, rz, cx, cz = rings[0]
        ring = np.stack([cx + rx * np.cos(th), np.full_like(th, y), cz + rz * np.sin(th)], -1)
        center = np.array([[cx, y - 0.004, cz]]); cv = np.concatenate([ring, center], 0)
        cn = np.tile([0, -1, 0], (len(cv), 1)); ct = np.array([[i, len(th), i + 1] for i in range(segs)], np.int32) + off
        parts.append(cv); alln.append(cn); allt.append(ct); off += len(cv)
    if cap_top and rings[-1][1] > 1e-5:
        y, rx, rz, cx, cz = rings[-1]
        ring = np.stack([cx + rx * np.cos(th), np.full_like(th, y), cz + rz * np.sin(th)], -1)
        center = np.array([[cx, y + 0.004, cz]]); cv = np.concatenate([ring, center], 0)
        cn = np.tile([0, 1, 0], (len(cv), 1)); ct = np.array([[i + 1, len(th), i] for i in range(segs)], np.int32) + off
        parts.append(cv); alln.append(cn); allt.append(ct); off += len(cv)
    return _make(np.concatenate(parts, 0), np.concatenate(alln, 0), np.concatenate(allt, 0), mat, col)


def _numeric_normals(p, rows, cols):
    """规则网格顶点法线（中心差分，闭合环首尾相接）。"""
    g = p.reshape(rows, cols, 3)
    du = np.roll(g, -1, axis=1) - np.roll(g, 1, axis=1)
    dv = np.zeros_like(g)
    dv[1:-1] = g[2:] - g[:-2]
    dv[0] = g[1] - g[0]; dv[-1] = g[-1] - g[-2]
    n = np.cross(dv, du)
    # 朝外：对环心取径向
    ctr = g.mean(axis=1, keepdims=True)
    radial = g - ctr; radial[..., 1] = 0
    sign = np.sign(np.sum(n * radial, -1, keepdims=True)); sign[sign == 0] = 1
    return normalize(n * sign).reshape(-1, 3)


def tube(points, radii, mat, col, segs=12, cap=True):
    """沿折线的圆管（发束 / 手指 / 杖 / 穗 / 带）。points: (K,3)，radii: 标量或 (K,)。"""
    segs = _d(segs)
    pts = np.asarray(points, np.float64); k = len(pts)
    rad = np.full(k, radii, np.float64) if np.ndim(radii) == 0 else np.asarray(radii, np.float64)
    tan = np.zeros_like(pts)
    tan[1:-1] = pts[2:] - pts[:-2]; tan[0] = pts[1] - pts[0]; tan[-1] = pts[-1] - pts[-2]
    tan = normalize(tan)
    ref = np.array([0.0, 0.0, 1.0])
    if abs(tan[0] @ ref) > 0.9:
        ref = np.array([1.0, 0.0, 0.0])
    a = normalize(np.cross(tan[0], ref)); b = np.cross(tan[0], a)
    th = np.linspace(0, 2 * np.pi, segs + 1)
    rings = []
    for i in range(k):
        if i > 0:
            # 平行输运（保持截面不扭）
            a = normalize(a - tan[i] * (a @ tan[i])); b = np.cross(tan[i], a)
        ring = pts[i][None, :] + rad[i] * (np.cos(th)[:, None] * a[None, :] + np.sin(th)[:, None] * b[None, :])
        rings.append(ring)
    p = np.concatenate(rings, 0)
    nrm = _numeric_normals(p, k, segs + 1)
    tris = _grid_tris(k, segs + 1)
    # 修正绕序：让法线朝外（与径向一致）
    ctr = np.repeat(pts, segs + 1, axis=0)
    if np.mean(np.sum(nrm * (p - ctr), -1)) < 0:
        tris = tris[:, [0, 2, 1]]
    parts = [p]; alln = [nrm]; allt = [tris]; off = len(p)
    if cap:
        for end, sgn in ((0, -1.0), (k - 1, 1.0)):
            c = pts[end][None, :] + tan[end][None, :] * 0.002 * sgn
            cv = np.concatenate([rings[end], c], 0)
            cn = np.tile(tan[end] * sgn, (segs + 1, 1)); cn = np.concatenate([cn, tan[end][None, :] * sgn], 0)
            ct = np.array([[i, segs, i + 1] for i in range(segs)], np.int32) + off
            if sgn < 0:
                ct = ct[:, [0, 2, 1]]
            parts.append(cv); alln.append(cn); allt.append(ct); off += segs + 1
    return _make(np.concatenate(parts, 0), np.concatenate(alln, 0), np.concatenate(allt, 0), mat, col)


def torus(c, R, r, mat, col, seg_u=24, seg_v=10, axis="y"):
    """圆环（腰带圈 / 帽檐 / 手镯）。"""
    seg_u, seg_v = _d(seg_u), _d(seg_v)
    u = np.linspace(0, 2 * np.pi, seg_u + 1); v = np.linspace(0, 2 * np.pi, seg_v + 1)
    uu, vv = np.meshgrid(u, v)
    x = (R + r * np.cos(vv)) * np.cos(uu); y = r * np.sin(vv); z = (R + r * np.cos(vv)) * np.sin(uu)
    n = np.stack([np.cos(vv) * np.cos(uu), np.sin(vv), np.cos(vv) * np.sin(uu)], -1)
    p = np.stack([x, y, z], -1) + np.asarray(c, np.float64)
    if axis == "x":
        p = p[..., [1, 0, 2]]; n = n[..., [1, 0, 2]]
    elif axis == "z":
        p = p[..., [0, 2, 1]]; n = n[..., [0, 2, 1]]
    return _make(p, n, _grid_tris(seg_v + 1, seg_u + 1), mat, col)


def box(c, size, mat, col, rot=None):
    """长方盒子（书 / 木板 / 刀身 / 牌）。rot 为 3×3 旋转矩阵。"""
    sx, sy, sz = np.asarray(size, np.float64) / 2.0
    v = np.array([[-sx, -sy, -sz], [sx, -sy, -sz], [sx, sy, -sz], [-sx, sy, -sz],
                  [-sx, -sy, sz], [sx, -sy, sz], [sx, sy, sz], [-sx, sy, sz]], np.float64)
    n = np.array([[0, 0, -1], [0, 0, -1], [0, 0, -1], [0, 0, -1], [0, 0, 1], [0, 0, 1], [0, 0, 1], [0, 0, 1]], np.float64)
    t = np.array([[0, 2, 1], [0, 3, 2], [4, 5, 6], [4, 6, 7], [0, 1, 5], [0, 5, 4], [2, 3, 7], [2, 7, 6],
                  [1, 2, 6], [1, 6, 5], [3, 0, 4], [3, 4, 7]], np.int32)
    if rot is not None:
        v = v @ np.asarray(rot, np.float64).T; n = n @ np.asarray(rot, np.float64).T
    v = v + np.asarray(c, np.float64)
    return _make(v, n, t, mat, col)


def merge(parts):
    """合并若干图元为一件：几何合并，材质 / 颜色按三角面保留（可混色，不丢色）。"""
    vs, ns, ts, tms, tcs, mats = [], [], [], [], [], []
    off = 0
    for p in parts:
        vs.append(p["v"]); ns.append(p["n"]); ts.append(p["t"] + off); off += len(p["v"])
        local = []
        for mi, name in enumerate(p["mats"]):
            if name not in mats:
                mats.append(name)
            local.append(mats.index(name))
        tms.append(np.asarray(local, np.int16)[p["tmat"]])
        tcs.append(p["tcol"])
    out = _make(np.concatenate(vs, 0), np.concatenate(ns, 0), np.concatenate(ts, 0), mats[0], parts[0]["col"])
    out["mats"] = mats
    out["tmat"] = np.concatenate(tms, 0)
    out["tcol"] = np.concatenate(tcs, 0)
    return out


def tri_count(part):
    return int(len(part["t"]))