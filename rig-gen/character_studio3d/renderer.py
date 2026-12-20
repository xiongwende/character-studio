# -*- coding: utf-8 -*-
"""自研 numpy 软光栅渲染内核 · 质量优先（PPR = Painterly Pencil-like Renderer）。

流程（全 CPU / 无 GPU / 无第三方渲染库）：
  1) 中模网格按面积自适应采样成 surfel（世界空间，确定性随机）
  2) 每帧按姿态变换 → 正交相机（带 7° 俯视）→ 像素 G-buffer（深度 / 法线 / 反照率 / 材质 / 分件）
  3) 光照：三阶色阶（暖光冷影）+ 皮肤次表面过渡 + 高光 + 轮廓光
  4) 阴影贴图（沿主光取最近遮挡体）+ 双尺度 PCF/PCSS 软化
  5) 屏幕空间接触遮蔽（SSAO 近似，压暗领口 / 袖底 / 袍褶）
  6) 双层墨线：外轮廓（剪影 + 深度的 8 邻域）+ 内结构线（法线 / 分件边界）
  7) 辉光 → 3×SSAA 降采样 → 宣纸颗粒 / 暖色调色
"""
import zlib, struct
import numpy as np
from .math3d import normalize, rot_x, rot_y, rot_z
from . import VERSION

MAT_NAMES = ["cloth", "silk", "skin", "hair", "wood", "metal", "jade", "paper", "straw", "ink", "ghost"]


def _mat_table(lib):
    ms = lib["materials"]["materials"]
    tab = np.zeros((len(MAT_NAMES), 5), np.float32)
    for i, n in enumerate(MAT_NAMES):
        m = ms[n]; tab[i] = (m["spec"], m["shiny"], m["rim"], m["wrap"], m["sss"])
    return tab


def _hash_seed(*parts):
    h = 2166136261
    for p in parts:
        for c in str(p).encode("utf-8"):
            h = ((h ^ c) * 16777619) & 0xFFFFFFFF
    return h


class SurfelCache:
    """按 (图元, 采样密度) 缓存 surfel：同一角色多帧多向共享同一套采样点，只有位姿不同。"""

    def __init__(self, built, lib, seed=1):
        self.built = built
        self.mat_tab = _mat_table(lib)
        self.seed = seed
        self.cache = {}

    def _sample(self, geom, density, tag, mat_name):
        t = geom["t"]; v = geom["v"]; vn = geom["n"]
        p0 = v[t[:, 0]]; p1 = v[t[:, 1]]; p2 = v[t[:, 2]]
        area = 0.5 * np.linalg.norm(np.cross(p1 - p0, p2 - p0), axis=1).astype(np.float64)
        total = float(area.sum())
        n = max(24, int(round(total * density)))
        rng = np.random.default_rng(_hash_seed(self.seed, tag, mat_name, int(density)))
        cdf = np.cumsum(area); cdf /= cdf[-1]
        ti = np.searchsorted(cdf, rng.random(n), side="right"); ti = np.clip(ti, 0, len(t) - 1)
        u = rng.random(n); w = rng.random(n); fold = (u + w) > 1.0
        u[fold] = 1.0 - u[fold]; w[fold] = 1.0 - w[fold]; k = 1.0 - u - w
        P = (p0[ti] * k[:, None] + p1[ti] * u[:, None] + p2[ti] * w[:, None]).astype(np.float32)
        i0, i1, i2 = t[ti, 0], t[ti, 1], t[ti, 2]
        N = (vn[i0] * k[:, None] + vn[i1] * u[:, None] + vn[i2] * w[:, None]).astype(np.float32)
        N = normalize(N)
        # 逐三角面的材质 / 颜色（merge 后的多色件按面取色）
        if "tcol" in geom:
            col = geom["tcol"][ti].astype(np.float32)
            lut = np.array([MAT_NAMES.index(m) if m in MAT_NAMES else 0 for m in geom["mats"]], np.int16)
            mats = lut[geom["tmat"][ti]]
        else:
            col = np.asarray(geom["col"], np.float32)[None, :].repeat(n, 0)
            mid = MAT_NAMES.index(mat_name) if mat_name in MAT_NAMES else 0
            mats = np.full(n, mid, np.int16)
        return P, N, col, mats

    def get(self, groups, density, mkey=""):
        """返回 [(group, key, P, N, col, mats, matname)]（带缓存）。"""
        ck = (int(density), mkey)
        if ck in self.cache:
            return self.cache[ck]
        items = []
        for gname, items_ in groups.items():
            for it in items_:
                geom = it["geom"]; mat = "cloth"
                # _make 里 mat 名存在 col 之外——mesh 图元的 mat 字段
                mat = geom.get("mat", "cloth")
                P, N, col, mats = self._sample(geom, density, f"{gname}.{it['key']}.{mat}", mat)
                gp = np.int16(list(groups.keys()).index(gname))
                items.append((gname, it["key"], P, N, col, mats, gp, mat))
        self.cache[ck] = items
        return items


