# CharacterStudio · 国风 2.5D 工坊（v2.3.0）

Godot 4.8 编辑器插件：把角色动作工作台升级为 **角色工坊 / 舞台工坊 / 资源包·提示词（ArtPack）/ 建模·烘焙（Sculta + 3D→2D）** 四页签的国风 2.5D 美术生产工位；顶栏另有【工具自检】按钮。  
详细图文说明见仓库 `docs/21-国风2.5D工坊插件使用说明.md`；v2.2 任务书见 `docs/24-CharacterStudio-v2.2任务书-外部生态整合与规范化.md`。

## 装进任意 Godot 4.8 工程

1. 把本目录（`character_studio/`）整个拷进目标工程的 `addons/`；
2. 项目设置 → 插件 → 勾选 **CharacterStudio · 国风 2.5D 工坊**（Forward+ 后端推荐）；
3. 编辑器顶部主屏出现 **【国风 2.5D 工坊】**，或菜单 **项目 → 工具 → 国风 2.5D 工坊**；
4. 不依赖 C#/.NET；清空所有资源槽仍可生成主街舞台。外部工具（Node / Sculta / Hullyeah / BoneDry）不随 zip 分发，按 `THIRD_PARTY_NOTICES.md` 的路径放置后可在【工具自检】核对版本与 sha256。

## v2.3.0 新增（外部工具自动更新 + 统一适配器起步）

- **清单 schema 2（单一来源）**：`tools_manifest.json` 升 schema 2，保留旧字段 `required_version` / `sha256` / `license` / `source` 兼容 `CsToolLocator`；新增全局 `update`（默认模式 `notify`、`channel=stable`、`staging_root=res://tools/_staging`、`backup_root=res://tools/_backups`、`state_path=user://character_studio_tool_updates.json`）与每个工具的更新源 / 落位目录 / 命令契约。
  - `node`：`notify_only`（只提示，不自动安装）。
  - `sculta`：npm 包 `sculta-3d`，元数据 `https://registry.npmjs.org/sculta-3d/latest`，tgz 包，校验 `dist.shasum`（SHA-1）；落位 `tools/sculta/npm/node_modules/sculta-3d/`。
  - `hullyeah`：GitHub Release `wrong-nebula/hullyeah` 最新稳定版，资产规则 `^hullyeah-v.*-windows-x86_64\.zip$`，校验 GitHub `digest`（sha256）；落位 `tools/ecosystem/hullyeah/current/`，旧目录 `hullyeah-v0.4.0-windows-x86_64/` 保留兼容。
  - `bonedry`：GitHub Release `wrong-nebula/bonedry` 最新稳定版，资产规则 `^bonedry-windows-x86_64\.zip$`，校验 GitHub `digest`（sha256）；落位 `tools/ecosystem/bonedry/current/`，旧目录 `target/x86_64-pc-windows-msvc/release/` 保留兼容。
- **P0 纯解析层 `core/tool_manifest.gd`**：`CsToolManifest` 校验 schema 2，拒绝 draft / prerelease / 带 `-` 的预发布版本；按正则选 GitHub 资产并解析 `digest`、`size`；npm 解析 `version` / `tarball` / `shasum` / `integrity`；上游缺摘要时保留空摘要（后续拒绝自动安装）。
- **P1 更新核心 `core/tool_update_manager.gd`**：`CsToolUpdateManager` 不依赖 UI，流程为「检查更新（调用方喂上游 JSON）→ 用户确认 → 下载到 staging → 摘要校验 → 解包 → 对 staging 二进制做冒烟测试 → 备份当前版本 → 原子替换 → 替换后校验」，任一步失败不改动当前工具：
  - **更新模式**：`locked`（锁定不升级）/ `notify`（默认，提示后点按钮升级）/ `auto`（打开弹窗检查时自动逐个升级；不是后台常驻静默替换）。
  - **安全边界**：只接受 https 且命中 `allowed_hosts` 的下载地址；缺 sha256/shasum 摘要拒绝自动安装；zip 用 `ZIPReader`、tgz 用系统 `tar`；拒绝绝对路径 / 盘符 / `..` 路径穿越；单归档 ≤64MB、解压总量 ≤256MB、文件数 ≤5000。
  - **真实工具冒烟**：Sculta `box(0.2,0.2,0.2)` 导出并校验 GLB；Hullyeah 对随包 `sample_lantern.glb` 做 `weld()` 导出并检查 JSON `ok:true`；BoneDry 用 `biped_rig("hero", res=12)` 导出 GLB。
  - **备份与回滚**：替换前把旧版整目录复制到 `tools/_backups/<tool>/<版本>_<时间戳>/` 并写 `_cs_backup.json`；`rollback_last(tool_id)` 先对备份副本做冒烟再替换，成功后清除回滚标记；替换后版本不符会**自动回滚**。更新历史/最近检查/最近备份写入 `user://character_studio_tool_updates.json`（最多 50 条）。
