# 23 · Sculta 驱动建模 + 3D→2D 序列帧工坊（CharacterStudio v2.1.0）

- 日期：2026-12-20
- 范围：`<工程根>` 的编辑器插件 `addons/character_studio` 升级到 **v2.1.0**；新增第 4 页签「建模·烘焙」；不改主游戏 `src/**`、`scenes/**`、`data/**` 与既有测试断言。
- 一句话：把插件原来「手写 Python 拼 GLB」升级为 **Sculta-Pipe 模板驱动**，新增 **3D 模型 → 2D 静帧 / 行走图 / 四向序列帧** 烘焙器，并评估/接入 Sculta 生态的 Hullyeah、BoneDry，评估 Jolteon。

## 一、交付物

| 类别 | 路径 | 说明 |
|---|---|---|
| 插件新模块 | `addons/character_studio/sculta/sculta_bridge.gd` | Sculta / Hullyeah / BoneDry 命令行桥、GLB 头解析、舞台槽安装与 manifest 登记 |
| 面板 | `addons/character_studio/sculta/sculta_panel.gd` | 「建模·烘焙」两子页：① Sculta 建模 ② 3D→2D 烘焙 |
| 模板 | `addons/character_studio/sculta/templates/*.sculta`、`biped_walk.bd` | 云溪铺面 / 檐下红灯笼 / 青石牌坊 / 云溪茶摊；BoneDry 双足行走样张 |
| 烘焙器 | `addons/character_studio/bake3d/sprite_baker.gd` | 透明底正交实拍：四向 × idle/walk/run、单帧、横条、图集、still.png、manifest |
| 测试 | `addons/character_studio/tests/sculta_bake_capture.gd/.tscn` | 非 headless 实窗：生成/校验/烘焙/截图；报告 `build/stage_studio/sculta_bake_report.txt` |
| 工具（独立运行） | `tools/sculta/npm/node_modules/sculta-3d` | Sculta 0.4.7（npm 包 `sculta-3d`；WASM 1,702,671 字节；Node 运行） |
| 工具（独立运行） | `tools/ecosystem/hullyeah/hullyeah-v0.4.0-windows-x86_64/hullyeah.exe` | Hullyeah 0.4.0，1,183,744 字节，双许可 MIT / Apache-2.0 |
| 工具（独立运行） | `tools/ecosystem/bonedry/target/x86_64-pc-windows-msvc/release/bonedry.exe` | BoneDry 0.2.0，2,090,496 字节，MIT |
| 舞台模型 | `assets/art/stage/models/{model_shop,festival_lantern,stone_archway,tea_stand}.glb` | Sculta 生成的 4 件 GLB（model_shop 替换旧 Python 版） |
| 烘焙产物 | `build/stage_studio/sprite_bake/{ahe,res_gu}/` | 每位 82 个 PNG + manifest.json |
| 生态样张 | `build/stage_studio/bone_dry/biped_walk.{png,glb}` | BoneDry 8 帧连环图 + 带 clip 的 GLB |
| 实窗截图 | `build/stage_studio/ui_sculta_{model,model_lantern,bake,bonedry}.png` | 1920×1080 |

## 二、Sculta 驱动建模（页签 4 · 子页 ①）

### 2.1 原理与命令

- 模板语言 **Sculta-Pipe**：`name = source | op | op`；Z 向上、1 单位 = 1m；`--strict` 要求每个具名部件水密。
- 插件调用形状：
  `node tools/sculta/npm/node_modules/sculta-3d/bin/sculta.mjs eval --strict --scene --out <id>.glb --render <id>.png --view iso --size 768 <id>.sculta`
- Node 定位：`NODE_BIN` 环境变量 → `C:/Program Files/nodejs/node.exe` → PATH→`where.exe node` → `node`；Sculta 可用 `SCULTA_CLI` 覆盖。
- 面板可编辑模板脚本、输出名；按钮：【校验并生成 GLB + 预览 PNG】【四视图（front/right/top/iso）】【Hullyeah：网格整理 + 碰撞壳 .tscn】【写入舞台模型槽】。
- 预览与日志：右侧显示 Sculta 自带渲染器出的 PNG，下方显示部件数/水密/非流形/三角面/材质槽/包围盒；日志原样截取（超过 14 行折中显示）。