def _compose(parent, local):
    """parent/local = (R, t)，返回 parent ∘ local（4×4 语义：先 local 后 parent）。"""
    Rp, tp = parent; Rl, tl = local
    return (Rp @ Rl, Rp @ tl + tp)


def _rot_about(pivot_local, R, extra_t=(0, 0, 0)):
    """绕部件局部原点旋转（图元已相对 pivot 存储）：local = R, R@extra_t。"""
    return (R, R @ np.asarray(extra_t, np.float64))


def _expr_transforms(groups, expr):
    """表情：返回 {key: (scale(3), translate(3), rot_z deg)} 作用在特征自身中心。"""
    E = {
        "neutral": {},
        "smile": {"eyeL": ((1.08, 0.42, 1), (0, 0, 0), 0), "eyeR": ((1.08, 0.42, 1), (0, 0, 0), 0),
                  "browL": ((1, 1, 1), (0, 0.010, 0), 6), "browR": ((1, 1, 1), (0, 0.010, 0), -6),
                  "mouth": ((1.35, 0.9, 1), (0, 0.004, 0), 0), "mouthOpen": ((1.25, 1.7, 1), (0, -0.004, 0), 0)},
        "shock": {"eyeL": ((1.25, 1.55, 1), (0, 0, 0), 0), "eyeR": ((1.25, 1.55, 1), (0, 0, 0), 0),
                  "browL": ((1, 1, 1), (0, 0.018, 0), -10), "browR": ((1, 1, 1), (0, 0.018, 0), 10),
                  "mouth": ((0.55, 0.7, 1), (0, 0.002, 0), 0), "mouthOpen": ((1.05, 2.3, 1), (0, -0.006, 0), 0)},
        "worry": {"eyeL": ((0.95, 0.8, 1), (0, 0, 0), 0), "eyeR": ((0.95, 0.8, 1), (0, 0, 0), 0),
                  "browL": ((1, 1, 1), (0, 0.004, 0), 16), "browR": ((1, 1, 1), (0, 0.004, 0), -16),
                  "mouth": ((0.8, 0.9, 1), (0, 0.002, 0), 0), "mouthOpen": ((0.01, 0.01, 0.01), (0, 0, 0), 0)},
    }[expr]
    centers = {}
    for gname in ("head",):
        for it in groups.get(gname, []):
            k = it["key"]
            if k in ("eyeL", "eyeR", "browL", "browR", "mouth", "mouthOpen"):
                centers[k] = it["geom"]["v"].mean(0)
    return E, centers


DEFAULT_EXPR = {"neutral": {}, }


