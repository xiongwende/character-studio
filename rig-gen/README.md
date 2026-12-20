# rig-gen（CharacterStudio v1.0 造像工坊命令行）

```bash
pip install numpy                          # 唯一第三方依赖
python rig_gen.py roles                    # 列出 18 张角色卡
python rig_gen.py preview 7                # 先看一颗种子的随机角色
python rig_gen.py render3d ahe             # 烘一位：四向 192×288 序列帧 + 768×960 立绘×4 + 192 头像 + manifest
python rig_gen.py batch --count 50 --seed 1  # 50 位随机镇民总览
python rig_gen.py npc all                  # 重烘 16 位 NPC
python rig_gen.py check3d                  # 校验角色卡 / 面数档 / 产物
python rig_gen.py export-mesh all          # v2.0：导出 Godot 3D 预览用中模 JSON（build/mesh3d/<id>_mesh.json）
python rig_gen.py all --check              # 旧 2D 模板校验（兼容保留）
```
产物默认写到 `assets/art/npc3d/<角色id>/`（`--out` 可改）。同一角色卡重复跑逐字节一致。
