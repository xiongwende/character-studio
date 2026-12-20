# CharacterStudio · 国风 2.5D 工坊（v2.2.1）

Godot 4.8 编辑器插件：把角色动作工作台升级为 **角色工坊 / 舞台工坊 / 资源包·提示词（ArtPack）/ 建模·烘焙（Sculta + 3D→2D）** 四页签的国风 2.5D 美术生产工位；顶栏另有【工具自检】按钮。  
详细图文说明见仓库 `docs/21-国风2.5D工坊插件使用说明.md`；v2.2 任务书见 `docs/24-CharacterStudio-v2.2任务书-外部生态整合与规范化.md`。

## 装进任意 Godot 4.8 工程

1. 把本目录（`character_studio/`）整个拷进目标工程的 `addons/`；
2. 项目设置 → 插件 → 勾选 **CharacterStudio · 国风 2.5D 工坊**（Forward+ 后端推荐）；
3. 编辑器顶部主屏出现 **【国风 2.5D 工坊】**，或菜单 **项目 → 工具 → 国风 2.5D 工坊**；
4. 不依赖 C#/.NET；清空所有资源槽仍可生成主街舞台。外部工具（Node / Sculta / Hullyeah / BoneDry）不随 zip 分发，按 `THIRD_PARTY_NOTICES.md` 的路径放置后可在【工具自检】核对版本与 sha256。

## v2.2.1 新增（ArtPack 统一目录）

- **三子页共用一棵一级/二级目录树**：ArtPack 顶部只保留一棵「全部目录 / 一级目录（游戏·项目）/ 二级目录（场景·角色·版本）/ 资源包」树，**资源槽、资源包、提示词库**三个子页都看得到并跟随选择；启动默认停在「全部目录」根节点，提示词库不会被激活包的目录筛空。
- **提示词库按目录管理**：去掉旧的两个下拉筛选，改为跟随左侧树；提供【归入左侧选中目录】按钮（保存/收藏/归入按钮固定在编辑列底部，不需滚到底）；卡片的一级/二级目录字段仍可手工编辑。资源包按左侧选中目录新建/导入，支持【移动当前包到此目录】；树节点合并统计「包数·卡数」，目录里有包或提示词卡时拒删，只剩默认目录不可删。
- **目录上下文三页可见**：资源槽页顶部显示当前激活包与所属目录；资源包页顶部显示当前包在统一目录中的位置；提示词页左上显示当前目录筛选范围。
- **数据迁出临时目录**：资源包库与用户提示词库改存到工程持久化目录 `assets/art/character_studio_artpack/`（`library.json`、`packs/<id>/`、`prompts_user.json`，带 `.gdignore` 避免 Godot 当资产导入）；首次打开自动从旧 `build/stage_studio/artpack/` 与 `addons/character_studio/artpack/prompts/user/library.json` **复制迁移一次**，旧文件保留不动可回退。
- **测试**：新增 `tests/artpack_dir_test.gd/.tscn`，实窗 **66 PASS / 0 FAIL**（1920×1080 与 1280×720 均通过），6 张实窗截图 `build/stage_studio/v221_test/`；发布包 `dist/character-studio-v2.2.1.zip` 302 文件 / 16,768 KB（禁词扫描通过）。

## v2.2.0 新增（外部生态整合 + 规范化）

