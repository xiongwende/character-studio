# -*- coding: utf-8 -*-
"""CharacterStudio v1.0 · 造像工坊主流程：角色卡 → 中模网格 → 软光栅成图 → manifest / 图集 / 头像 / 头像方图。

产物（默认写到 assets/art/npc3d/<role>/）：
    down.png / up.png / left.png / right.png   四向精灵表：20 动作纵排 × 最大 6 帧横排，单格 192×288
    portrait_neutral|smile|shock|worry.png      四表情半身像 768×960
    avatar.png                                  名录头像方图 192×192
    preview.png                                 四向并排预览条（给工坊面板 / 图库看）
    manifest.json                               清单（三角面数、动作帧表、各文件 sha256）
"""
import io, json, os, hashlib, time
import numpy as np
from . import VERSION, character, renderer, poses

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# 兼容两种布局：主工程 tools/character-studio，打包后 rig-gen/（内含 roles / parts3d）
_cands = [os.path.join(ROOT, "tools", "character-studio"), os.path.join(ROOT, "rig-gen"), ROOT]
STUDIO = next((p for p in _cands if os.path.isdir(os.path.join(p, "roles"))), _cands[0])
ROLES_DIR = os.path.join(STUDIO, "roles")
OUT_ROOT = os.path.join(ROOT, "assets", "art", "npc3d")
SCHEMA = 3

# 与 2D 模板同 id、同帧数、同 fps 的 20 动作（横排最多 6 帧）
ACTIONS = [
    ("idle", 2, 6, True, "core"), ("walk", 6, 8, True, "core"), ("attack", 2, 10, False, "core"),
    ("cast", 3, 8, False, "core"), ("hit", 2, 12, False, "core"), ("down", 2, 6, False, "core"),
    ("getup", 3, 6, False, "core"), ("sit", 2, 4, True, "core"), ("bow", 3, 6, False, "core"),
    ("use", 3, 6, False, "life"), ("hoe", 3, 6, False, "life"), ("water", 3, 6, False, "life"),
    ("fish", 4, 4, True, "life"), ("carry", 2, 4, True, "life"), ("read", 2, 4, True, "life"),
    ("nightwatch", 3, 4, True, "life"), ("shock", 2, 8, False, "emotion"), ("angry", 2, 6, False, "emotion"),
    ("laugh", 2, 6, True, "emotion"), ("wave", 3, 8, False, "emotion"),
]
CELL_W, CELL_H = 192, 288
ANCHOR = (96, 270)
SPRITE_CAM = {"scale": 122.0, "cx": 96.0, "cy": 270.0}
PORTRAIT_W, PORTRAIT_H, PORTRAIT_SSAA = 768, 960, 2
# 立绘 / 方图采样系数（相对精灵档 6.2）：3.2 / 3.0 —— 多进程并行烘焙内存可控（单进程峰值约 4–5 GB）
PORTRAIT_CAM = {"scale": 1180.0, "cx": 384.0, "cy": 2223.0, "mkey": "p",
                "density": 6.0 * (1180.0 * PORTRAIT_SSAA) ** 2 / 2.6}
AVATAR_SIZE, AVATAR_SSAA = 192, 2
AVATAR_CAM = {"scale": 470.0, "cx": 96.0, "cy": 96.0 + 1.56 * 470.0, "mkey": "a",
              "density": 5.0 * (470.0 * AVATAR_SSAA) ** 2 / 2.6}
PAPER_BG = (0.925, 0.898, 0.842)