### 2.2 四套模板（全部 `--strict --scene` 通过）

| 模板 | 产出 | 部件 | 场景三角面 | 材质 | 预览/GLB |
|---|---|---|---|---|---|
| `jiangnan_shop.sculta` 云溪铺面 A | `model_shop.glb` | 82（全水密 WT=ok，NM=0） | 2,976（唯一网格 1,076，节点实例复用后 2,976；Godot `classify_glb` 同口径） | 20 | 76,240 B · sha256 `63ec122b…a9e8` |
| `festival_lantern.sculta` 檐下红灯笼 | `festival_lantern.glb` | 11 | — | — | 75,384 B · sha256 `2366f7e4…7220` |
| `stone_archway.sculta` 青石牌坊 | `stone_archway.glb` | 24 | — | — | 39,900 B · sha256 `9b40f5d8…5b59` |
| `tea_stand.sculta` 云溪茶摊 | `tea_stand.glb` | 27 | — | — | 65,252 B · sha256 `5b4f1481…5c36` |

- 铺面新 GLB 包围盒（Hullyeah 实测）：6.677 × 5.165 × 5.494 m（含翘角、灯笼、马头墙压顶）；旧 Python 版 230,792 B / 2,892 面 / 8 材质槽已备份，见 §六。
- 模板内容：粉墙/木柱柱础/梁枋/四扇木格门（暖黄纸心）/两侧窗/描金匾额/两盏红灯笼/双坡举折黛瓦屋面 + 14 条瓦垄肋 + 正脊翘角/马头墙跌级压顶；茶摊含 `revolve` 回转体茶壶、茶罐、茶碗。全部由 Sculta 实体建模（bevel / revolve / torus / cone / 旋转盒体）生成，未使用任何外部模型/贴图。
- 另 3 件模板也写入 `assets/art/stage/models/`（不进 21 槽目录，不自动摆进舞台；留给后续「场景模块库」卡）。

### 2.3 Hullyeah：网格整理 + Godot 碰撞壳

- 调用：`hullyeah.exe eval --in <id>.glb --strict -e "| weld() | fix_normals() | decimate(tris=3000) | uv_pack() | decompose(max_hulls=8)" --glb <id>_ready.glb --tscn <id>_collision.tscn --render <id>_hull.png --json`
- 铺面实测：`tris=2976`、`watertight=true`、`components=82`、`hulls=82`（每构件 1 个凸包）、UV coverage 52.4%、`ok=true`；产出 `jiangnan_shop_ready.glb`（407,360 B）、`jiangnan_shop_collision.tscn`（48,370 B，含 `StaticBody3D` + `ConvexPolygonShape3D`）、`jiangnan_shop_hull.png`。
- 说明：82 个凸包偏重，适用于静态建筑/离线碰撞或后续手工合并；未自动放入主场景。

### 2.4 写入舞台模型槽

- 铺面：`install_stage_model("jiangnan_shop")` 复制到 `assets/art/stage/models/model_shop.glb`，并更新 `assets/art/stage/manifest.json` 的 `model_shop` 条目（generator、parts、tris、materials、bytes、sha256）；同时 `artpack/asset_validate.gd` 槽状态刷新（仍为外部槽优先，`state_counts` 不变：replaced 11 / fallback 8 / partial 2 / glb 1 / total 21）。
- 其他模板写到 `assets/art/stage/models/<id>.glb`，不进 manifest。

## 三、3D 模型 → 2D 序列帧 / 行走图 / 静帧（页签 4 · 子页 ②）

### 3.1 管线

- 在独立 `SubViewport`（`own_world_3d=true`, `transparent_bg=true`, 576×864 = 192×288 的 3× 超采样）内，用正交相机（size 2.0m，7° 俯视）实拍 3D 角色；源优先级：外部 GLB 槽 → 中模 JSON 桥（与角色工坊一致）。
- 每个方向 × 动作帧逐帧设置 `PoseRoot` 变换 → `await RenderingServer.frame_post_draw` → 抓图 → Lanczos 降到 192×288 → 拼条/图集并落盘。
- 方向：`down`（正面 0°）/ `left`（-90°）/ `right`（+90°）/ `up`（背面 180°）；规格与旧 `assets/art/npc3d` 一致：单格 192×288、锚点 (96, 270)。

