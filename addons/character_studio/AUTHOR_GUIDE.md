# CharacterStudio 作者指南（v2.9.1）

本指南面向往插件里补充 **2D 部件、3D GLB 角色包、2D 立绘分层包** 的作者，说明目录、字段、校验规则、许可与隐私边界。所有内容默认纯本地读写，不上传任何文件。

---

## 1. 2D 随机人物部件（paperdoll）

- 位置：`addons/character_studio/paperdoll/library/parts.json`（登记表）与 `parts/` 下绘制代码；`part_library.gd` 负责查询，`compat_rules.gd` 负责冲突。
- 每个部件需有 `id / slot / group / style / tags / conflicts / requires / default_range / hard_range / default_on` 等字段；`default_on=true` 的区间默认开启（默认只给区间，不锁死参数），硬区间永远生效。
- 新增/修改后跑：`paperdoll_schema_test`、`paperdoll_part_rules_test`、`paperdoll_r1_ui_test`（真窗），不要改旧断言换通过。
- 渲染器 `paperdoll/render/character_renderer.gd` 按 `style` 短名分支；新增发型/帽子/发饰时同步 `paperdoll_r2_head_render_test.gd` 的覆盖。

## 2. 3D 外部角色库（GLB 角色包）

目录约定（扫描根：`res://characters/` 与 `res://addons/character_studio/characters/`）：

```
characters/<role_id>/
  character.json        # 声明式元数据（禁止 script/gdscript/autoload/exec 字段）
  <model>.glb           # 二进制 glTF，Y-up、默认面向 -Z、脚底在原点
  assembly.json         # 可选：底模 + 发/衣/鞋/配饰组装清单
  preview.png           # 可选：给作者自己看
```

`character.json` 最小示例：

```json
{
  "id": "my_hero",
  "name": "我的角色",
  "source_file": "my_hero.glb",
  "scale": 1.0,
  "height_m": 1.78,
  "up_axis": "y",
  "forward_axis": "-z",
  "rig_type": "humanoid",
  "actions": {
    "idle": {"clip": "Idle", "loop": true},
    "walk": {"clip": "Walk", "loop": true},
    "run":  {"clip": "Run", "loop": true}
  },
  "license": {
    "license": "CC-BY-4.0",
    "author": "作者名",
    "source_url": "https://example.com/source",
    "commercial_ok": true,
    "attribution_required": true
  }
}
```

字段与校验：

- `source_file` 必须是角色目录内的相对路径（禁止绝对路径、盘符、`..`）；`.glb/.gltf`，GLB 上限 80 MB。
- `height_m` 默认 1.74，允许 0.8–2.2 m（超出夹紧并 warning；1.2–1.9 外提示确认比例）；烘焙按 `height_m / 1.74 × scale` 归一，manifest 记录 `height_m / applied_height`。
- `rig_type`：`humanoid`（要求 GLB 真含骨骼，关键骨 `Hips/Spine/Head`，推荐四肢骨缺失只警告）/ `static` / `none`。
- 骨骼别名自动映射：支持 `mixamorig:Hips`、`mixamorig1:Spine`、`Armature|Head`、`Mixamo.RightUpLeg` 等前缀写法。
- `actions` 仅接受 `idle/walk/run/injured_walk/injured_hold/carry/cane/raise`；映射的 clip 在 GLB 中找不到时给 warning 并静态回退。
- `license` 缺失时默认 `local_only` 并 warning；烘焙 `strict_license=true` 时直接拦截。
- 角色库扫描会真实用 GLTFDocument 加载 GLB，统计网格/蒙皮/骨骼/动画/材质/贴图/透明材质/三角面/包围盒高度，并把缺文件、缺骨骼、缺材质等问题写入 `invalid`；在 Sculta 烘焙页点【刷新角色库】重扫，未通过条目会显示原因。
- 材质：GLB 应自带材质/贴图；`material_missing=true` 表示“没有材质或材质无贴图（可能是纯色）”，烘焙仍可进行但建议补贴图或用三渲二。

`assembly.json` 可选组装清单（节选）：

```json
{
  "contract_version": 1,
  "character_id": "my_hero",
  "body": {"id": "body_default", "file": "my_hero.glb", "fit": {"height_cm": 178, "shoulder": 1.0, "chest": 1.0, "waist": 1.0}},
  "parts": {
    "hair": {"id": "hair_short", "slot": "hair", "file": "hair_short.glb", "mount_bone": "Head", "offset": [0, 0, 0], "scale": 1.0, "dye_channels": ["accent"]},
    "outfit": {"id": "robe", "slot": "outfit", "file": "robe.glb", "fit": {"waist_range": [0.9, 1.15], "scale_from": "chest"}, "dye_channels": ["primary"]}
  },
  "palette": {"primary": "#b24a3a", "secondary": "#e9d8b8", "accent": "#c9a04a"}
}
```