- **真骨骼绑定与真骨骼烘焙**：用本机 BoneDry 0.2.0 给阿禾、顾婶的中模绑定 20 骨骼人台并导出 `*_rigged.godot.glb`（含 idle / walk / run clip）；烘焙器自动发现 `AnimationPlayer`、逐帧 `seek` 实拍，`manifest.json` 如实写 `motion_mode="rigged_skeletal_clips"`、`source="rigged_glb"`；无骨骼 GLB/中模仍走旧的程序化步态，不混写。
- **Godot 即用导出**：`<role>.tres`（`SpriteFrames`，动画名 `<动作>_<方向>`，`walk_down` 6 帧 / 8fps / 循环）、`<role>_preview.tscn`（`AnimatedSprite2D`）、`frames_meta.json`；保留旧的 `down/up/left/right.png`、横条、逐帧、`still.png`、`walk_preview.png`。
- **烘焙参数与可选风格**：单格 standard 192×288 / high 256×384 / small 128×192、4/8 方向、painted/pixel、逐动作帧数与 fps、边距、超采样 1–4、相机俯仰、主光方位/高度、Auto-fit、是否使用真骨骼；8192px 图集上限保护（超限拒绝并报尺寸）。
- **批量任务队列**：串行执行「建模+Hullyeah+安装 / 真骨骼绑定 / 烘焙」，逐项状态、进度、耗时；单项失败不影响后续；结束落盘 `build/stage_studio/jobs/jobs_<时间戳>.json`；取消=当前项跑完后停止。
- **舞台模块库**：`stage/module_library.gd` + `stage/presets/modules_default.json`，舞台 `Modules` 分组按预设放置 4 件 GLB（云溪铺面、青石牌坊、茶摊、红灯笼），面板可单独显隐、重载、总开关；铺面优先用碰撞场景，其余 AABB 盒兜底，缺件隔离并回退原有程序化舞台；导出 PNG/`.tscn` 含已启用模块。
- **资产历史与回退**：舞台模型覆盖前把旧 GLB 备份到 `build/stage_studio/model_history/<name>/<时间戳>.glb` 并写 `history.json`；烘焙前快照两个输出目录；面板显示当前版 vs 上一版读数与 sha256 前 12 位，可一键【回退上一版】（只动插件产物，不碰工程备份）。
- **规范化 / 模块化**：新增 `core/`（`paths`、`result`、`manifest_io`、`process_runner`、`tool_locator`、`model_history`、`job_queue`、`ctex_writer`）；`plugin.cfg` 为唯一版本源；`tools_manifest.json` 记录外部工具版本与 sha256 基线；`THIRD_PARTY_NOTICES.md` 列明外部进程工具 / 思路借鉴 / 自研边界。
- **ArtPack 一二级目录**：资源包页左侧按「一级目录（项目）/ 二级目录（资源包）」树管理，提示词库卡片带一级/二级目录字段并可筛选，便于按游戏或批次分开存放。

## 四个页签

- **角色工坊**：角色/动作树、四向播放、单步、0.25×–2× 变速、锚点脚圈、模板校验、复制命令；右侧 3D 预览（阿禾 `35,215` 面 / 顾婶 `38,489` 面参数化中模 JSON 桥）、三档光照（晨光/暮光/夜灯）、三档背景、拖拽旋转、滚轮缩放、右键重置、外部 GLB 槽优先。
- **舞台工坊**：云溪主街 3D 舞台（固定种子 `20261219`；正交斜俯视）、三套预设 `morning` / `dusk` / `rain_night`、参数滑杆、内容开关（含【舞台模块】GLB 总开关与逐项模块开关）、种子重排、预设 JSON 保存/加载、导出 1920×1080 PNG、保存自动重建的 `.tscn`、预算读数。
- **资源包 · 提示词（ArtPack）**：左侧为三个子页共用的统一一级/二级目录树；
  - **资源槽**：顶部显示当前激活包与所属目录；21 个槽位，1×1 原图 + 3×3 平铺 + PBR 材质球；导入 PNG/GLB 校验、清空、重新校验、登记入包；不合规黄字警告、损坏文件拒绝并回退兜底。
  - **资源包**：顶部显示当前包所属目录；`pack.json` 清单（files 的路径/类型/大小或面数/sha256、slots 绑定）；新建/保存/校验/导出导入 `.guofengpack.zip`/还原默认；新建与导入按左侧选中目录落位，可把当前包移动到选中目录；坏包（路径穿越、sha256 不符、缺文件）拒绝且不改现有槽位。
  - **提示词库**：内置 9 张国风 2.5D 配方卡，按左侧统一目录筛选/归入；类型/收藏/关键词筛选；字段编辑与变量表单、四段提示词渲染、复制中英文正负向、导出 Markdown/JSON、参考图/结果图槽位。