- **P1 网络与界面**：`core/tool_update_net.gd`（HTTPRequest 协程封装 JSON 获取与文件下载）；`core/tool_update_dialog.gd`（工具自检弹窗升级：更新模式下拉、【检查更新】【升级所选】【回滚上一版】【复制诊断信息】、5 列工具表与详情区）。主壳 `workshop_root.gd` 原【工具自检】按钮改开该弹窗；旧 `CsToolLocator.diagnosis_text()` / `get_tool_diag_text()` 文本保持兼容。弹窗固定尺寸并关闭 `wrap_controls`，避免 Godot 自动换行 Label 最小尺寸与 Window 自适应循环把窗口撑高。
- **路径与调用链适配**：`CsToolLocator`、`ScultaBridge.hullyeah_path()/bonedry_path()`、`RoleRigBridge.bonedry_exe_abs()` 统一**优先 `current/`，缺失时回退旧 legacy 路径**；`CsToolLocator` 对已升级到高于旧基线版本的工具按版本匹配（sha 不再对比旧基线），保证升级后调用链与冒烟仍可用；旧版基线目录不自动删除。
- **P2 统一适配 / 任务配方起步**：新增 `core/tool_runtime.gd`（`CsToolRuntime`），收拢 4 个工具的定位/契约描述（阶段、许可、来源、更新方式、可用二进制），并提供 5 个任务配方入口：`sculta_eval` / `hullyeah_process` / `bonedry_rig` / `smoke_all` / `diagnostics`，委托现有 `ScultaBridge` / `CsToolUpdateManager`，不重写旧桥、不改面板。大面板 UI 拆分留待后续版本。
- **测试**：新增 `tests/tool_update_test.gd/.tscn`（1280×720 与 1920×1080 实窗均 **98 PASS / 0 FAIL**，EXIT=0，每轮 2 张实窗截图）；`compile_check` 34/34；旧 `v22_feature_test` 144 PASS / 1 FAIL（仅既有队列帧间隔性能断言，本轮 1561–1646 ms 对阈值 <1500 ms，未改阈值）；旧 `artpack_dir_test` 66 PASS / 0 FAIL；主工程回归 574 通过 / 0 失败 / 0 跳过；打包 `dist/character-studio-v2.3.0.zip`（311 文件，禁词扫描通过，不含 `tools/` 外部工具二进制）。
- **改造前快照**：工程外备份目录 `备份/2026-12-20_工具自动更新/` 与 E 盘同名备份（各 234 文件，含 v2.2.1 全量 addon、文档与打包脚本），两份 README 已登记用途/还原方式/“整个项目验收完成后整体删除”；本版只读/写入 staging、backup 与 user state，不覆盖旧 legacy 工具目录。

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
│   ├─ tool_locator.gd             Node/Sculta/Hullyeah/BoneDry 定位、版本、sha256 诊断（优先 current/）
│   ├─ tool_manifest.gd            v2.3 清单 schema 2 校验 / 版本比较 / npm 与 GitHub Release 解析
│   ├─ tool_update_manager.gd      v2.3 检查/校验/解包/冒烟/备份/替换/回滚核心（不依赖 UI）
│   ├─ tool_update_net.gd          v2.3 HTTPRequest 协程网络层
│   ├─ tool_update_dialog.gd       v2.3 工具自检 · 更新/回滚弹窗
│   ├─ tool_runtime.gd             v2.3 统一适配器契约 + 任务配方（委托旧桥）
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
python tools/package_character_studio.py        # 打 zip → dist/character-studio-v2.3.0.zip（读 plugin.cfg 版本）
godot --headless --path . --script res://addons/character_studio/tests/compile_check.gd
godot --path . --windowed --resolution 1920x1080 res://addons/character_studio/tests/tool_update_test.tscn -- --outdir res://build/stage_studio/v230_test_1920
godot --path . --windowed --resolution 1280x720 res://addons/character_studio/tests/tool_update_test.tscn -- --outdir res://build/stage_studio/v230_test
godot --path . --windowed --resolution 1920x1080 res://addons/character_studio/tests/artpack_dir_test.tscn
godot --path . --windowed --resolution 1280x720 --script res://addons/character_studio/tests/v22_feature_test.gd
godot --path . --windowed --resolution 1920x1080 res://addons/character_studio/tests/sculta_bake_capture.tscn
godot --path . --resolution 1920x1080 res://addons/character_studio/tests/workshop_ui_capture.tscn -- --mode ui
cmd /c tools\build-and-test.cmd
```

v2.3.0 实测（2026-12-20）：`compile_check` 34/34；`tool_update_test` 1280×720 与 1920×1080 均 **98 PASS / 0 FAIL**（EXIT=0），覆盖真实清单校验/解析、真实 4 工具只读自检、真实三工具冒烟、真实联网检查三更新源均最新、fixture 沙盒的锁定/sha256 不符/缺摘要/白名单外域名/zip-slip/冒烟失败/替换后版本不符自动回滚/zip 与 tgz 升级/备份/回滚/状态持久化/统一适配器配方与实窗截图；`artpack_dir_test` **66 PASS / 0 FAIL**（1280×720 复跑）。`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败为旧有队列主线程最大帧间隔断言：本轮 1646 / 1561 / 1639 ms 对阈值 <1500 ms；首轮另有两条旧 generator 版本断言随 2.3.0 同步更新，失败日志均保留未删）。  
v2.2.1 实测（2026-12-20）：`compile_check` 29/29；`artpack_dir_test.tscn` **66 PASS / 0 FAIL**（1920×1080 与 1280×720 均通过，EXIT=0），覆盖持久化迁移、统一树、目录新建/删除保护、提示词筛选与归入、包新建/移动、重启读回与测试数据清理，报告 `build/stage_studio/v221_test/v221_dir_report.txt` 与 6 张实窗截图。  
v2.2 实测（2026-12-20，AMD RX 6750 XT）：`compile_check` 29/29；`v22_feature_test` **145 PASS / 0 FAIL**，EXIT=0，队列 9 项（4 模板 + 1 坏 + 2 绑定 + 2 烘焙）16.08 s，成功 8 / 失败 1（隔离）/ 取消 0；旧 `sculta_bake_capture` 69 PASS / 0 FAIL；主工程回归 574 通过 / 0 失败 / 0 跳过；zip `dist/character-studio-v2.2.0.zip` 287 文件 / 16,593 KB。