- 在 Sculta 完整检查器的「组装清单（可选）」填写 `assembly.json` 路径；留空时外部角色目录若存在 `assembly.json` 会自动发现。
- 校验：`fit` 越界会夹紧并写 warning；已选部件跑 `fit_compatible`，不兼容列 block，`scale_from` 等自动缩放列 warning 并记 `fit_scale`。
- 挂载：`bake3d/assembly_mount.gd` 把部件 GLB 挂到对应骨骼（`BoneAttachment3D`；骨不存在或静态模型则挂角色根并 warning），按调色板染色并保留贴图 alpha，再按需套三渲二。
- **缺失部件文件属于 block**：整份组装清单拒绝并回退纯底模，原因写入 manifest `assembly.blocks`，不会偷偷跳过缺件。
- 边界：组装是参数级适配 + 参数级穿模预警，不替代导入引擎后的逐顶点穿模验收；插件不内置 3D 发/衣模型资产库。

## 3. 2D 立绘分层包（portrait2d，试点）

```
<立绘包>/
  portrait.json
  layers/*.png          # 透明底 PNG，同画布或按 offset 摆放
  fallback.png          # 可选：全缺层时的回退整图
```

- 用 `PortraitSpec.write_template(dir)` 生成模板；`portrait.json` 字段：`canvas / anchor / layers / expressions / visemes / blink / fallback_image / license / author / source_url`。
- 图层分组：`body/head/hair_back/hair_front/hair_bangs/eye_L/eye_R/brow/mouth/blush/sweat/tear/outfit/accessory/extra`。
- **小图层默认不拉伸**：`fit_canvas` 默认 `false`，按原始像素尺寸 + `offset` 合成；只有整画布底图等显式写 `"fit_canvas": true` 才缩放到画布。
- 表情/口型/眨眼通过 `show/hide` 图层 id 切换；状态解析返回 `missing_refs`，缺层在合成时跳过并记录 warning。
- 导出 `PortraitComposer.export_package`：复制存在的图层与 `fallback_image`、写 `portrait.json / preview.png / credits.txt / manifest.json`，`manifest.preview_saved` 记录预览是否成功落盘；`strict_files=true` 时缺图层或缺回退图直接拦截。
- 独立画板 `portrait2d/portrait_panel.gd`（Window）：载入包、切表情/口型/闭眼、实时透明底预览、导出分层包；可挂进任意场景或独立启动。
- 外部工具适配边界：本插件只吃“分层 PNG + portrait.json”。PSD / Inochi2D / iki / LivePortrait 等需先用各自工具（遵守其许可）导出分层 PNG，再按本规范填 JSON；插件不解析 PSD、不内置 Live2D 绑骨、不调用 LivePortrait，也不上传素材。

## 4. 运行时接入（character_runtime）

- `character_sprite.gd`：加载单个/多个动作导出目录（`frames_meta.json` + `SpriteFrames`），`play(action, direction)`、`set_direction`、`set_speed_scale`、`set_shadow_enabled`，缺动作回退 `idle/stand/首个可用` 并 `action_missing`。
- `character_shadow.gd`：优先使用导出的独立影子页（支持多页图集，按帧落到对应页取纹理/region），没有导出页时按 ShadowSpec 实时软椭圆回退。
- 示例 `character_runtime_demo.gd`：Node2D，挂场景后填 `export_root`（目录下多个动作子目录）或 `export_dirs`，运行即可 WASD/方向键行走预览、Shift 小跑，影子默认开启。
- 示例低模 `characters/example_lowpoly/` 由几何方块程序生成（CC0，仅验证流程），**不是美术成品**。

## 5. 许可与隐私

- 插件本体不含第三方模型/字体/商业图集；外部工具（Sculta、Hullyeah、BoneDry、Blender、VRoid、Inochi2D 等）均为独立进程/独立软件，按其自身许可使用，见 `THIRD_PARTY_NOTICES.md`。
- VRoid 生成的模型对外发布前请核对 VRoid Studio 使用条款；LPC 素材（如参考）按其 CC-BY-SA/GPL 等条款署名与共享；商业发布前用 `strict_license=true` 和 `credits.txt` 自检。
- 所有角色库扫描、GLB 解析、烘焙、立绘合成均为本地文件操作，默认不联网、不上传；只有手动触发【工具自检】联网检查更新时才访问网络。

## 6. FAQ

- **为什么外部角色没出现在 Sculta 角色卡？** 目录名/`character.json` 不合法、缺 GLB、缺骨骼（humanoid）等会被拦到 `invalid`；点【刷新角色库】查看错误原因。
- **为什么烘焙出来还是纯色？** GLB 没有贴图或材质（`material_missing=true`）；给 GLB 补材质贴图，或套三渲二预设；透明贴图会保留 alpha 且不画反壳描边。
- **为什么组装清单整份没挂上？** 看烘焙 manifest 的 `assembly.blocks`；缺部件文件会整份拦截并回退底模。
- **立绘眼睛/嘴为什么被拉满？** 给这些小图层的 `fit_canvas` 是 `true`；删掉或改为 `false`，用 `offset` 定位。
- **60fps 导出后影子只显示第一页？** v2.9.1 已修多页影子；确认使用新版 `CharacterShadow`。