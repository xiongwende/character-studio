# -*- coding: utf-8 -*-
"""M3-VI-0 CharacterStudio · 模板 + 烘焙器 + 校验。

用法（在工具根目录）：
    python rig_gen.py [角色id|all] [--check]
输出：
    build/rig/<角色>_<向>.png      精灵表（每向一张，20 动作纵排、帧横排）
    build/rig/<角色>.manifest.json 逐帧清单（Godot 运行时 / 插件读这个）
    build/rig/rig_report.txt       校验报告
同一输入重复跑，输出字节完全一致（无时间戳、字典按 key 排序）。
"""
import io, json, os, struct, sys, zlib, hashlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RIG_DIR = os.path.join(ROOT, "data", "rig")
OUT_DIR = os.path.join(ROOT, "build", "rig")
SCHEMA_VERSION = 2
CANVAS_W, CANVAS_H = 64, 96
ANCHOR_X, ANCHOR_Y = 32, 90

CORE = [
    ("idle", 2, 6, True, "core", False),
    ("walk", 6, 8, True, "core", False),
    ("attack", 2, 10, False, "core", False),
    ("cast", 3, 8, False, "core", False),
    ("hit", 2, 12, False, "core", False),
    ("down", 2, 6, False, "core", False),
    ("getup", 3, 6, False, "core", False),
    ("sit", 2, 4, True, "core", False),
    ("bow", 3, 6, False, "core", False),
]
LIFE = [
    ("use", 3, 6, False, "life", True),
    ("hoe", 3, 6, False, "life", True),
    ("water", 3, 6, False, "life", True),
    ("fish", 4, 4, True, "life", True),
    ("carry", 2, 4, True, "life", True),
    ("read", 2, 4, True, "life", True),
    ("nightwatch", 3, 4, True, "life", True),
]
EMO = [
    ("shock", 2, 8, False, "emotion", False),
    ("angry", 2, 6, False, "emotion", False),
    ("laugh", 2, 6, True, "emotion", False),
    ("wave", 3, 8, False, "emotion", False),
]
ALL_ACTIONS = CORE + LIFE + EMO