### 3.2 每角色产出（`build/stage_studio/sprite_bake/<role>/`）

```
manifest.json                 每文件 bytes + sha256；动作/帧/fps/锚点/来源/运动模式
still.png                     2D 透明静帧 576×864（朝下待机第 0 帧，RGB 透明底）
walk_preview.png              4 方向 × 6 帧行走预览（1152×1152）
down.png / up.png / left.png / right.png
                              四向图集：行=idle/walk/run，列=帧，最多 6 列（1152×864）
idle_down.png … run_up.png    每动作 × 方向的横条（如 walk_down.png 1152×288）
frames/<dir>/<action>_<i>.png 逐帧 PNG（192×288，透明底）
```

### 3.3 实测读数（`sculta_bake_report.txt`）

| 角色 | 源 | 源三角面 | 文件数 | 用时 | still | walk_preview | down.png | 透明/不透明采样 |
|---|---|---|---|---|---|---|---|---|
| 阿禾 `ahe` | 中模 JSON 桥 | 35,215 | 82 | 2.5 s | 576×864 | 1152×1152 | 1152×864 | 1,151 / 383 |
| 顾婶 `res_gu` | 中模 JSON 桥 | 38,489 | 82 | 2.4 s | 576×864 | 1152×1152 | 1152×864 | 1,117 / 417 |

- 透明底有效：still 左上角 alpha=0；角色不透明采样 206 / 223；walk 帧间采样差 243 / 213（确有逐帧姿态变化）。
- **如实边界**：当前角色 3D 源是静态中模，**没有骨骼/蒙皮**；`walk`（6 帧 / 8 fps）与 `run`（6 帧 / 12 fps）是整体上下起伏 + 左右轻摆 3.2°/5.5° + 前倾 4°/8.5° + 轻微扭转的程序化步态位移，**不是骨骼行走动画**；`idle`（4 帧 / 6 fps）是轻微呼吸起伏。manifest 中 `motion_mode="static_mesh_procedural_bob_sway"` 如实记录。要做真骨骼行走，需给角色绑定后导出带动画 GLB（BoneDry/Blender）再烘。

## 四、生态工具评估（用户点名：绑定与动画 / 灯光渲染 / 网格处理 / 碰撞壳）

| 项目（GitHub `wrong-nebula/*`） | 本机版本 / 体积 | 许可 | 能力 | 本轮结论 |
|---|---|---|---|---|
| **Sculta**（前 Forma） | 0.4.7；npm 包内 WASM 1,702,671 B；Node 驱动 | GPL-3.0 | 无头实体建模：B-rep、布尔、倒角、旋转体、放样/扫掠、阵列、文本 3D、减面、UV、导出 GLB/OBJ/STL/STEP/3MF/SVG/PNG、自带零 GPU 渲染 | **已接入并成为建模驱动**（独立进程调用，不并入插件源码；GitHub 直连 release 下载失败，改用 npm 包 `sculta-3d` 0.4.7） |
| **BoneDry** | 0.2.0；`bonedry.exe` 2,090,496 B | MIT | 绑定/求解/程序化动画：biped_rig、GVB 蒙皮、XPBD、walk/run cycle、IK、2D 骨骼、导出带动画 GLB / Sprite Sheet / Godot 2D `.tscn` / Spine | **已接入（实验样张）**：面板一键跑 `biped_walk.bd` → 8 帧连环 PNG(1280×480) + GLB(138,096 B / 3,240 三角面) → `build/stage_studio/bone_dry/`。**限制**：这是 BoneDry 自带参数化双足骨架的样张，不是给阿禾/顾婶静态中模自动蒙皮；给现有模型自动绑骨尚未打通 |
| **Hullyeah** | 0.4.0；`hullyeah.exe` 1,183,744 B | MIT / Apache-2.0 双许可 | 网格整理（weld/修法线/补洞/减面/重拓扑/UV 打包/烘焙贴图/LOD）、凸包分解、Godot 碰撞 `.tscn`、稳定性/质量契约 | **已接入**：生成后一键整理 + 82 凸包碰撞壳，Godot 可直接用；对游戏落地价值最高 |
| **Jolteon** | 仓库无 Release 产物、无预编译 Windows 二进制；本机无 cargo/rustc | MIT | 无头渲染：导入 GLB、离线渲染 PNG、多视角、PBR 预览 | **本轮不接入**（无法离线直接运行）；功能与 Sculta 自带渲染 + Godot SubViewport 实拍重叠，等有 Windows 预编译或需要离线 PBR 批量渲染时再评估 |