## 如实限制

- 角色中模为**参数化图元**拼装（35k/38k 三角面），风格化手办/陶俑级，**不是写实高模**；BoneDry 自动蒙皮为通用双足人台，在 Q 版比例上的肩/袖/裙摆变形仍较粗，真正上线前需要人工挑帧或后续自研按部件权重。
- `style="pixel"` 目前是「低分辨率渲染 + 最近邻放大」的像素化，**未实现**调色板量化 / Bayer 抖动 / 描边 shader；`style="painted"` 为默认。
- 8192px 保护按「单格宽 × 单方向最大帧数」与「单格高 × 动作数」估算；超限直接拒绝导出并报出尺寸；4 向与 8 向分别输出各方向图集。
- 批量队列在首次加载新角色模型/首帧渲染时主线程仍有一次约 0.4–1.5 s 的加载卡顿（实测 1453 ms 为单次最大值），非逐帧冻结；未做到绝对零卡顿。
- 像素风/法线高光贴图导出（P2）、拖拽摆放 gizmo、Godot 运行时舞台、Blender 依赖不在本版范围。
- 外部工具自动更新如实边界：只采用 stable 通道且上游必须提供 sha256（GitHub）或 shasum（npm）；上游缺摘要会拒绝自动安装并提示手动升级；npm 摘要仅用 `dist.shasum`（SHA-1），不验证 `integrity` 的 sha512；`auto` 模式只在用户打开工具自检弹窗并检查时逐个升级，不是后台常驻守护进程；tgz 解包依赖系统 `tar`；升级备份只保留每个工具最近一版可回滚，更早备份不自动轮转；zip 中不包含第三方工具二进制。
- P2 只落地统一契约与任务配方入口（`CsToolRuntime`），旧面板内部实现尚未拆分；`auto` 模式未做无人值守后台定时检查。
- 主工程 `project.godot` 的插件开关/默认显示键若被 Godot 编辑器保存时删除，需补回 `window/stretch/aspect="keep"` 与 `window/handheld/orientation=0`（否则旧 C# 测试 573/574）。
- 备份目录（工程外的「备份」与 E 盘 `elin_backup`）不属于工程，整个项目验收完成后整体删除（见备份 README）。

## 版本

- v2.3.0（2026-12-20）：外部工具自动更新（清单 schema 2、检查更新、下载/校验/冒烟/备份/原子替换/回滚、真实联网自检、统一适配器契约与 5 个任务配方入口）；保持现有功能不精简，未做面板 UI 拆分。
- v2.2.1（2026-12-20）：ArtPack 统一目录（三子页共用一级/二级目录树、提示词归入目录、包移动、删除保护、持久化目录与旧库自动迁移）；只做统一目录，未精简资源槽/角色旧动作台/提示词编辑区/像素风/发布包。
- v2.2.0（2026-12-20）：BoneDry 真骨骼、真骨骼烘焙与 SpriteFrames 导出、参数/风格/8192 保护、批量队列、舞台模块库、资产历史回退、core 基础设施、工具自检、ArtPack 一二级目录、打包与文档。
- v2.1.0（2026-12-20）：Sculta 建模驱动、Hullyeah 碰撞壳、3D→2D 序列帧烘焙。
- 旧版沿革见 `CHANGELOG.md`。