# 随机生成器的元素池（全部国风设定：志怪 · 市井 · 仙气 / 诡气）
SURNAMES = ["陈", "周", "柳", "何", "苏", "罗", "雷", "顾", "孙", "王", "李", "赵", "沈", "陆", "阿", "青"]
GIVEN = ["禾", "生", "娘", "叔", "姑", "翁", "青", "岚", "砚", "舟", "灯", "月", "霜", "竹", "安", "平", "山", "水", "云", "鹤"]
IDENTITIES = [
    {"id": "villager", "title": "镇民", "outfits": ["short_robe", "long_robe", "tea"], "hats": ["topknot", "cloth_cap", "bun", "kerchief"], "props": ["basket", "", "lantern", "book"], "builds": ["slim", "std", "stout"]},
    {"id": "farmer", "title": "农人", "outfits": ["farming"], "hats": ["straw", "felt_cap", "topknot"], "props": ["hoe", "basket", "carry"], "builds": ["std", "stout"]},
    {"id": "tea", "title": "茶人", "outfits": ["tea"], "hats": ["kerchief", "bun", "felt_cap"], "props": ["basket", "lantern", "fan"], "builds": ["slim", "std"]},
    {"id": "paper", "title": "纸扎匠", "outfits": ["paper"], "hats": ["felt_cap", "cloth_cap"], "props": ["brush", "lantern", "basket"], "builds": ["slim", "std"]},
    {"id": "boat", "title": "船工", "outfits": ["boat", "straw_rain"], "hats": ["straw", "felt_cap"], "props": ["rod", "lantern", "staff"], "builds": ["std", "stout"]},
    {"id": "scholar", "title": "先生", "outfits": ["scholar"], "hats": ["cloth_cap", "topknot"], "props": ["book", "brush", "fan"], "builds": ["slim", "std"]},
    {"id": "escort", "title": "镖师", "outfits": ["short_robe"], "hats": ["topknot", "straw", "felt_cap"], "props": ["blade", "staff"], "builds": ["std", "stout"]},
    {"id": "watch", "title": "更夫", "outfits": ["short_robe", "straw_rain"], "hats": ["felt_cap", "straw"], "props": ["gong", "lantern"], "builds": ["std"]},
    {"id": "opera", "title": "伶人", "outfits": ["opera"], "hats": ["opera_crown"], "props": ["fan", "gong"], "builds": ["slim"]},
    {"id": "shop", "title": "掌柜", "outfits": ["shop"], "hats": ["felt_cap", "cloth_cap"], "props": ["abacus", "book"], "builds": ["std", "stout"]},
    {"id": "official", "title": "里正", "outfits": ["official"], "hats": ["official_cap"], "props": ["book", "brush"], "builds": ["std"]},
    {"id": "artisan", "title": "匠人", "outfits": ["short_robe", "embroidery"], "hats": ["bun", "kerchief", "topknot"], "props": ["hammer", "basket", "brush"], "builds": ["slim", "std"]},
]
PALETTE_KEYS = ["qinghe", "ouhe", "zhuqing", "dianlan", "zheshi", "yuebai", "daishui", "zhusha", "xinghuang", "songhua", "yanzi", "moyu"]


def list_roles():
    out = []
    for fn in sorted(os.listdir(ROLES_DIR)):
        if fn.endswith(".json"):
            out.append(json.load(io.open(os.path.join(ROLES_DIR, fn), encoding="utf-8")))
    return out


def load_role(rid):
    p = os.path.join(ROLES_DIR, rid + ".json")
    if not os.path.exists(p):
        raise KeyError(f"没有角色卡 {rid}")
    return json.load(io.open(p, encoding="utf-8"))


def random_role(seed):
    """随机造人：同一 seed 永远得到同一张角色卡（可复现 / 可批量）。"""
    rng = np.random.default_rng(int(seed) * 7919 + 20261219)
    ident = IDENTITIES[int(rng.integers(0, len(IDENTITIES)))]
    ghost = bool(rng.random() < 0.08)
    age = str(rng.choice(["young", "mid", "mid", "old"]))
    build = str(rng.choice(ident["builds"]))
    outfits = ident["outfits"]
    if ghost:
        outfits = ["long_robe", "scholar", "paper", "opera"]
    outfit = str(rng.choice(outfits))
    hats = ident["hats"] if not ghost else ["bun", "topknot", "none"]
    hat = str(rng.choice(hats))
    if hat == "none":
        hat = "bun"
    props = [p for p in ident["props"] if p != "carry"]
    if ghost:
        props = ["lantern", "fan", ""]
    prop = str(rng.choice(props))
    if ghost:
        pal = str(rng.choice(["moyu", "daishui", "yanzi"]))
    else:
        pal = str(rng.choice(PALETTE_KEYS))
    name = str(rng.choice(SURNAMES)) + str(rng.choice(GIVEN))
    rid = f"gen_{int(seed):04d}"
    return {"id": rid, "name": name, "title": ("煞气·" if ghost else "") + ident["title"], "identity": ident["id"],
            "age": age, "build": build, "outfit": outfit, "hat": hat, "prop": prop, "palette": pal,
            "ghost": ghost, "seed": int(seed), "template": "human_std3d"}


def validate_role(role, lib):
    errs = []
    for k in ("id", "name", "palette", "outfit", "hat", "prop", "age", "build"):
        if k not in role:
            errs.append(f"角色卡缺字段 {k}")
    if not errs:
        if role["palette"] not in lib["palettes"]["palettes"]:
            errs.append(f"色板不存在 {role['palette']}")
        if role["outfit"] not in lib["outfits"]["outfits"]:
            errs.append(f"服制不存在 {role['outfit']}")
        if role["hat"] not in lib["outfits"]["hats"]:
            errs.append(f"冠帽不存在 {role['hat']}")
        if role["prop"] not in lib["outfits"]["props"]:
            errs.append(f"手持物不存在 {role['prop']}")
        if role["age"] not in ("young", "mid", "old"):
            errs.append(f"年龄档无效 {role['age']}")
        if role["build"] not in ("slim", "std", "stout"):
            errs.append(f"体型无效 {role['build']}")
    return errs