# 每个动作的部件运动：part -> [(dx,dy) per frame]，缺省全 0
def motion_for(action, frames):
    """按动作给一套可读的逐帧位移：走 / 锄 / 挥 / 受击各不同，帧数不足时循环取样。"""
    def cyc(values, n):
        return [values[i % len(values)] for i in range(n)]
    z = [(0, 0)] * frames
    if action == "idle":
        return {"torso": cyc([(0, 0), (0, -1)], frames), "head": cyc([(0, 0), (0, -1)], frames)}
    if action == "walk":
        return {
            "leg_l": cyc([(1, 0), (1, -1), (0, 0), (-1, 0), (-1, -1), (0, 0)], frames),
            "leg_r": cyc([(-1, 0), (-1, -1), (0, 0), (1, 0), (1, -1), (0, 0)], frames),
            "arm_l": cyc([(-1, 1), (-1, 0), (0, 0), (1, 1), (1, 0), (0, 0)], frames),
            "arm_r": cyc([(1, 1), (1, 0), (0, 0), (-1, 1), (-1, 0), (0, 0)], frames),
            "torso": cyc([(0, 0), (0, -1), (0, 0), (0, 0), (0, -1), (0, 0)], frames),
            "sash": cyc([(0, 0), (0, 0), (0, 1), (0, 0), (0, 0), (0, -1)], frames),
        }
    if action == "attack":
        return {"arm_r": cyc([(-2, -2), (4, 2)], frames), "torso": cyc([(0, 0), (1, 0)], frames)}
    if action == "cast":
        return {"arm_l": cyc([(0, -2), (1, -4), (0, -2)], frames), "arm_r": cyc([(0, -2), (-1, -4), (0, -2)], frames),
                "head": cyc([(0, -1), (0, -1), (0, 0)], frames)}
    if action == "hit":
        return {"torso": cyc([(0, 0), (-2, 1)], frames), "head": cyc([(0, 0), (-1, 1)], frames)}
    if action == "down":
        return {"torso": cyc([(0, 2), (0, 6)], frames), "head": cyc([(0, 3), (0, 9)], frames),
                "leg_l": cyc([(0, 1), (0, 3)], frames), "leg_r": cyc([(0, 1), (0, 3)], frames)}
    if action == "getup":
        return {"torso": cyc([(0, 6), (0, 2), (0, 0)], frames), "head": cyc([(0, 9), (0, 3), (0, 0)], frames)}
    if action == "sit":
        return {"torso": cyc([(0, 2), (0, 3)], frames), "leg_l": cyc([(0, 2), (3, 1)], frames),
                "leg_r": cyc([(0, 2), (-3, 1)], frames)}
    if action == "bow":
        return {"torso": cyc([(0, 0), (0, 2), (0, 0)], frames), "head": cyc([(0, 0), (0, 2), (0, 0)], frames)}
    if action == "hoe":
        return {"arm_r": cyc([(3, -2), (0, 3), (3, -2)], frames), "torso": cyc([(0, 0), (0, 1), (0, 0)], frames)}
    if action == "water":
        return {"arm_l": cyc([(2, -1), (3, 0), (2, -1)], frames), "torso": cyc([(0, 0), (0, 1), (0, 0)], frames)}
    if action == "fish":
        return {"arm_l": cyc([(2, -1), (2, 0), (2, -1), (2, 0)], frames), "torso": cyc([(0, 0), (0, 1), (0, 0), (0, 1)], frames)}
    if action == "carry":
        return {"arm_l": cyc([(-2, 1), (-2, 0)], frames), "arm_r": cyc([(2, 1), (2, 0)], frames)}
    if action == "read":
        return {"arm_l": cyc([(1, 0), (1, -1)], frames), "arm_r": cyc([(-1, 0), (-1, -1)], frames),
                "head": cyc([(0, 1), (0, 1)], frames)}
    if action == "nightwatch":
        return {"arm_r": cyc([(2, -2), (2, -2), (2, -1)], frames), "torso": cyc([(0, 0), (1, 0), (0, 0)], frames)}
    if action in ("shock", "angry", "laugh", "wave"):
        return {"head": cyc([(0, 0), (0, -1)], frames), "arm_l": cyc([(0, 0), (0, -2)], frames)}
    return {"torso": z, "head": z}


def build_template():
    actions = []
    for (aid, frames, fps, loop, kind, optional) in ALL_ACTIONS:
        actions.append({
            "id": aid, "name": aid, "kind": kind, "loop": loop, "fps": fps,
            "frames": frames, "optional": optional,
            "motion": motion_for(aid, frames),
        })
    return {
        "schemaVersion": SCHEMA_VERSION,
        "id": "human_std",
        "name": "标准人形",
        "canvas": {"w": CANVAS_W, "h": CANVAS_H},
        "anchor": {"x": ANCHOR_X, "y": ANCHOR_Y},
        "footRadius": 9,
        "parts": [
            {"id": "shadow", "z": 0, "palette": "shadow"},
            {"id": "leg_l", "z": 1, "palette": "trouser"},
            {"id": "leg_r", "z": 1, "palette": "trouser"},
            {"id": "torso", "z": 2, "palette": "robe"},
            {"id": "arm_l", "z": 3, "palette": "robe"},
            {"id": "arm_r", "z": 3, "palette": "robe"},
            {"id": "head", "z": 4, "palette": "skin"},
            {"id": "hair", "z": 5, "palette": "hair"},
            {"id": "sash", "z": 4, "palette": "accent"},
            {"id": "held", "z": 6, "palette": "accent", "slot": "hand_r"},
        ],
        "dirs": ["down", "up", "left", "right"],
        "mirror": {"left": "right"},
        "sockets": {
            "hand_r": {"x": 38, "y": 52}, "hand_l": {"x": 26, "y": 52},
            "head": {"x": 32, "y": 28}, "feet": {"x": 32, "y": 90}, "shadow": {"x": 32, "y": 90},
        },
        "actions": actions,
    }