def render(built, cam, lib, pose, w, h, ssaa=3, expr=None, seed=1, sprite_shadow=True,
           cache=None, rim_scale=1.0, bg=None, ghost=None, shadow_strength=0.62, grain=0.014,
           outline=True, ssao=True, glow=True, fov_pitch=7.0, debug=None):
    """渲染一帧，返回 float32 RGBA (h, w, 4)，sRGB / 0..1。expr=None 时取 pose["expr"]（表情随动作 / 立绘索引）。"""
    if expr is None:
        expr = pose.get("expr", "neutral")
    W, H = w * ssaa, h * ssaa
    groups = built["groups"]; pivots = built["pivots"]
    cache = cache or SurfelCache(built, lib, seed)
    ghost = built.get("ghost", False) if ghost is None else ghost
    scale = cam["scale"] * ssaa
    cx = cam["cx"] * ssaa; cy = cam["cy"] * ssaa
    if isinstance(cam.get("cy"), float) or True:
        pass

    # ── 1. 姿态合成 ──────────────────────────────────────────
    rootR0 = rot_y(pose.get("yaw", 0.0))
    rootT0 = np.asarray(pose.get("root_t", (0, 0, 0)), np.float64)
    rootR1 = rot_z(pose.get("root_rz", 0.0)) @ rootR0
    rootT1 = rootT0 + np.asarray(pose.get("root_d", (0, 0, 0)), np.float64)
    root = (rootR1, rootT1)
    gpose = pose.get("groups", {})
    torso_l = _rot_about(pivots["torso"], rot_y(gpose.get("torso", {}).get("ry", 0.0)) @ rot_x(gpose.get("torso", {}).get("rx", 0.0)) @ rot_z(gpose.get("torso", {}).get("rz", 0.0)),
                         gpose.get("torso", {}).get("t", (0, 0, 0)))
    torso_w = _compose(root, (torso_l[0], torso_l[1] + rootR1 @ pivots["torso"]))
    # 由于图元坐标已相对 pivot 存储：世界 = pivot + R_parent∘R_local·(p_rel) + ...
    def part_world(m):
        R = m[0]; t = m[1]
        return R, t

    def local_of(name):
        d = gpose.get(name, {})
        return (rot_y(d.get("ry", 0.0)) @ rot_x(d.get("rx", 0.0)) @ rot_z(d.get("rz", 0.0)), np.asarray(d.get("t", (0, 0, 0)), np.float64))

    # 各件世界矩阵：(R, t) 满足 世界点 = R @ p_rel + t
    # torso: p_world = root(R) @ (pivot_t + torsoR @ p_rel + tt) + root_t
    Rt, tt = root
    Rtor, torT = local_of("torso")
    Mtor = (Rt @ Rtor, Rt @ (pivots["torso"] + torT) + tt)
    Msk = (Rt @ Rtor @ local_of("skirt")[0], Rt @ (pivots["torso"] + torT) + tt)
    RlegL, _ = local_of("legL"); RlegR, _ = local_of("legR")
    MlegL = (Rt @ RlegL, Rt @ pivots["legL"] + tt)
    MlegR = (Rt @ RlegR, Rt @ pivots["legR"] + tt)
    RarmL, armLt = local_of("armL"); RarmR, armRt = local_of("armR")
    MarmL = (Mtor[0] @ RarmL, Mtor[0] @ ((pivots["armL"] - pivots["torso"]) + armLt) + Mtor[1])
    MarmR = (Mtor[0] @ RarmR, Mtor[0] @ ((pivots["armR"] - pivots["torso"]) + armRt) + Mtor[1])
    Rhd, hdt = local_of("head")
    Mhd = (Mtor[0] @ Rhd, Mtor[0] @ ((pivots["head"] - pivots["torso"]) + hdt) + Mtor[1])
    Mheld = MarmR
    WM = {"legL": MlegL, "legR": MlegR, "torso": Mtor, "skirt": Msk, "armL": MarmL, "armR": MarmR, "head": Mhd, "held": Mheld}

    # ── 2. surfel 采样 & 变换 ────────────────────────────────
    density = float(cam.get("density", 0.0))
    if density <= 0:
        density = 6.2 * (scale ** 2) / 2.6  # 每世界单位² 的采样数（正面覆盖 ≈ 2.4 点/像素，背向判空后扩散回填即可无针孔）
    items = cache.get(groups, density, cam.get("mkey", ""))
    hide = set(pose.get("hide", ()) or ())
    expr_map, centers = _expr_transforms(groups, expr)
    pitchM = rot_x(fov_pitch)
    Ps, Ns, Cs, Ms, Gs, IDs = [], [], [], [], [], []
    for gi, (gname, key, P, N, col, mats, gp, matname) in enumerate(items):
        if gname in hide:  # 横倒 / 挥臂时收起的部件（例如掉落的手持物）
            continue
        # 表情变换（特征自身中心，作用于相对坐标）
        if key in expr_map:
            c = centers.get(key)
            if c is not None and c.size:
                sc, tr, rz = expr_map[key]
                sc = np.asarray(sc, np.float32)
                p_abs = P + c  # P 是相对 pivot 的坐标
                p_abs = (p_abs - c) * sc + c + np.asarray(tr, np.float32) * 0 + 0
                # 平移量为世界单位、沿 -head pivot 的局部 y/z：直接加到相对坐标
                p_abs = p_abs + np.asarray(tr, np.float32)
                P2 = p_abs - c
                N2 = normalize(N / np.maximum(sc, 1e-3))
                if rz:
                    r = rot_z(rz).astype(np.float32)
                    P2 = P2 @ r.T; N2 = N2 @ r.T
                P, N = P2, N2
        R, t = WM[gname]
        Rf = R.astype(np.float32); tf = t.astype(np.float32)
        Pw = P @ Rf.T + tf
        Nw = N @ Rf.T
        # 相机俯视（与世界光照无关，仅投影用）
        Pc = Pw @ pitchM.astype(np.float32).T
        Ps.append(Pc); Ns.append(Nw); Cs.append(col); Ms.append(mats)
        Gs.append(np.full(len(Pc), gp, np.int16)); IDs.append(np.full(len(Pc), gi, np.int16))
    P = np.concatenate(Ps); Nw = np.concatenate(Ns); col = np.concatenate(Cs); mt = np.concatenate(Ms)
    gp = np.concatenate(Gs)
    # 法线转到相机空间
    Nc = Nw @ pitchM.astype(np.float32).T

    sx = cx + P[:, 0] * scale; sy = cy - P[:, 1] * scale; pz = P[:, 2]
    ix = np.floor(sx).astype(np.int32); iy = np.floor(sy).astype(np.int32)
    valid = (ix >= 0) & (ix < W) & (iy >= 0) & (iy < H)
    ix, iy, pz, Nc, col, mt, gp = ix[valid], iy[valid], pz[valid], Nc[valid], col[valid], mt[valid], gp[valid]
    if pz.size == 0:  # 整帧越界（防御）：给透明底
        out = np.zeros((h, w, 4), np.float32)
        if bg is not None:
            out[..., :3] = np.asarray(bg, np.float32); out[..., 3] = 1.0
        return out
    idx = iy * W + ix
    nPix = W * H
    # 快速 Z 选择：把 (像素, 量化深度) 压成 int64 键，np.maximum.at 取每像素最深；再在小候选集里定 winner
    zr = np.maximum(float(pz.max() - pz.min()), 1e-6)
    qz = (np.clip((pz - pz.min()) / zr, 0, 1) * 8190.0 + 1.0).astype(np.int64)
    key = idx.astype(np.int64) * 8192 + qz
    kbuf = np.full(nPix, -1, np.int64)
    np.maximum.at(kbuf, idx, key)
    win = np.flatnonzero(key == kbuf[idx])
    if debug == "sel":
        np.savez(cam["dump"], idx=idx[win], pz=pz[win], Nc=Nc[win], W=W, H=H)
        return np.zeros((1, 1, 4), np.float32)
    _, firstw = np.unique(idx[win], return_index=True)
    chosen = win[firstw]
    gidx = idx[chosen]
    mask = np.zeros(nPix, bool); mask[gidx] = True
    gz = np.zeros(nPix, np.float32); gz[gidx] = pz[chosen]
    gN = np.zeros((nPix, 3), np.float32); gN[gidx] = Nc[chosen]
    gC = np.zeros((nPix, 3), np.float32); gC[gidx] = col[chosen]
    gM = np.zeros(nPix, np.int16); gM[gidx] = mt[chosen]
    gP = np.zeros(nPix, np.int16); gP[gidx] = gp[chosen]

    # ── 2.5 G-buffer 针孔补全：内部小孔用最深邻点回填（避免稀疏采样 → 墨线噪点）──
    def _sh(a, dy, dx):
        return np.roll(np.roll(a, dy, 0), dx, 1)
    gm = mask.reshape(H, W)
    gzf = gz.reshape(H, W); gNf = gN.reshape(H, W, 3); gCf = gC.reshape(H, W, 3)
    gMf = gM.reshape(H, W); gPf = gP.reshape(H, W)
    NB8 = ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1))
    # 稀疏采样时正面表面的针孔会“透出”背面（法线反向）→ 先把背向像素判空，再用正面邻点向内扩散回填
    gm = gm & (gNf[..., 2] > -0.02)
    NB4 = ((0, 1), (0, -1), (1, 0), (-1, 0))
    for _ in range(3):
        cnt = np.zeros((H, W), np.int8)
        for dy, dx in NB8:
            cnt += _sh(gm, dy, dx)
        hole = (~gm) & (cnt >= 2)
        if not hole.any():
            break
        best = np.full((H, W), -1e9, np.float32); bdy = np.zeros((H, W), np.int8); bdx = np.zeros((H, W), np.int8)
        for dy, dx in NB4:
            nm = _sh(gm, dy, dx); ng = _sh(gzf, dy, dx)
            take = nm & (ng > best)
            best = np.where(take, ng, best); bdy[take] = dy; bdx[take] = dx
        gm = gm | hole
        for dy, dx in NB4:
            sel = hole & (bdy == dy) & (bdx == dx)
            if not sel.any():
                continue
            gzf[sel] = _sh(gzf, dy, dx)[sel]; gNf[sel] = _sh(gNf, dy, dx)[sel]; gCf[sel] = _sh(gCf, dy, dx)[sel]
            gMf[sel] = _sh(gMf, dy, dx)[sel]; gPf[sel] = _sh(gPf, dy, dx)[sel]
    mask = gm.reshape(-1)
    gz = gzf.reshape(-1); gN = gNf.reshape(-1, 3); gC = gCf.reshape(-1, 3)
    gM = gMf.reshape(-1); gP = gPf.reshape(-1)
    # 相机空间像素坐标（用于重建位置 / 阴影贴图）
    px = (np.arange(nPix, dtype=np.float32) % W)
    py = (np.arange(nPix, dtype=np.float32) // W)
    wx = (px - cx) / scale; wy = (cy - py) / scale
    wz = gz
    val = np.flatnonzero(mask)
    vN = gN[val]; vC = gC[val]; vM = gM[val]; vP = gP[val]
    vW = np.stack([wx[val], wy[val], wz[val]], 1)
    mtp = cache.mat_tab[vM]  # spec, shiny, rim, wrap, sss
    wrap = mtp[:, 3]

    # ── 3. 光照 ─────────────────────────────────────────────
    L1 = normalize(np.array([-0.42, 0.72, 0.55], np.float32))
    L2 = normalize(np.array([0.62, 0.18, 0.42], np.float32))   # 冷色轮廓光（仙气）
    V = np.array([0, 0, 1], np.float32)
    ndl_raw = vN @ L1
    ndl = np.clip((ndl_raw + wrap) / (1.0 + wrap), 0.0, 1.0)
    # 三阶色阶 + 软过渡
    def sstep(a, b, x):
        t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
    band = 0.36 * sstep(0.20, 0.30, ndl) + 0.42 * sstep(0.52, 0.64, ndl) + 0.22 * ndl
    if shadow_strength > 0:
        # 阴影贴图：沿主光取最近遮挡体（最大深度），双尺度 PCF/PCSS 软化
        SM = 384
        U = normalize(np.cross(L1, np.array([0, 1, 0], np.float32))); Vv = np.cross(L1, U)
        lu = vW @ U; lv = vW @ Vv; ll = vW @ L1
        umin, umax = float(lu.min()) - 0.05, float(lu.max()) + 0.05
        vmin, vmax = float(lv.min()) - 0.05, float(lv.max()) + 0.05
        ui = np.clip(((lu - umin) / (umax - umin) * (SM - 1)).astype(np.int32), 0, SM - 1)
        vi = np.clip(((lv - vmin) / (vmax - vmin) * (SM - 1)).astype(np.int32), 0, SM - 1)
        smap = np.full(SM * SM, -1e9, np.float32)
        np.maximum.at(smap, vi * SM + ui, ll)
        smap = smap.reshape(SM, SM)
        # 空洞填充（取邻域最大）
        for _ in range(2):
            smap = np.maximum.reduce([smap, np.roll(smap, 1, 0), np.roll(smap, -1, 0), np.roll(smap, 1, 1), np.roll(smap, -1, 1)])
        def blur(a, r):
            k = r
            out = a.copy()
            for d in range(1, k + 1):
                out += np.roll(a, d, 0) + np.roll(a, -d, 0) + np.roll(a, d, 1) + np.roll(a, -d, 1)
            return out / (1 + 4 * k)
        # 多轮均值滤波软化 + 加大偏移，压掉阴影贴图的块状噪点
        s_hard = smap
        s_soft = smap
        for _ in range(4):
            s_hard = blur(s_hard, 1)
        for _ in range(3):
            s_soft = blur(s_soft, 2)
        occ_soft = s_soft[vi, ui]; occ_hard = s_hard[vi, ui]
        bias = 0.050
        lit = (occ_hard - ll < bias).astype(np.float32) * 0.35 + (occ_soft - ll < bias * 1.8).astype(np.float32) * 0.65
        lit = np.where(ndl_raw > -0.05, lit, 1.0)
        lightmul = 1.0 - shadow_strength * (1.0 - lit)
    else:
        lightmul = np.ones(len(val), np.float32)

    # SSAO 近似：与邻域深度比较，凹处压暗环境光
    ao = np.ones(len(val), np.float32)
    if ssao:
        gzf = np.where(mask, gz, 0.0).reshape(H, W)
        mf = mask.reshape(H, W).astype(np.float32)
        acc = np.zeros_like(gzf); cnt = np.zeros_like(gzf)
        for d in (3, 6, 12, 22):
            for ax, sh in ((0, d), (0, -d), (1, d), (1, -d)):
                r = np.roll(gzf, sh, ax); rm = np.roll(mf, sh, ax)
                acc += r * rm; cnt += rm
        mean = acc / np.maximum(cnt, 1.0)
        occ = np.clip((mean - gz.reshape(H, W)) * 6.5, 0.0, 1.0) * (cnt > 2)
        ao_grid = 1.0 - 0.45 * occ
        ao = ao_grid.ravel()[val]

    amb_col = np.array([0.50, 0.56, 0.68], np.float32) * 0.40
    sun_col = np.array([1.05, 0.99, 0.90], np.float32) * 0.76
    shadow_tint = np.array([0.40, 0.46, 0.62], np.float32)  # 冷影（石青）
    litmix = np.clip(band * lightmul, 0, 1)
    col_lin = vC
    ambient = col_lin * (amb_col * 0.60 + shadow_tint * 0.46) * (0.50 + 0.50 * ao)[:, None]
    direct = col_lin * sun_col[None, :] * (litmix * (0.55 + 0.45 * ao))[:, None]
    rgb = ambient + direct
    # 皮肤次表面：明暗交界偏暖红
    sss = mtp[:, 4]
    trans = np.clip(1.0 - np.abs(ndl - 0.5) * 2.4, 0, 1) * sss
    rgb += col_lin * np.array([0.55, 0.18, 0.10], np.float32)[None, :] * trans[:, None] * 0.55
    # 高光
    Hh = normalize(L1 + V)
    ndh = np.clip(vN @ Hh, 0, 1)
    spec = (ndh ** mtp[:, 1]) * mtp[:, 0] * litmix * 1.4
    rgb += sun_col[None, :] * spec[:, None]
    # 轮廓光（冷青 / 暖金按法线左右分色——仙气）
    rimraw = 1.0 - np.clip(vN @ V, 0, 1)
    rim = (rimraw ** 2.6) * mtp[:, 2] * rim_scale * (0.55 + 0.45 * np.clip(vN @ L2, 0, 1) + 0.35 * np.clip(-vN @ L1, 0, 1))
    rim_col = np.where(ghost, np.array([0.45, 0.86, 0.95], np.float32), np.array([0.62, 0.80, 0.94], np.float32))
    rgb += rim_col[None, :] * (rim * 0.42)[:, None]
    if ghost:
        rgb = rgb * np.array([0.82, 0.95, 1.02], np.float32)

    # 写回整幅
    rgb_grid = np.zeros((nPix, 3), np.float32); rgb_grid[val] = rgb
    alpha_grid = mask.astype(np.float32)

    # ── 4. 墨线（在 SSAA 网格上）────────────────────────────
    if outline:
        om = mask.reshape(H, W); rgb3 = rgb_grid.reshape(H, W, 3); gz3 = gz.reshape(H, W)
        gN3 = gN.reshape(H, W, 3); gP3 = gP.reshape(H, W)
        def shift(a, dy, dx):
            return np.roll(np.roll(a, dy, 0), dx, 1)
        # 剪影线（外轮廓，落在物体最外 1px）
        sil = np.zeros_like(om)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            sil |= om & ~shift(om, dy, dx)
        # 深度不连续线
        dmax = np.zeros((H, W), np.float32)
        ndiff = np.zeros((H, W), bool); pdiff = np.zeros((H, W), bool)
        for dy, dx in ((0, 1), (1, 0), (1, 1), (1, -1)):
            both = om & shift(om, dy, dx)
            dmax = np.maximum(dmax, np.abs(gz3 - shift(gz3, dy, dx)) * both)
            nd = np.sum(gN3 * shift(gN3, dy, dx), -1)
            ndiff |= both & (nd < 0.02)  # 只保留“近乎翻转”的硬折线；柔和法线过渡交给色阶，避免头像出现网点噪点
            pdiff |= both & (gP3 != shift(gP3, dy, dx)) & (np.abs(gz3 - shift(gz3, dy, dx)) > 0.12) & (nd < 0.55)
        deep = np.zeros_like(om)  # 内折线关闭：采样深度在多层衣料交界处的微落差会放大成网点，只保留干净的双层轮廓墨线
        # 双层墨线：第一层=物体最外 1px 的剪影墨线（sil）；第二层=向外扩 1px 的外轮廓描边（halo），
        # 3×SSAA 降采样后约为 2/3 px 的国画笔线 + 1/3 px 的淡外晕。
        ndiff[:] = False
        inner = np.zeros_like(om)
        deep_core = np.zeros_like(om)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            deep_core |= shift(deep, dy, dx)
        inner = (deep | (deep_core & om & ~sil)) & ~sil
        if debug is not None and outline:
            if debug == "ndiff":
                return (ndiff | pdiff).astype(np.float32)[..., None].repeat(3, -1)
            if debug == "deep":
                return deep.astype(np.float32)[..., None].repeat(3, -1)
            if debug == "sil":
                return sil.astype(np.float32)[..., None].repeat(3, -1)
            if debug == "normal":
                return np.clip((gN3.reshape(H, W, 3) * 0.5 + 0.5) * om[..., None], 0, 1)
            if debug == "depth":
                d = np.where(om, (gz3 - gz3[om].min()) / max(1e-4, gz3[om].max() - gz3[om].min()), 0)
                return d.astype(np.float32)[..., None].repeat(3, -1)
            if debug == "ao":
                return ao.reshape(H, W)[..., None].repeat(3, -1) if ao.ndim == 1 else ao
        # 外轮廓加粗（向外扩 1px）
        halo = np.zeros_like(om)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            halo |= shift(sil, dy, dx)
        outer = sil | (halo & ~om)
        ink_col = np.where(ghost, np.array([0.10, 0.24, 0.30], np.float32), np.array([0.105, 0.090, 0.098], np.float32))
        ink_col = ink_col[None, None, :]
        # 内线：用原色压暗的墨（不是死黑）
        inner_c = rgb3 * 0.30 + ink_col * 0.70
        w_in = inner.astype(np.float32)[..., None] * 0.72
        rgb3 = np.where(inner[..., None], rgb3 * (1 - w_in) + inner_c * w_in, rgb3)
        w_out = outer.astype(np.float32)[..., None] * 0.94
        rgb3 = np.where(outer[..., None], rgb3 * (1 - w_out) + ink_col * w_out, rgb3)
        alpha_grid = (om | outer).astype(np.float32).ravel()
        rgb_grid = rgb3.reshape(-1, 3)

    # ── 5. 辉光 + 调色 + 3×SSAA 降采样 ──────────────────────
    rgba = np.zeros((H, W, 4), np.float32)
    rgba[..., :3] = rgb_grid.reshape(H, W, 3) * alpha_grid.reshape(H, W, 1)
    rgba[..., 3] = alpha_grid.reshape(H, W)
    if glow:
        lum = rgb_grid.reshape(H, W, 3).max(-1)
        hi = np.clip((lum - 0.86) * 5.0, 0, 1)[..., None] * rgba[..., :3]
        g1 = hi.copy()
        for _ in range(2):
            g1 = (g1 + np.roll(g1, 1, 0) + np.roll(g1, -1, 0) + np.roll(g1, 1, 1) + np.roll(g1, -1, 1)) / 5.0
        rgba[..., :3] += g1 * 0.55
    # 宣纸背景 / 透明底
    if bg is not None:
        bgc = np.asarray(bg, np.float32)
        a = rgba[..., 3:4]
        paper = np.ones((H, W, 3), np.float32) * bgc[None, None, :]
        yy = (np.linspace(-1, 1, H, dtype=np.float32))[:, None]
        paper *= (1.0 - 0.045 * (yy * yy))[..., None] if yy.ndim == 2 else (1.0 - 0.045 * (yy * yy))
        rgba[..., :3] = rgba[..., :3] + paper * (1.0 - a)
        rgba[..., 3] = 1.0
    # 3×SSAA：预乘 alpha 做块平均
    if ssaa > 1:
        b = rgba.reshape(h, ssaa, w, ssaa, 4).mean(axis=(1, 3))
    else:
        b = rgba
    a = b[..., 3:4]
    rgb = b[..., :3] / np.maximum(a, 1e-4)
    rgb = np.clip(rgb, 0, 1)
    # 暖纸调色 + 颗粒（仅对实体区域加轻微颗粒）
    rgb = rgb * np.array([1.0, 0.985, 0.955], np.float32) + np.array([0.012, 0.008, 0.0], np.float32) * a
    if grain > 0:
        yy, xx = np.mgrid[0:h, 0:w].astype(np.uint64)
        M32 = np.uint64(0xFFFFFFFF)
        hsh = (xx * np.uint64(374761393) + yy * np.uint64(668265263) + np.uint64((seed * 144665) & 0xFFFFFFFF)) & M32
        hsh = ((hsh ^ (hsh >> np.uint64(13))) * np.uint64(1274126177)) & M32
        n = ((hsh & np.uint64(0xFFFF)).astype(np.float32) / 65535.0 - 0.5) * 2.0 * grain
        rgb = rgb + (n * a[..., 0])[..., None]
    out = np.zeros((h, w, 4), np.float32)
    out[..., :3] = np.clip(rgb, 0, 1)
    out[..., 3] = np.clip(b[..., 3], 0, 1)
    if sprite_shadow and bg is None:
        out = _add_contact_shadow(out, cam, ghost)
    return out


def _add_contact_shadow(img, cam, ghost=False):
    """精灵帧脚下的接地影（贴地椭圆，乘在透明底上）。"""
    h, w, _ = img.shape
    fx = cam["cx"]; fy = cam["cy"] - 0.012 * cam["scale"]
    rx = cam.get("shadow_rx", 0.24) * cam["scale"]; ry = max(2.0, rx * 0.26)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = ((xx - fx) / rx) ** 2 + ((yy - fy) / ry) ** 2
    sh = np.clip(1.0 - d, 0, 1) ** 0.8 * (0.34 if not ghost else 0.22)
    col = np.array([0.12, 0.11, 0.13], np.float32)
    a = img[..., 3:4]
    bg_a = sh[..., None] * (1.0 - a)
    img[..., :3] = (img[..., :3] * a + col[None, None, :] * bg_a) / np.maximum(a + bg_a, 1e-4)
    img[..., 3:4] = a + bg_a
    return img


def load_png(path):
    """读回本内核写出的 8bit RGBA PNG（filter 0），返回 float32 (h,w,4)。"""
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    pos = 8; idat = b""; w = h = 0
    while pos < len(data):
        ln = struct.unpack(">I", data[pos:pos + 4])[0]; tag = data[pos + 4:pos + 8]; chunk = data[pos + 8:pos + 8 + ln]; pos += 12 + ln
        if tag == b"IHDR":
            w, h, bd, ct = struct.unpack(">IIBB", chunk[:10]); assert bd == 8 and ct == 6, "仅支持 8bit RGBA"
        elif tag == b"IDAT":
            idat += chunk
    raw = zlib.decompress(idat); stride = w * 4
    out = np.zeros((h, w, 4), np.uint8)
    for y in range(h):
        row = raw[y * (stride + 1):(y + 1) * (stride + 1)]; assert row[0] == 0
        out[y] = np.frombuffer(row[1:], np.uint8).reshape(w, 4)
    return out.astype(np.float32) / 255.0


def save_png(path, rgba):
    """float RGBA(0..1) → 8bit PNG（自带编码器，无 Pillow 依赖）。"""
    a = np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8)
    h, w, _ = a.shape
    raw = b"".join(b"\x00" + a[y].tobytes() for y in range(h))
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    open(path, "wb").write(png)