### 还能往插件上补什么（按优先级，未在本轮做）

1. **真骨骼行走接入（P0）**：把 BoneDry 生成的带 clip GLB 喂给烘焙器：检测 `AnimationPlayer` → 逐帧 `seek()` 实拍四向行走/奔跑；或给 `tools/rig_gen.py` 的中模加一套固定骨架 + 权重，再导出带动画 GLB。
2. **GLB 动画烘焙器扩展（P0）**：目前烘焙器只支持静态源程序化姿态；支持 GLB 内动画 clip、任意动作映射、可配置 fps/帧数/分辨率（256×384、512×768）。
3. **批量生产（P1）**：选多个角色卡/多个模板一键排队（Sculta 模板批量出 GLB，BoneDry 批量出动画，烘焙器批量出帧）；复用面板任务表。
4. **角色造型升级（P1）**：Sculta 偏硬表面 CAD，不适合直接捏有机角色；角色高模仍需 Blender 雕刻 / 人体基模 / AI 厚涂立绘三选一，插件可接「外部 GLB + 厚涂静帧」。
5. **舞台模块库（P1）**：把 `assets/art/stage/models/*.glb`（铺面/灯笼/牌坊/茶摊）真正实例化进 `stage_world.gd`（当前只登记/预览，不自动替换程序化铺面）。
6. **贴图与法线/AO（P2）**：用 Hullyeah `uv_pack` + `bake_maps` 给生成的 GLB 烘 Normal/ORM；Sculta 材质目前是纯色 PBR 因子，无 UV 贴图。
7. **渲染一致性（P2）**：把 Sculta/Hullyeah 的纯色材质与国风手绘贴图槽（plaster/roof_tile/wood_*）绑定，减少「灰模感」；Jolteon 若有 Windows 包可用于离线批量出「四视图/海报」。
8. **多语言/分享（P3）**：把新面板与模板打包进 `dist/character-studio-v2.1.0.zip`（本轮未重打 zip）；资源包 zip 亦可加入新 GLB。

## 五、验证与读数（2026-12-20 实跑）

| 项 | 命令 | 结果 | 证据 |
|---|---|---|---|
| 新功能实窗测试 | `godot --path <工程根> --resolution 1920x1080 res://addons/character_studio/tests/sculta_bake_capture.tscn` | **69 PASS / 0 FAIL**，EXIT=0，4 张 1920×1080 截图 | `build/stage_studio/sculta_bake_report.txt`、`ui_sculta_{model,model_lantern,bake,bonedry}.png` |
| 脚本编译 | `godot --headless --path . --script res://addons/character_studio/tests/compile_check.gd` | **18/18，0 失败** | `build/stage_studio/compile_check.log` |
| 旧面板 UI 测试 | `workshop_ui_capture.tscn -- --mode ui`（1920×1080） | 失败 0，EXIT=0（10 张旧截图 + 新 4 张并存） | `build/stage_studio/ui_ui_report.txt` |
| 旧面板逻辑测试 | 临时移开 `assets/art/stage` 后 `--mode logic`（旧测试假设外部槽为空）；跑完已移回并确认 `textures/plaster.png` 存在 | 失败 0，EXIT=0 | `build/stage_studio/sculta_workshop_logic_without_external_slots.log`、`ui_logic_report.txt` |
| 主工程回归 | `cmd /c tools\build-and-test.cmd` | **574 通过 / 0 失败 / 0 跳过**，EXIT=0 | `build/stage_studio/sculta_regress_build_test.log` |
| 截图亲看 | `ui_sculta_model.png`（铺面 iso + 脚本 + 日志）、`ui_sculta_bake.png`（阿禾 4 向 × 6 帧）、`walk_preview.png`、`still.png` | 已看：模型/序列帧/透明底/方向正确 | 同名 PNG |