AHE = {
    "id": "ahe", "template": "human_std", "name": "阿禾",
    "palette": {
        "shadow": "#2A2620", "robe": "#7C8B74", "robe_dark": "#5C6A56",
        "trouser": "#4A4E44", "skin": "#E8D3B4", "hair": "#2C2622",
        "accent": "#B0633C", "outline": "#1E1A16",
    },
    "hairStyle": "bun", "body": "std", "held": "",
}


def validate(tpl, role):
    errs = []
    if tpl.get("schemaVersion") != SCHEMA_VERSION:
        errs.append("schemaVersion 不符")
    if len(tpl.get("parts", [])) > 10:
        errs.append(f"部件超过 10：{len(tpl['parts'])}")
    ax, ay = tpl["anchor"]["x"], tpl["anchor"]["y"]
    if not (0 <= ax < tpl["canvas"]["w"] and 0 <= ay < tpl["canvas"]["h"]):
        errs.append("锚点越界")
    ids = [a["id"] for a in tpl.get("actions", [])]
    need = [a[0] for a in CORE]
    for n in need:
        if n not in ids:
            errs.append(f"缺必需动作 {n}")
    if len(ids) < 20:
        errs.append(f"动作不足 20：{len(ids)}")
    total = 0
    for a in tpl.get("actions", []):
        if a["frames"] < 2:
            errs.append(f"{a['id']} 帧数 < 2")
        if a["fps"] <= 0:
            errs.append(f"{a['id']} fps <= 0")
        total += a["frames"]
        for part, frames in a.get("motion", {}).items():
            if len(frames) != a["frames"]:
                errs.append(f"{a['id']}.{part} 关键帧 {len(frames)} 与 frames {a['frames']} 不一致")
    if total * len(tpl["dirs"]) < 200:
        errs.append(f"总帧数不足 200：{total * len(tpl['dirs'])}")
    if role.get("template") != tpl["id"]:
        errs.append("角色指向的模板不存在")
    for k in ("robe", "skin", "hair", "accent", "trouser", "shadow", "outline"):
        if k not in role.get("palette", {}):
            errs.append(f"角色配色缺 {k}")
    max_frames = max(a["frames"] for a in tpl["actions"])
    if max_frames * tpl["canvas"]["w"] > 2048 or len(tpl["actions"]) * tpl["canvas"]["h"] > 2048:
        errs.append("图集超过 2048 上限")
    return errs, total


class Png:
    """最小 RGBA PNG 编码器（无第三方依赖，输出可复现）。"""
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.buf = bytearray([0, 0, 0, 0]) * (w * h)

    def px(self, x, y, hexrgb, alpha=255):
        if not (0 <= x < self.w and 0 <= y < self.h) or alpha <= 0:
            return
        r = int(hexrgb[1:3], 16); g = int(hexrgb[3:5], 16); b = int(hexrgb[5:7], 16)
        i = (y * self.w + x) * 4
        if alpha >= 255:
            self.buf[i:i + 4] = bytes((r, g, b, 255))
        else:
            a = alpha / 255.0
            br, bg, bb, ba = self.buf[i:i + 4]
            na = a + ba / 255.0 * (1 - a)
            if na <= 0:
                return
            nr = (r * a + br * (ba / 255.0) * (1 - a)) / na
            ng = (g * a + bg * (ba / 255.0) * (1 - a)) / na
            nb = (b * a + bb * (ba / 255.0) * (1 - a)) / na
            self.buf[i:i + 4] = bytes((int(nr), int(ng), int(nb), int(na * 255)))

    def rect(self, x, y, w, h, hexrgb, alpha=255):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.px(xx, yy, hexrgb, alpha)

    def save(self, path):
        raw = b"".join(b"\x00" + bytes(self.buf[y * self.w * 4:(y + 1) * self.w * 4]) for y in range(self.h))
        def chunk(tag, data):
            c = struct.pack(">I", len(data)) + tag + data
            return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        png = b"\x89PNG\r\n\x1a\n"
        png += chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 6, 0, 0, 0))
        png += chunk(b"IDAT", zlib.compress(raw, 9))
        png += chunk(b"IEND", b"")
        with open(path, "wb") as f:
            f.write(png)