- **建模·烘焙**：
  - **Sculta 建模**：4 套 `.sculta` 模板（云溪铺面 A / 檐下红灯笼 / 青石牌坊 / 云溪茶摊）→ Sculta 0.4.7 CLI 生成 GLB + PNG；四视图 `front/right/top/iso`；Hullyeah 网格整理 + 碰撞壳（`_ready.glb` / `_collision.tscn` / `_hull.png`）；写入舞台模型槽前自动快照旧模型，面板显示模型历史并可回退。
  - **3D→2D 烘焙**：透明底 SubViewport 正交实拍，默认 192×288 单格、4 向、painted、idle 4f@6fps / walk 6f@8fps / run 6f@12fps；输出到 `build/stage_studio/sprite_bake/<role>/` 与 `assets/art/character_studio_bake/<role>/`（`.tres` / `_preview.tscn` / `frames_meta.json` / 图集 PNG + ctex）；面板有参数控件、真骨骼绑定按钮、烘焙历史对比与回退。

## 目录

```
addons/character_studio/
├─ plugin.cfg / plugin.gd          插件入口（主屏 + 工具菜单）；plugin.cfg 为唯一版本源
├─ workshop_root.gd                四页签外壳、主题、角色 3D 预览页、工具自检入口
├─ core/                           v2.2 基础设施（不含 UI）
│   ├─ paths.gd                    路径与插件版本读取
│   ├─ result.gd                   统一返回结构 {ok, code, message, data, log}
│   ├─ manifest_io.gd              原子写、JSON、sha256
│   ├─ process_runner.gd           同步 / 后台线程子进程执行
│   ├─ tool_locator.gd             Node/Sculta/Hullyeah/BoneDry 定位、版本、sha256 诊断
│   ├─ model_history.gd            舞台模型与烘焙快照 / 对比 / 回退
│   ├─ job_queue.gd                串行批量队列 + 报告落盘
│   └─ ctex_writer.gd              无损 PNG→ctex 写入
├─ rig3d/role_rig_bridge.gd        BoneDry 真骨骼绑定（脚本生成、异步准备/收尾）
├─ sculta/                         Sculta 建模桥 + 建模/烘焙面板 + templates/*.sculta、biped_walk.bd
├─ bake3d/sprite_baker.gd          3D→2D 实拍烘焙器（真骨骼/程序化、参数、SpriteFrames 导出）
├─ studio_panel.gd                 旧角色动作工作台（4× 居中）
├─ roles/ templates/ sheets/       角色/模板/随包示例图集
├─ role3d/                         角色 3D 预览（role_preview、mesh_bridge、shader）
├─ stage/
│   ├─ stage_panel.gd              舞台工坊 UI（含模块开关）
│   ├─ stage_world.gd              云溪主街生成/重建 + Modules 分组
│   ├─ module_library.gd           v2.2 舞台 GLB 模块加载/显隐/物理/缺件隔离
│   ├─ stage_lighting.gd           三套光照/后处理/粒子
│   ├─ stage_materials.gd          材质与槽位兜底
│   ├─ preset_store.gd             预设 JSON 存取
│   ├─ presets/                    三套光照预设 + modules_default.json
│   └─ shaders/ textures/ signs/ samples/
├─ artpack/                        资源包·提示词（统一一二级目录 / 持久化迁移 / pack.json / 配方卡 / 工具）
├─ THIRD_PARTY_NOTICES.md / tools_manifest.json
└─ tests/                          compile_check / v22_feature_test / sculta_bake_capture / workshop_ui_capture / ...
```

## 命令与测试（工程根目录执行）

