# -*- coding: utf-8 -*-
"""程序化姿态：20 个动作 × 帧 → 分件旋转/位移。与 2D 模板的 20 动作同 id 同帧数，可互换。"""
import math

DIR_YAW = {"down": 0.0, "right": 90.0, "up": 180.0, "left": -90.0}
EXPRESSIONS = [("neutral", "平常"), ("smile", "笑"), ("shock", "惊"), ("worry", "愁")]


def action_poses(action, frame, frames, prop=""):
    """返回 {"yaw": 相对朝向偏移, "root_rz": 整身横倒角, "root_d": (x,y,z), "groups": {...}, "expr": 表情}"""
    t = frame / max(1, frames)
    ph = 2.0 * math.pi * (frame / max(1, frames))
    g = {}
    yaw = 0.0; root_rz = 0.0; rd = [0.0, 0.0, 0.0]; expr = "neutral"; hide = []
    wide = prop in ("hoe", "rod", "staff", "lantern", "broom")
    # 挥臂 / 横倒类动作里，圆筐·算盘·书卷·锣·扇·笔这类大件手持物会甩出画格或穿模 → 该动作收进袖中不画
    bulky = ("basket", "abacus", "book", "gong", "fan", "brush")
    if prop in bulky and action in ("attack", "cast", "hoe", "wave", "shock"):
        hide.append("held")

    if action == "idle":
        b = 0.008 * math.sin(ph)
        g = {"torso": {"t": (0, b, 0)}, "head": {"ry": 2.0 * math.sin(ph), "rx": 1.0},
             "armL": {"rz": 3.0 + 1.2 * math.sin(ph)}, "armR": {"rz": -3.0 - 1.2 * math.sin(ph)}}
    elif action == "walk":
        s = math.sin(ph); c = math.cos(ph)
        g = {"legL": {"rx": -30.0 * s}, "legR": {"rx": 30.0 * s},
             "armL": {"rx": 24.0 * s, "rz": 4.0}, "armR": {"rx": -24.0 * s if not wide else -10.0 * s - 8.0, "rz": -4.0},
             "torso": {"rx": 5.0, "ry": 4.0 * s, "t": (0, 0.016 * abs(c) - 0.008, 0)},
             "skirt": {"rx": -4.0 * c, "t": (0, 0, 0)}, "head": {"ry": -3.0 * s}}
    elif action == "attack":
        if frame == 0:
            g = {"armR": {"rx": 52.0, "rz": -18.0}, "torso": {"ry": -16.0, "rx": -4.0}, "armL": {"rx": -18.0, "rz": 8.0}, "legL": {"rx": -10.0}, "legR": {"rx": 12.0}}
        else:
            g = {"armR": {"rx": -58.0, "rz": -8.0}, "torso": {"ry": 16.0, "rx": 10.0}, "armL": {"rx": 24.0, "rz": 12.0}, "legL": {"rx": 12.0}, "legR": {"rx": -10.0}, "head": {"ry": 8.0}}
    elif action == "cast":
        k = [0.0, 1.0, 0.55][frame % 3]
        g = {"armL": {"rx": -118.0 - 14.0 * k, "rz": 12.0}, "armR": {"rx": -118.0 - 14.0 * k, "rz": -12.0},
             "torso": {"rx": -6.0 * k}, "head": {"rx": -10.0 * k}, "root_d": None}
        rd[1] = 0.018 * k
    elif action == "hit":
        k = 0.5 if frame == 0 else 1.0
        g = {"torso": {"rx": -14.0 * k, "ry": 6.0 * k}, "head": {"rx": -12.0 * k}, "armL": {"rx": 22.0 * k, "rz": 18.0 * k}, "armR": {"rx": 22.0 * k, "rz": -18.0 * k}}
        rd[0] = 0.0
        expr = "shock"
    elif action == "down":
        k = 0.80 if frame == 0 else 1.0
        # 斜侧倒地：绕脚踝向左斜倒 58°，再平移回画格中央（头在左上、脚在右下，整身留在 192×288 内）
        root_rz = 58.0 * k
        rd[0] = 0.72 * k; rd[1] = -0.02 * k
        g = {"legL": {"rx": 6.0 * k}, "legR": {"rx": -6.0 * k}, "armL": {"rz": 22.0 * k}, "armR": {"rz": -16.0 * k}, "head": {"rx": 8.0 * k}}
        hide.append("held")
        expr = "shock"
    elif action == "getup":
        k = [1.0, 0.55, 0.0][frame % 3]
        root_rz = 58.0 * k; rd[0] = 0.72 * k; rd[1] = -0.02 * k
        g = {"torso": {"rx": 18.0 * (1.0 - k) * (1.0 - k)}, "legL": {"rx": 6.0 * k}, "legR": {"rx": -6.0 * k}, "armL": {"rz": 22.0 * k}, "armR": {"rz": -16.0 * k}}
        if k > 0.4:
            hide.append("held")
    elif action == "sit":
        b = 0.0 if frame == 0 else -0.006
        rd[1] = -0.34 + b
        g = {"legL": {"rx": -86.0}, "legR": {"rx": -86.0}, "torso": {"rx": 7.0}, "armL": {"rx": -22.0, "rz": 8.0}, "armR": {"rx": -22.0, "rz": -8.0}, "skirt": {"rx": -62.0}}
    elif action == "bow":
        k = [0.0, 1.0, 0.0][frame % 3]
        g = {"torso": {"rx": 26.0 * k}, "head": {"rx": 10.0 * k}, "armL": {"rx": -14.0 * k, "rz": 6.0}, "armR": {"rx": -14.0 * k, "rz": -6.0}}
    elif action == "use":
        k = [0.0, 1.0, 0.4][frame % 3]
        g = {"armR": {"rx": -48.0 - 34.0 * k, "rz": -6.0}, "armL": {"rx": -30.0 * k, "rz": 8.0}, "torso": {"rx": 7.0 * k}, "head": {"rx": 8.0 * k}}
    elif action == "hoe":
        k = [0.0, 1.0, 0.0][frame % 3]
        g = {"armR": {"rx": 38.0 - 108.0 * k, "rz": -8.0}, "armL": {"rx": 22.0 - 62.0 * k, "rz": 16.0}, "torso": {"rx": -6.0 + 24.0 * k}, "legL": {"rx": -8.0}, "legR": {"rx": 10.0}}
    elif action == "water":
        k = [0.0, 1.0, 0.5][frame % 3]
        g = {"armL": {"rx": -52.0 - 28.0 * k, "rz": 10.0}, "armR": {"rx": -46.0 - 18.0 * k, "rz": -10.0}, "torso": {"rx": 8.0 * k}, "head": {"rx": 10.0 * k}}
    elif action == "fish":
        b = 0.012 * math.sin(ph)
        g = {"armR": {"rx": -58.0, "rz": -8.0}, "armL": {"rx": -48.0 + 4.0 * math.sin(ph), "rz": 8.0}, "torso": {"rx": 6.0 + 2.5 * b / 0.012}, "head": {"rx": 10.0}, "root_d": None}
        rd[1] = b
    elif action == "carry":
        b = 0.0 if frame == 0 else -0.010
        g = {"armL": {"rx": -72.0, "rz": 10.0}, "armR": {"rx": -72.0, "rz": -10.0}, "torso": {"rx": 10.0}, "head": {"rx": -4.0}}
        rd[1] = b
    elif action == "read":
        b = 0.0 if frame == 0 else -0.007
        g = {"armL": {"rx": -64.0, "rz": 14.0}, "armR": {"rx": -64.0, "rz": -14.0}, "head": {"rx": 16.0}, "torso": {"rx": 4.0}}
        rd[1] = b
    elif action == "nightwatch":
        s = math.sin(ph)
        g = {"armR": {"rx": -38.0, "rz": -16.0 - 5.0 * s}, "armL": {"rx": 10.0 * s, "rz": 6.0}, "torso": {"ry": 8.0 * s, "rx": 4.0}, "head": {"ry": 12.0 * s}, "legL": {"rx": -12.0 * s}, "legR": {"rx": 12.0 * s}}
    elif action == "shock":
        k = 0.6 if frame == 0 else 1.0
        g = {"armL": {"rz": 52.0 * k, "rx": -12.0 * k}, "armR": {"rz": -52.0 * k, "rx": -12.0 * k}, "torso": {"rx": -9.0 * k}, "head": {"rx": -10.0 * k}, "legL": {"rx": -6.0 * k}, "legR": {"rx": 8.0 * k}}
        rd[1] = 0.02 * k
        expr = "shock"
    elif action == "angry":
        k = 0.6 if frame == 0 else 1.0
        g = {"armL": {"rz": 26.0 * k, "rx": -18.0 * k}, "armR": {"rz": -26.0 * k, "rx": -18.0 * k}, "torso": {"rx": 8.0 * k}, "head": {"rx": 8.0 * k}}
        rd[1] = 0.01 * k
        expr = "worry"
    elif action == "laugh":
        k = 1.0 if frame == 0 else 0.6
        g = {"torso": {"rx": -7.0 * k}, "head": {"rx": -6.0 * k, "rz": 4.0 * k}, "armL": {"rz": 18.0 * k, "rx": -16.0}, "armR": {"rz": -18.0 * k, "rx": -16.0}}
        rd[1] = 0.016 * k
        expr = "smile"
    elif action == "wave":
        s = math.sin(ph * 2.0)
        g = {"armR": {"rz": -62.0 + 12.0 * s, "rx": -14.0}, "torso": {"ry": -6.0}, "head": {"ry": -6.0}, "armL": {"rz": 5.0}}
        expr = "smile"
    else:
        g = {"torso": {"t": (0, 0.004 * math.sin(ph), 0)}}

    if rd == [0.0, 0.0, 0.0] and "root_d" not in g:
        rd = [0.0, 0.0, 0.0]
    out = {"yaw_rel": yaw, "root_rz": root_rz, "root_d": tuple(rd), "groups": {k: v for k, v in g.items() if k != "root_d"}, "expr": expr, "hide": tuple(hide)}
    return out


def pose_for(action, frame, frames, direction="down", prop=""):
    p = action_poses(action, frame, frames, prop)
    p["yaw"] = DIR_YAW.get(direction, 0.0) + p.pop("yaw_rel", 0.0)
    return p


def portrait_pose(expr_index=0, variant=0.0):
    """头像姿态：微侧身（3/4 面）+ 自然垂手（露肩胸）。"""
    return {"yaw": -16.0 + 4.0 * variant, "root_rz": 0.0, "root_d": (0.0, 0.0, 0.0),
            "groups": {"torso": {"ry": -4.0}, "head": {"ry": 6.0, "rx": 2.0}, "armL": {"rz": 4.0}, "armR": {"rz": -4.0}},
            "expr": EXPRESSIONS[expr_index % len(EXPRESSIONS)][0]}