def _sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def _role_seed(role):
    if "seed" in role:
        return int(role["seed"])
    return renderer._hash_seed(role["id"]) % 100000


def render_portrait(built, cache, lib, idx, seed, bg=PAPER_BG, w=PORTRAIT_W, h=PORTRAIT_H, ssaa=PORTRAIT_SSAA, cam=None):
    return renderer.render(built, cam or PORTRAIT_CAM, lib, poses.portrait_pose(idx), w, h, ssaa=ssaa, seed=seed,
                           cache=cache, bg=bg, sprite_shadow=False, ssao=False, shadow_strength=0.34, rim_scale=1.05, grain=0.010)


def bake_full(role, lib, out_dir, log=None):
    """整卡烘焙：四向精灵表 + 四表情头像 + 头像方图 + 预览条 + manifest。"""
    t0 = time.time()
    seed = _role_seed(role)
    built = character.build_character(role, lib)
    cache = renderer.SurfelCache(built, lib, seed=seed)
    os.makedirs(out_dir, exist_ok=True)
    files = {}
    max_frames = max(a[1] for a in ACTIONS)
    sheet_w, sheet_h = max_frames * CELL_W, len(ACTIONS) * CELL_H
    dirs = {}
    prop = role.get("prop", "")
    for d in ("down", "up", "left", "right"):
        sheet = np.zeros((sheet_h, sheet_w, 4), np.float32)
        for row, (aid, frames, fps, loop, kind) in enumerate(ACTIONS):
            for f in range(frames):
                img = renderer.render(built, SPRITE_CAM, lib, poses.pose_for(aid, f, frames, d, prop), CELL_W, CELL_H,
                                      ssaa=3, seed=seed, cache=cache)
                y0 = row * CELL_H; x0 = f * CELL_W
                sheet[y0:y0 + CELL_H, x0:x0 + CELL_W] = img
        fn = f"{d}.png"
        p = os.path.join(out_dir, fn)
        renderer.save_png(p, sheet)
        dirs[d] = {"file": fn, "w": sheet_w, "h": sheet_h}
        files[fn] = _sha(p)
    # 预览条：四向待机并排 768×288（复用精灵缓存，随后释放，给立绘让内存）
    strip = np.zeros((CELL_H, CELL_W * 4, 4), np.float32)
    for k, d in enumerate(("down", "right", "up", "left")):
        img = renderer.render(built, SPRITE_CAM, lib, poses.pose_for("idle", 0, 2, d, prop), CELL_W, CELL_H, ssaa=3, seed=seed, cache=cache)
        strip[:, k * CELL_W:(k + 1) * CELL_W] = img
    del cache
    cache = renderer.SurfelCache(built, lib, seed=seed)
    # 头像 4 表情
    portraits = []
    for i, (expr, label) in enumerate(poses.EXPRESSIONS):
        fn = f"portrait_{expr}.png"
        p = os.path.join(out_dir, fn)
        img = render_portrait(built, cache, lib, i, seed)
        renderer.save_png(p, img)
        portraits.append({"expr": expr, "label": label, "file": fn, "w": PORTRAIT_W, "h": PORTRAIT_H, "ssaa": PORTRAIT_SSAA})
        files[fn] = _sha(p)
    # 头像方图 192×192
    av = renderer.render(built, AVATAR_CAM, lib, poses.portrait_pose(0), AVATAR_SIZE, AVATAR_SIZE, ssaa=AVATAR_SSAA, seed=seed,
                         cache=cache, bg=PAPER_BG, sprite_shadow=False, ssao=False, shadow_strength=0.34, rim_scale=1.05, grain=0.008)
    p = os.path.join(out_dir, "avatar.png"); renderer.save_png(p, av); files["avatar.png"] = _sha(p)
    p = os.path.join(out_dir, "preview.png"); renderer.save_png(p, strip); files["preview.png"] = _sha(p)

    manifest = {
        "schema": SCHEMA, "generator": f"character-studio-3d v{VERSION}", "role": role["id"], "name": role["name"],
        "title": role.get("title", ""), "identity": role.get("identity", ""), "seed": seed,
        "look": {"palette": role["palette"], "outfit": role["outfit"], "hat": role["hat"], "prop": prop, "age": role["age"], "build": role["build"], "ghost": bool(role.get("ghost", False))},
        "triCount": built["tris"], "polys": "中模 3–10 万三角面", "renderer": "numpy 软光栅 · 色阶/阴影贴图+PCSS/SSAO/双层墨线/3×SSAA(精灵)·2×SSAA(立绘·方图)",
        "sprites": {"cell": [CELL_W, CELL_H], "anchor": list(ANCHOR), "ssaa": 3, "dirs": dirs,
                    "actions": {a[0]: {"row": r, "frames": a[1], "fps": a[2], "loop": a[3], "kind": a[4]} for r, a in enumerate(ACTIONS)}},
        "portraits": portraits, "avatar": {"file": "avatar.png", "w": AVATAR_SIZE, "h": AVATAR_SIZE, "ssaa": AVATAR_SSAA},
        "preview": {"file": "preview.png", "w": CELL_W * 4, "h": CELL_H},
        "files": files,
    }
    mp = os.path.join(out_dir, "manifest.json")
    with io.open(mp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2, sort_keys=True); f.write("\n")
    if log:
        log(f"[{role['id']}] tris={built['tris']} {time.time() - t0:.1f}s")
    return manifest