```powershell
python tools/package_character_studio.py        # 打 zip → dist/character-studio-v2.2.1.zip（读 plugin.cfg 版本）
godot --headless --path . --script res://addons/character_studio/tests/compile_check.gd
godot --path . --windowed --resolution 1920x1080 res://addons/character_studio/tests/artpack_dir_test.tscn
godot --path . --windowed --resolution 1280x720 --script res://addons/character_studio/tests/v22_feature_test.gd
godot --path . --windowed --resolution 1920x1080 res://addons/character_studio/tests/sculta_bake_capture.tscn
godot --path . --resolution 1920x1080 res://addons/character_studio/tests/workshop_ui_capture.tscn -- --mode ui
cmd /c tools\build-and-test.cmd
```

v2.2.1 实测（2026-12-20）：`compile_check` 29/29；`artpack_dir_test.tscn` **66 PASS / 0 FAIL**（1920×1080 与 1280×720 均通过，EXIT=0），覆盖持久化迁移、统一树、目录新建/删除保护、提示词筛选与归入、包新建/移动、重启读回与测试数据清理，报告 `build/stage_studio/v221_test/v221_dir_report.txt` 与 6 张实窗截图。  
v2.2 实测（2026-12-20，AMD RX 6750 XT）：`compile_check` 29/29；`v22_feature_test` **145 PASS / 0 FAIL**，EXIT=0，队列 9 项（4 模板 + 1 坏 + 2 绑定 + 2 烘焙）16.08 s，成功 8 / 失败 1（隔离）/ 取消 0；旧 `sculta_bake_capture` 69 PASS / 0 FAIL；主工程回归 574 通过 / 0 失败 / 0 跳过；zip `dist/character-studio-v2.2.0.zip` 287 文件 / 16,593 KB。

## 如实限制

- 角色中模为**参数化图元**拼装（35k/38k 三角面），风格化手办/陶俑级，**不是写实高模**；BoneDry 自动蒙皮为通用双足人台，在 Q 版比例上的肩/袖/裙摆变形仍较粗，真正上线前需要人工挑帧或后续自研按部件权重。
- `style="pixel"` 目前是「低分辨率渲染 + 最近邻放大」的像素化，**未实现**调色板量化 / Bayer 抖动 / 描边 shader；`style="painted"` 为默认。
- 8192px 保护按「单格宽 × 单方向最大帧数」与「单格高 × 动作数」估算；超限直接拒绝导出并报出尺寸；4 向与 8 向分别输出各方向图集。
- 批量队列在首次加载新角色模型/首帧渲染时主线程仍有一次约 0.4–1.5 s 的加载卡顿（实测 1453 ms 为单次最大值），非逐帧冻结；未做到绝对零卡顿。
- 像素风/法线高光贴图导出（P2）、拖拽摆放 gizmo、Godot 运行时舞台、Blender 依赖不在本版范围。
- 主工程 `project.godot` 的插件开关/默认显示键若被 Godot 编辑器保存时删除，需补回 `window/stretch/aspect="keep"` 与 `window/handheld/orientation=0`（否则旧 C# 测试 573/574）。
- 备份目录（工程外的「备份」与 E 盘 `elin_backup`）不属于工程，整个项目验收完成后整体删除（见备份 README）。

## 版本

- v2.2.1（2026-12-20）：ArtPack 统一目录（三子页共用一级/二级目录树、提示词归入目录、包移动、删除保护、持久化目录与旧库自动迁移）；只做统一目录，未精简资源槽/角色旧动作台/提示词编辑区/像素风/发布包。
- v2.2.0（2026-12-20）：BoneDry 真骨骼、真骨骼烘焙与 SpriteFrames 导出、参数/风格/8192 保护、批量队列、舞台模块库、资产历史回退、core 基础设施、工具自检、ArtPack 一二级目录、打包与文档。
- v2.1.0（2026-12-20）：Sculta 建模驱动、Hullyeah 碰撞壳、3D→2D 序列帧烘焙。
- 旧版沿革见 `CHANGELOG.md`。