- 说明：首轮主工程回归失败 1 条 `V4Tests.AndroidExport_Config_HasPresetProjectSettingsAndScript`，原因不是本轮功能，而是 2026-12-19 启用插件时 Godot 编辑器把 `project.godot` 的默认键 `window/stretch/aspect="keep"` 与 `window/handheld/orientation=0` 规范化删掉了；已补回两行，保留 `[editor_plugins]` 开关，复跑 574/0/0。若以后再在编辑器里保存 Project Settings，Godot 可能再次删掉这两个默认值导致该旧测试失败，补回即可。
- 当前 `project.godot`：含 `[editor_plugins] enabled=PackedStringArray("res://addons/character_studio/plugin.cfg")`，以及补回的 `window/stretch/aspect="keep"`、`window/handheld/orientation=0`。

## 六、备份与回退

- 升级前快照：`<工作区>\备份\2026-12-20_Sculta驱动建模与序列帧\`（10 个文件：`plugin.cfg`、`workshop_root.gd`、`compile_check.gd`、`CHANGELOG.md`、`assets/art/stage/{manifest.json,README.md,models/model_shop.glb}`、`docs/21`、`docs/12`、`项目文档.md`），E 盘副本 `E:\elin_backup\2026-12-20_Sculta驱动建模与序列帧\`；已登记到 `<工作区>\备份\README.md`。
- 旧 `model_shop.glb`（230,792 B，Python 版）在备份快照里；回退：拷回该文件 + 拷回旧 `sculta_panel` 未挂载前本体（备份的 `workshop_root.gd` 与 `plugin.cfg`），删除/停用 `addons/character_studio/sculta` 与 `bake3d` 即可（新模块是新增目录，旧逻辑无引用）。
- 所有备份性质：防升级改坏、可一键回退；**整个项目完成验收后连同 `<工作区>\备份\` 与 `E:\elin_backup\` 整体删除**。

## 七、如实限制（未做 / 做不到）

1. **行走帧不是骨骼动画**：阿禾/顾婶 3D 源仍是无骨骼静态中模；walk/run 只是整体起伏 + 轻摆 + 前倾的程序化位移，四肢不会真正跨步。真正的骨骼行走需要接入带动画 GLB。
2. **BoneDry 是样张，不是自动绑骨**：BoneDry 0.2.0 能出参数化双足行走，但未打通「导入任意静态 GLB → 自动骨架/蒙皮 → 回导」流程；面板按钮只演示其原生 biped 样张。
3. **Sculta 不是角色雕刻工具**：它擅长硬表面实体建模（建筑/道具/器物），做不了有机角色高模、雕刻、厚涂；角色质量债仍在。
4. **Sculta 跑在 Node + WASM 上**：GitHub release 的 Windows 原生 exe（未压缩 1.83 MB）在本机网络下载失败，改用 npm 包 `sculta-3d@0.4.7`（WASM 1.7 MB + Node 包装）；需要 `C:\Program Files\nodejs\node.exe`（本机已有）。如后续网络可达可换原生 exe 并改 `sculta_cli_path`/调用方式。
5. **Jolteon 未接入**：GitHub 无 Release、本机无 Rust 工具链，未编译也未加功能。
6. **模型不自动进舞台**：新 4 件 GLB 只落 `assets/art/stage/models/` 与 manifest 登记；舞台画面仍用 `stage_world.gd` 程序化铺面，未替换（沿用 docs/22 边界）。
7. **没有重打插件 zip / 资源包 zip**：`dist/character-studio-v2.0.0.zip` 与 v0.2 资源包 zip 未重打；如果要把 v2.1.0 发给别人，需要重新打包并更新 `tools/package_character_studio.py`。
8. **外部工具许可**：Sculta 为 GPL-3.0，插件仅以独立进程/命令行方式调用，未把其代码并入 `addons/character_studio`；工具放在工程 `tools/` 下，随工程分发时需保留其许可证与来源说明。Hullyeah 双许可 MIT/Apache-2.0、BoneDry MIT 已随包自带 LICENSE。