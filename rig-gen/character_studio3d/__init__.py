# -*- coding: utf-8 -*-
"""CharacterStudio v1.0 · 中模 3D 部件 + 自研 numpy 软光栅渲染内核（无 GPU / 无第三方渲染库）。

模块划分（全部可复用，可单测）：
    mesh.py      中模参数化网格（椭球 / 放样 / 管 / 环 / 片），产出 3–10 万三角面的角色网格
    character.py 角色卡片 → 分件网格 + 程序化姿态（20 动作 · 四向 · 表情）
    renderer.py  质量优先软光栅：surfel G-buffer、阴影贴图 + PCSS、SSAO、双层墨线、3×SSAA 降采样
"""
VERSION = "1.0.0"