def draw_actor(img, ox, oy, role, direction, action, frame, motion):
    """在 (ox,oy) 起的一张 64×96 画布里画一帧。"""
    p = role["palette"]
    def mv(part, dx=0, dy=0):
        arr = motion.get(part) or []
        d = arr[frame % len(arr)] if arr else (0, 0)
        return d[0] + dx, d[1] + dy

    # 影子（贴地椭圆）
    sx, sy = mv("shadow")
    for yy in range(-2, 3):
        for xx in range(-9, 10):
            if (xx * xx) / 81.0 + (yy * yy) / 4.0 <= 1.0:
                img.px(ox + 32 + sx + xx, oy + 88 + sy + yy, p["shadow"], 90)

    # 腿（v0.2：袍摆盖住上腿，只露小腿与鞋）
    for part, base in (("leg_l", -5), ("leg_r", 5)):
        dx, dy = mv(part)
        img.rect(ox + 32 + base + dx - 3, oy + 64 + dy, 6, 24, p["trouser"])
        img.rect(ox + 32 + base + dx - 3, oy + 84 + dy, 6, 4, p["outline"])

    # 颈
    tx, ty = mv("torso")
    img.rect(ox + 30 + tx, oy + 37 + ty, 4, 5, p["skin"])

    # v0.2 袍摆（衣摆）：上窄下宽，前后 22px / 侧向 16px，随 sash 轻摆
    bx, by = mv("sash")
    hem_w = 22 if direction in ("down", "up") else 16
    hem_top = 16 if direction in ("down", "up") else 12
    img.rect(ox + 32 - hem_top // 2 + tx + bx, oy + 60 + ty, hem_top, 6, p["robe"])
    img.rect(ox + 32 - hem_w // 2 + tx + bx, oy + 66 + ty, hem_w, 12, p["robe"])
    img.rect(ox + 32 - hem_w // 2 + tx + bx, oy + 66 + ty, 4, 12, p["robe_dark"])
    img.rect(ox + 32 - hem_w // 2 + tx + bx, oy + 76 + ty, hem_w, 2, p["outline"], 90)

    # 躯干（袍）v0.2 加厚：前后 20px、侧向 16px
    body_w = 20 if direction in ("down", "up") else 16
    img.rect(ox + 32 - body_w // 2 + tx, oy + 40 + ty, body_w, 26, p["robe"])
    img.rect(ox + 32 - body_w // 2 + tx, oy + 40 + ty, 4, 26, p["robe_dark"])
    img.rect(ox + 32 - body_w // 2 + tx, oy + 64 + ty, body_w, 2, p["outline"], 70)
    # 前襟交领（正面才有）
    if direction == "down":
        img.rect(ox + 32 - 1 + tx, oy + 41 + ty, 2, 14, p["robe_dark"])
        img.rect(ox + 32 - 5 + tx, oy + 42 + ty, 5, 2, p["accent"], 200)
    # 腰带 v0.2：3px 宽带 + 垂穗
    img.rect(ox + 32 - body_w // 2 - 1 + tx, oy + 55 + ty, body_w + 2, 3, p["accent"])
    if direction != "up":
        img.rect(ox + 32 + 3 + tx, oy + 58 + ty, 2, 9, p["accent"], 230)

    # 衣摆飘带（方向感：左右向时往后飘）
    if direction == "left":
        img.rect(ox + 32 + 8 + bx, oy + 60 + by, 8, 13, p["accent"], 220)
    elif direction == "right":
        img.rect(ox + 32 - 16 + bx, oy + 60 + by, 8, 13, p["accent"], 220)
    else:
        img.rect(ox + 32 - 2 + bx, oy + 62 + by, 4, 13, p["accent"], 220)

    # 手臂 v0.2：7px 宽袖 + 宽袖口 + 手
    for part, base in (("arm_l", -11), ("arm_r", 11)):
        dx, dy = mv(part)
        img.rect(ox + 32 + base + dx - 3, oy + 41 + dy, 7, 12, p["robe_dark"])
        img.rect(ox + 32 + base + dx - 3, oy + 53 + dy, 6, 7, p["robe_dark"])
        img.rect(ox + 32 + base + dx - 3, oy + 57 + dy, 6, 3, p["accent"], 230)
        img.rect(ox + 31 + base + dx, oy + 60 + dy, 4, 4, p["skin"])

    # 头
    hx, hy = mv("head")
    img.rect(ox + 27 + hx, oy + 24 + hy, 10, 14, p["skin"])
    img.rect(ox + 29 + hx, oy + 37 + hy, 6, 1, p["outline"], 40)
    # 发（发髻 / 披发）
    img.rect(ox + 26 + hx, oy + 20 + hy, 12, 6, p["hair"])
    img.rect(ox + 26 + hx, oy + 20 + hy, 2, 10, p["hair"])
    img.rect(ox + 36 + hx, oy + 20 + hy, 2, 10, p["hair"])
    if role.get("hairStyle") == "bun":
        img.rect(ox + 30 + hx, oy + 15 + hy, 5, 5, p["hair"])
    else:
        img.rect(ox + 26 + hx, oy + 26 + hy, 2, 12, p["hair"])
        img.rect(ox + 36 + hx, oy + 26 + hy, 2, 12, p["hair"])

    # 朝向：背向不画眼；左右向只画一只；正面两只
    if direction != "up":
        if direction == "down":
            img.px(ox + 30 + hx, oy + 30 + hy, p["outline"]); img.px(ox + 34 + hx, oy + 30 + hy, p["outline"])
        elif direction == "right":
            img.px(ox + 34 + hx, oy + 30 + hy, p["outline"])
        else:
            img.px(ox + 29 + hx, oy + 30 + hy, p["outline"])

    # 手持物（有就画一根短杆，插入 hand_r 挂点）
    if role.get("held"):
        hx2, hy2 = mv("arm_r")
        img.rect(ox + 43 + hx2, oy + 40 + hy2, 2, 24, p["accent"])
        img.rect(ox + 41 + hx2, oy + 38 + hy2, 6, 3, p["outline"])


def bake(tpl, role, out_dir):
    actions = tpl["actions"]
    max_frames = max(a["frames"] for a in actions)
    sheet_w = max_frames * tpl["canvas"]["w"]
    sheet_h = len(actions) * tpl["canvas"]["h"]
    sheets, manifest_actions = {}, {}
    for direction in tpl["dirs"]:
        img = Png(sheet_w, sheet_h)
        for row, a in enumerate(actions):
            for f in range(a["frames"]):
                ox = f * tpl["canvas"]["w"]
                oy = row * tpl["canvas"]["h"]
                draw_actor(img, ox, oy, role, direction, a["id"], f, a.get("motion", {}))
        path = os.path.join(out_dir, f"{role['id']}_{direction}.png")
        img.save(path)
        sheets[direction] = {"file": os.path.basename(path), "w": sheet_w, "h": sheet_h}
    for row, a in enumerate(actions):
        manifest_actions[a["id"]] = {
            "row": row, "x": 0, "y": row * tpl["canvas"]["h"], "w": a["frames"] * tpl["canvas"]["w"],
            "h": tpl["canvas"]["h"], "frames": a["frames"], "fps": a["fps"], "loop": a["loop"],
            "kind": a["kind"], "optional": a["optional"], "widthPerFrame": tpl["canvas"]["w"],
        }
    manifest = {
        "schemaVersion": SCHEMA_VERSION,
        "template": tpl["id"],
        "role": role["id"],
        "name": role["name"],
        "canvas": tpl["canvas"],
        "anchor": tpl["anchor"],
        "footRadius": tpl["footRadius"],
        "sockets": tpl["sockets"],
        "dirs": tpl["dirs"],
        "sheets": sheets,
        "actions": manifest_actions,
    }
    mp = os.path.join(out_dir, f"{role['id']}.manifest.json")
    with io.open(mp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2, sort_keys=True)
        f.write("\n")
    return manifest


def _studio_worker(args):
    """子进程：烘焙一张完整角色卡（Windows spawn 需要顶层函数）。"""
    role_dict, out_root = args
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from character_studio3d import studio, character, renderer
    import time as _t
    lib = character.load_lib()
    t0 = _t.time()
    out = os.path.join(out_root, role_dict["id"])
    studio.bake_full(role_dict, lib, out)
    return f"{role_dict['id']}（{role_dict['name']}）tris={studio_load_tris(out)} {_t.time()-t0:.0f}s"


def studio_load_tris(out):
    try:
        import json as _j, io as _io
        return _j.load(_io.open(os.path.join(out, "manifest.json"), encoding="utf-8"))["triCount"]
    except Exception:
        return -1


def _studio_fast_worker(args):
    role_dict, out_dir = args
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from character_studio3d import studio, character
    lib = character.load_lib()
    return studio.bake_fast(role_dict, lib, out_dir)


def studio_cli(argv):
    """CharacterStudio v1.0 造像工坊命令行（中模 3D + 自研软光栅）。"""
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    cmd = argv[0]
    def opt(name, default=None):
        if name in argv:
            return argv[argv.index(name) + 1]
        return default
    if cmd == "check3d":
        from character_studio3d import studio, character
        lib = character.load_lib(); errs = []
        roles = studio.list_roles()
        for r in roles:
            errs.extend(f"{r.get('id')}: {e}" for e in studio.validate_role(r, lib))
        for n in ("materials", "palettes", "outfits"):
            if not os.path.exists(os.path.join(studio.STUDIO, "parts3d", n + ".json")):
                errs.append(f"缺部件库 parts3d/{n}.json")
        out_root = opt("--out") or studio.OUT_ROOT
        for r in roles:
            mp = os.path.join(out_root, r["id"], "manifest.json")
            if not os.path.exists(mp):
                errs.append(f"{r['id']}: 缺 manifest（先 render3d / npc all）")
            else:
                m = json.load(io.open(mp, encoding="utf-8"))
                if not (30000 <= m.get("triCount", 0) <= 120000):
                    errs.append(f"{r['id']}: 三角面 {m.get('triCount')} 不在中模 3–10 万档")
                for fn in ("down.png", "up.png", "left.png", "right.png", "avatar.png", "portrait_neutral.png"):
                    if not os.path.exists(os.path.join(out_root, r["id"], fn)):
                        errs.append(f"{r['id']}: 缺 {fn}")
        print(f"CharacterStudio v1.0 校验：角色卡 {len(roles)} 张 · " + ("通过" if not errs else "失败"))
        for e in errs:
            print("  - " + e)
        return 1 if errs else 0
    import multiprocessing as mp
    from character_studio3d import studio, character
    lib = character.load_lib()
    if cmd == "export-mesh":
        # v2.0：导出静态中模网格 JSON，供 Godot 角色工坊 3D 预览（ArrayMesh 桥）使用
        from character_studio3d import mesh_export
        want = (argv[1] if len(argv) > 1 and not argv[1].startswith("--") else "all")
        out_dir = opt("--out") or os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build", "mesh3d")
        all_roles = studio.list_roles()
        if want == "all":
            roles = [r for r in all_roles if r["id"] in ("ahe", "res_gu")]
        else:
            roles = [r for r in all_roles if r["id"] == want]
        if not roles:
            print(f"没有角色卡 {want}"); return 1
        for r in roles:
            out_path = os.path.join(out_dir, r["id"] + "_mesh.json")
            info = mesh_export.export_role_mesh(r, out_path)
            if os.path.basename(os.path.normpath(out_dir)) == "mesh3d":
                import shutil as _shutil
                sample_dir = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "addons", "character_studio", "stage", "samples", "mesh")
                os.makedirs(sample_dir, exist_ok=True)
                _shutil.copyfile(out_path, os.path.join(sample_dir, os.path.basename(out_path)))
            print(f"export-mesh {info['id']}（{info['name']}）tris={info['triCount']} verts={info['vertexCount']} "
                  f"materials={info['materials']} height={info['height']} size={info['bytes']//1024}KB → {out_path}")
        return 0
    if cmd == "render3d":
        want = (argv[1] if len(argv) > 1 and not argv[1].startswith("--") else "all")
        out_root = opt("--out") or studio.OUT_ROOT
        roles = studio.list_roles()
        if want != "all":
            roles = [r for r in roles if r["id"] == want]
            if not roles:
                print(f"没有角色卡 {want}"); return 1
        errs = [e for r in roles for e in studio.validate_role(r, lib)]
        if errs:
            print("\n".join(errs)); return 1
        if len(roles) == 1 or opt("--jobs"):
            for r in roles:
                print(_studio_worker((r, out_root)))
        else:
            n = min(len(roles), int(opt("--jobs", str(1))))
            with mp.Pool(n) as pool:
                for line in pool.imap_unordered(_studio_worker, [(r, out_root) for r in roles]):
                    print(line)
        return 0
    if cmd == "npc":
        which = argv[1] if len(argv) > 1 else "all"
        out_root = opt("--out") or studio.OUT_ROOT
        roles = [r for r in studio.list_roles() if r["id"] not in ("ahe", "gui_sample")]
        if which != "all":
            roles = [r for r in roles if r["id"] == which]
        n = min(len(roles), int(opt("--jobs", str(1))))
        with mp.Pool(max(1, n)) as pool:
            for line in pool.imap_unordered(_studio_worker, [(r, out_root) for r in roles]):
                print(line)
        print(f"npc {which}：{len(roles)} 位完成 → {out_root}")
        return 0
    if cmd == "batch":
        count = int(opt("--count", "50")); seed = int(opt("--seed", "1"))
        out_dir = opt("--out") or os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build", "art3d_batch")
        os.makedirs(out_dir, exist_ok=True)
        roles = [studio.random_role(seed * 1000 + i) for i in range(count)]
        n = min(max(1, count), int(opt("--jobs", str(1))))
        with mp.Pool(n) as pool:
            items = list(pool.imap(_studio_fast_worker, [(r, out_dir) for r in roles]))
        # 补上产物路径并拼总览海报
        for it in items:
            it["avatarPath"] = os.path.join(out_dir, it["avatar"])
        studio.build_contact_sheet([it["avatarPath"] for it in items], os.path.join(out_dir, "batch_sheet.png"), cols=10)
        manifest = {"generator": f"character-studio-3d v{studio.VERSION}", "seed": seed, "count": count, "items": items,
                    "sheet": "batch_sheet.png"}
        with io.open(os.path.join(out_dir, "batch_manifest.json"), "w", encoding="utf-8", newline="\n") as f:
            json.dump(manifest, f, ensure_ascii=False, indent=2, sort_keys=True); f.write("\n")
        print(f"batch：{count} 人 · seed {seed} → {out_dir}")
        return 0
    if cmd == "preview":
        seed = int(argv[1]) if len(argv) > 1 else 1
        out_dir = opt("--out") or os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build", "art3d_preview")
        os.makedirs(out_dir, exist_ok=True)
        role = studio.random_role(seed)
        full = studio.bake_full(role, lib, os.path.join(out_dir, role["id"]))
        card_path = os.path.join(out_dir, f"preview_{seed}.png")
        # 预览卡：768×960 头像做底，右侧叠头像方图与角色卡文字信息（无字体库，仅拼图）
        from character_studio3d import renderer as R
        import numpy as _np
        canvas = R.load_png(os.path.join(out_dir, role["id"], "portrait_neutral.png"))
        av = R.load_png(os.path.join(out_dir, role["id"], "avatar.png"))
        canvas[24:24 + 192, 24:24 + 192, :3] = av[..., :3]
        strip = R.load_png(os.path.join(out_dir, role["id"], "preview.png"))
        canvas[960 - 288 - 24:960 - 24, 768 - 384 - 24:768 - 24, :3] = strip[:, :384, :3] * strip[:, :384, 3:4] + canvas[960 - 288 - 24:960 - 24, 768 - 384 - 24:768 - 24, :3] * (1 - strip[:, :384, 3:4])
        R.save_png(card_path, canvas)
        with io.open(os.path.join(out_dir, f"preview_{seed}.json"), "w", encoding="utf-8", newline="\n") as f:
            json.dump(role, f, ensure_ascii=False, indent=2, sort_keys=True); f.write("\n")
        print(f"preview seed={seed} → {role['id']} {role['name']}（{role['title']}）· tris={full['triCount']} · {card_path}")
        return 0
    if cmd == "roles":
        for r in studio.list_roles():
            print(f"{r['id']:18s} {r['name']:6s} {r.get('title','')} · {r['outfit']}/{r['hat']}/{r['prop'] or '空手'} · {r['palette']}" + (" · 煞气" if r.get("ghost") else ""))
        return 0
    print("用法：rig_gen.py [all|check3d|render3d <role|all>|export-mesh <role|all>|npc all|batch --count 50 --seed 1|preview <seed>|roles]")
    return 2


def main():
    if len(sys.argv) > 1 and sys.argv[1] in ("check3d", "render3d", "export-mesh", "npc", "batch", "preview", "roles"):
        return studio_cli(sys.argv[1:])
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    check_only = "--check" in sys.argv
    os.makedirs(OUT_DIR, exist_ok=True)
    tpl_path = os.path.join(RIG_DIR, "human_std.json")
    if not os.path.exists(tpl_path):
        os.makedirs(RIG_DIR, exist_ok=True)
        with io.open(tpl_path, "w", encoding="utf-8", newline="\n") as f:
            json.dump(build_template(), f, ensure_ascii=False, indent=2, sort_keys=True); f.write("\n")
    tpl = json.load(io.open(tpl_path, encoding="utf-8"))
    roles_dir = os.path.join(RIG_DIR, "roles")
    os.makedirs(roles_dir, exist_ok=True)
    ahe_path = os.path.join(roles_dir, "ahe.json")
    if not os.path.exists(ahe_path):
        with io.open(ahe_path, "w", encoding="utf-8", newline="\n") as f:
            json.dump(AHE, f, ensure_ascii=False, indent=2, sort_keys=True); f.write("\n")

    want = args[0] if args else "all"
    lines, errors, hashes = [], [], []
    role_files = sorted(os.listdir(roles_dir))
    for rf in role_files:
        if not rf.endswith(".json"):
            continue
        role = json.load(io.open(os.path.join(roles_dir, rf), encoding="utf-8"))
        if want != "all" and role["id"] != want:
            continue
        errs, total = validate(tpl, role)
        errors.extend(f"{role['id']}: {e}" for e in errs)
        if not errs and not check_only:
            m = bake(tpl, role, OUT_DIR)
            for d in tpl["dirs"]:
                h = hashlib.sha256(open(os.path.join(OUT_DIR, m["sheets"][d]["file"]), "rb").read()).hexdigest()[:12]
                hashes.append(f"{role['id']}/{d} {h}")
        lines.append(f"{role['id']}（{role['name']}）· 动作 {len(tpl['actions'])} · 每向 {total} 帧 · 四向 {total * len(tpl['dirs'])} 帧")

    report = ["CharacterStudio rig report", f"模板 {tpl['id']} · schema v{tpl['schemaVersion']}",
              f"画布 {tpl['canvas']['w']}×{tpl['canvas']['h']} · 锚点 ({tpl['anchor']['x']},{tpl['anchor']['y']})",
              *lines, *(["hash " + h for h in hashes]), "", "校验：" + ("通过" if not errors else "失败")]
    report += ["  - " + e for e in errors]
    with io.open(os.path.join(OUT_DIR, "rig_report.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(report) + "\n")
    print("\n".join(report))
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())