def bake_fast(role, lib, out_dir):
    """快速造像（批量 50 人 / 预览用）：只出 192×288 立绘一帧 + 192×192 头像 + 行数据。"""
    seed = _role_seed(role)
    built = character.build_character(role, lib)
    cache = renderer.SurfelCache(built, lib, seed=seed)
    os.makedirs(out_dir, exist_ok=True)
    img = renderer.render(built, SPRITE_CAM, lib, poses.pose_for("idle", 0, 2, "down", role.get("prop", "")), CELL_W, CELL_H,
                          ssaa=3, seed=seed, cache=cache)
    sp = os.path.join(out_dir, f"{role['id']}_sprite.png"); renderer.save_png(sp, img)
    del cache
    cache = renderer.SurfelCache(built, lib, seed=seed)  # 精灵与头像密度不同：分缓存、先放掉精灵那份省内存
    av = renderer.render(built, AVATAR_CAM, lib, poses.portrait_pose(0), AVATAR_SIZE, AVATAR_SIZE, ssaa=AVATAR_SSAA, seed=seed,
                         cache=cache, bg=PAPER_BG, sprite_shadow=False, ssao=False, shadow_strength=0.34, rim_scale=1.05, grain=0.008)
    ap = os.path.join(out_dir, f"{role['id']}_avatar.png"); renderer.save_png(ap, av)
    return {"id": role["id"], "name": role["name"], "title": role.get("title", ""), "seed": seed, "look": {k: role.get(k) for k in ("palette", "outfit", "hat", "prop", "age", "build", "ghost")},
            "triCount": built["tris"], "sprite": os.path.basename(sp), "avatar": os.path.basename(ap),
            "spriteSha": _sha(sp), "avatarSha": _sha(ap)}


def build_contact_sheet(avatar_paths, out_path, cols=10, cell=192, bg=(0.925, 0.898, 0.842), gap=10):
    """把若干头像方图拼成一张总览海报（批量 50 人 / NPC 图库用）。"""
    n = len(avatar_paths); rows = (n + cols - 1) // cols
    W = cols * cell + (cols + 1) * gap; H = rows * cell + (rows + 1) * gap
    sheet = np.ones((H, W, 4), np.float32); sheet[..., :3] = np.asarray(bg, np.float32)
    for i, p in enumerate(avatar_paths):
        img = renderer.load_png(p)
        r, c = divmod(i, cols)
        y0 = gap + r * (cell + gap); x0 = gap + c * (cell + gap)
        sheet[y0:y0 + cell, x0:x0 + cell, :3] = img[..., :3]
        sheet[y0:y0 + cell, x0:x0 + cell, 3] = 1.0
    renderer.save_png(out_path, sheet)
    return out_path


def gallery_sheet(items, out_path, bg=(0.925, 0.898, 0.842)):
    """工坊图库：上排 8 张头像方图（可混入煞气变体），下排 4 张 768×960 头像缩样 + 1 条四向立绘预览。"""
    from . import renderer as R
    W = 1920; H = 1080
    canvas = np.ones((H, W, 4), np.float32); canvas[..., :3] = np.asarray(bg, np.float32)
    x = 24
    for it in items.get("avatars", [])[:8]:
        img = R.load_png(it); canvas[40:40 + 192, x:x + 192, :3] = img[..., :3]; x += 192 + 16
    x = 24
    for it in items.get("portraits", [])[:3]:
        img = R.load_png(it); sm = img.reshape(480, 2, 384, 2, 4).mean(axis=(1, 3))
        canvas[270:270 + 480, x:x + 384, :3] = sm[..., :3]; x += 384 + 16
    strip = R.load_png(items["strip"]) if items.get("strip") else None
    if strip is not None:
        sm = strip.reshape(288, 1, 768, 1, 4)[..., :3]
        # 缩到 640×240 放右下
        small = R.load_png(items["strip"])[::1, ::1]
        canvas[290:290 + 288, 1200:1200 + 768, :3] = np.where(small[..., 3:4] > 0.01, small[..., :3], canvas[290:290 + 288, 1200:1200 + 768, :3])
    R.save_png(out_path, canvas)
    return out_path