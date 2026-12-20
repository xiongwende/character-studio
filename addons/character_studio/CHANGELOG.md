# CHANGELOG

## v2.2.1（2026-12-20）· ArtPack 统一目录（三子页共用一级/二级目录 + 持久化迁移）

- **统一目录侧栏**：`artpack/artpack_panel.gd` 改为左树 + 右三子页 HSplit；资源槽、资源包、提示词库共用一棵「全部目录 → 一级 → 二级 → 资源包」树。启动默认选根节点，提示词库不再被激活包的“未分组 / 示例”筛空；点 l1/l2/pack 三页联动。
- **提示词库目录化**：移除旧一级/二级下拉筛选，按左侧树范围过滤；新增【归入左侧选中目录】按钮与 `programmatic_move_card_to_dir` / `get_directory_state` / `get_visible_prompt_ids`；保存/收藏/归入按钮移出滚动区固定在编辑列底部；卡片目录字段保留手工编辑。
- **资源包与资源槽目录上下文**：资源包页顶部新增当前包所属目录标签；资源槽页顶部显示当前激活包与目录；新建空包/导入包/新配方卡按左侧选中目录落位（根节点回退未分组/默认），支持移动当前包到选中目录；目录树包+卡合并计数，有包或有卡拒删，空目录可删。
- **持久化与迁移**：`artpack/library_store.gd` 资源包库改存 `assets/art/character_studio_artpack/`（`library.json` + `packs/<id>/` + `.gdignore`），启动时从旧 `build/stage_studio/artpack/` 复制迁移一次；`artpack/prompt_store.gd` 用户提示词库改存同目录 `prompts_user.json`，从旧 `addons/character_studio/artpack/prompts/user/library.json` 复制迁移一次；旧文件保留不删可回退。
- **版本与测试**：`plugin.cfg` 升 `2.2.1`（唯一版本源），`sprite_baker.gd` 常量同步；`v22_feature_test.gd` 版本断言改读 `2.2.1`；新增 `tests/artpack_dir_test.gd/.tscn`，1920×1080 与 1280×720 实窗均 **66 PASS / 0 FAIL**（EXIT=0），6 张截图 `build/stage_studio/v221_test/`。
- **范围声明**：本版只完成统一目录；用户要求先不精简的 5 项（合并三套副本、收拢旧动作工作台、提示词编辑区减负、像素风补齐、发布包拆分）均未改动。

## v2.2.0（2026-12-20）· 外部生态整合（真骨骼 / SpriteFrames / 队列 / 模块库 / 历史）+ 规范化

- **WP1 真骨骼**：新增 `rig3d/role_rig_bridge.gd`，用 BoneDry 0.2.0 为阿禾、顾婶生成 `*_rigged.godot.glb`（20 骨骼，idle/walk/run clip）；烘焙器 `sprite_baker.gd` 自动发现 `AnimationPlayer`、逐帧 `seek(t, update=true)` 实拍，隐藏 BoneDry 蓝色模板人台并按中模 JSON 分桶还原材质配色；`manifest.json` 如实写 `motion_mode="rigged_skeletal_clips"`、`source="rigged_glb"`；静态源仍走旧程序化步态。
- **WP2/WP5 即用导出与参数**：输出 `<role>.tres`（SpriteFrames，`<动作>_<方向>` 动画名、AtlasTexture、fps/循环）、`<role>_preview.tscn`（AnimatedSprite2D）、`frames_meta.json`，写到 `assets/art/character_studio_bake/<role>/` 并同步副本到 `build/stage_studio/sprite_bake/<role>/`；新增单格预设/4-8 向/风格/逐动作帧数 fps/边距/超采样/相机俯仰/主光/auto-fit/use_rigged 参数、8192px 图集保护；`style="pixel"` 为自写低分辨率+最近邻像素化（未做调色板量化与抖动）。
- **WP3 批量队列**：`core/job_queue.gd` 串行执行建模（Sculta+Hullyeah+安装）、真骨骼绑定、烘焙；失败隔离、取消语义（当前项跑完即停）、逐项进度/耗时、结束写 `build/stage_studio/jobs/jobs_<时间戳>.json`。
- **WP4 舞台模块库**：`stage/module_library.gd` + `stage/presets/modules_default.json`，`StageWorld` 创建 `Modules` 分组加载 4 件 GLB（云溪铺面 / 青石牌坊 / 茶摊 / 红灯笼），支持逐项显隐、总开关、重载、碰撞场景或 AABB 兜底、缺件隔离；舞台面板和导出 PNG/`.tscn` 已接入。
- **WP6 历史与回退**：`core/model_history.gd`；舞台模型覆盖前快照旧 GLB 到 `build/stage_studio/model_history/<name>/<时间戳>.glb` 并写 `history.json`；每次烘焙前快照两个输出目录到 `build/stage_studio/bake_history/<role>/`；面板显示当前版/上一版读数（运动模式、风格、帧数、sha256 前 12 位等）并可回退上一版，回退后重写 Godot 图集 ctex。
- **WP7 规范化**：新增 `core/{paths,result,manifest_io,process_runner,tool_locator,model_history,job_queue}.gd`；`plugin.cfg` 升 `2.2.0` 并为唯一版本源（主壳与打包脚本读取）；新增 `tools_manifest.json`（外部工具版本/sha256 基线）与 `THIRD_PARTY_NOTICES.md`（Sculta GPL-3.0 外部进程、Hullyeah MIT/Apache-2.0、BoneDry MIT、Node.js；Godot Pixel Renderer 仅思路借鉴）；主壳顶栏新增【工具自检】只读诊断；ArtPack 资源包与提示词新增一级/二级目录管理与筛选。
- **WP8 打包与文档**：`tools/package_character_studio.py` 读取 `plugin.cfg`，包内附 docs/23、docs/24、NOTICES 并扫除盘符绝对路径；产出 `dist/character-studio-v2.2.0.zip`（287 文件 / 16,593 KB）；同步 README、docs/21、docs/12、项目文档.md、assets/art/stage/README.md。
- **验证**：`v22_feature_test.gd`（1280×720 实窗）**145 PASS / 0 FAIL**，EXIT=0，队列 9 项（4 建模+1 坏+2 绑定+2 烘焙）16.08 s，成功 8 / 失败 1 / 取消 0，帧间隔最大 1453 ms；`compile_check` 29/29；旧 `sculta_bake_capture` 69 PASS / 0 FAIL；主工程 `build-and-test.cmd` 574 通过 / 0 失败 / 0 跳过。
- **如实限制**：BoneDry 自动蒙皮在 Q 版比例上仍较粗；`pixel` 模式仅低分辨率最近邻，无调色板量化/抖动/描边；队列首次加载新角色模型仍有约 0.4–1.5 s 主线程卡顿；外部工具不随 zip 分发；法线/高光贴图导出与拖拽 gizmo 未做。

## v2.1.0（2026-12-20）· Sculta 建模驱动 + 3D→2D 序列帧烘焙

- 新增第 4 页签「建模·烘焙」（旧页签 0/1/2 索引不变）：
  - **Sculta 建模**：4 套 Sculta-Pipe 模板（云溪铺面 A / 檐下红灯笼 / 青石牌坊 / 云溪茶摊）可编辑 → `sculta eval --strict --scene` 生成 GLB + 预览 PNG；四视图（front/right/top/iso）；Hullyeah 网格整理（weld/fix_normals/decimate 3000/uv_pack/decompose）→ `_ready.glb` + Godot 碰撞 `_collision.tscn`（StaticBody3D + ConvexPolygonShape3D）；写入舞台模型槽并更新 manifest。
  - **3D→2D 烘焙**：独立透明底 SubViewport（576×864，3× 超采样）正交实拍角色四向 → 192×288 单格序列帧、`walk_preview.png`（4 向 × 6 帧）、四向图集 `down/up/left/right.png`、每动作横条、逐帧 PNG、`still.png`（576×864 透明静帧）、`manifest.json`（含每文件 sha256）。当前角色无骨骼，walk/run 为程序化步态位移（如实标注，不是骨骼动画）。
  - **BoneDry 骨骼行走样张（实验）**：一键调用 `biped_walk.bd` → 8 帧连环 PNG + 带 clip GLB；不是给现有中模自动蒙皮。
- 舞台模型：`assets/art/stage/models/model_shop.glb` 换成 Sculta 生成版（82 部件 / 2,976 三角面 / 20 材质 / 76,240 B / 全件水密）；新增 `festival_lantern.glb`、`stone_archway.glb`、`tea_stand.glb`；不自动替换舞台程序化铺面。
- 工具：`tools/sculta/npm/node_modules/sculta-3d`（Sculta 0.4.7，WASM，Node 运行，GPL-3.0 仅进程调用）、`tools/ecosystem/hullyeah/...`（0.4.0，MIT/Apache-2.0）、`tools/ecosystem/bonedry/...`（0.2.0，MIT）。Jolteon（MIT）无 Windows 预编译、本机无 Rust，本轮未接入。
- 测试：新增 `tests/sculta_bake_capture.gd/.tscn`（69 PASS / 0 FAIL，含 1920×1080 实窗截图 4 张）；`compile_check` 18/18；旧 UI/逻辑测试 0 失败；主工程回归 574/0/0（补回 `project.godot` 被编辑器删掉的 `window/stretch/aspect="keep"`、`window/handheld/orientation=0`）。
- 文档：`docs/23-Sculta驱动建模与3D转2D工坊任务卡.md`、`docs/21` 第八节、`docs/12` 第十五节、`assets/art/stage/README.md`、`项目文档.md` 第 15 节。

## v2.0.0（2026-12-19）· CharacterStudio · 国风 2.5D 工坊

- 插件升级为三页签：**角色工坊 / 舞台工坊 / 资源包·提示词（ArtPack）**，自建深色主题与共用状态栏。
- 角色工坊：保留旧动作工作台全部能力（4× 居中预览）；新增独立 `SubViewport` 3D 预览——阿禾 `35,215` 面 / 顾婶 `38,489` 面中模 JSON 桥、外部 GLB 槽优先、三档光照（晨光/暮光/夜灯）、三档背景（宣纸/舞台灰/中性暗）、拖拽旋转、滚轮缩放、右键重置、数据来源/面数/材质槽/耗时。
- 舞台工坊：新增 3D 云溪主街（固定种子 `20261219`、正交斜俯视）：青石板/土路草坡、溪水双拱桥、四组白墙黛瓦铺面（牌匾/灯笼/幌子）、牌坊、柳竹松/石/远山云雾、两位纸片人、浮尘/落叶/雨丝、前景柳枝；三套光照预设 `morning` 晨雾 / `dusk` 黄昏 / `rain_night` 雨夜；相机/光照参数、内容显示开关、种子重排、预设 JSON 保存/加载、1920×1080 PNG 导出、保存自动重建的 `.tscn`（`@export scene_setup`）。
- ArtPack：资源槽页（21 槽、状态摘要、1×1 + 3×3 平铺 + PBR 材质球、PNG/GLB 导入与清空、规格警告/损坏拒绝）；资源包页（`pack.json`、校验日志、`.guofengpack.zip` 导入导出、坏包路径穿越/sha256/缺文件拒绝且不改现状、还原默认示例包）；提示词库页（9 张内置国风 2.5D 配方卡、筛选/收藏/编辑/变量表单/四段渲染/复制中文英文正负向/导出 Markdown 与 JSON）。
- 新增工具与资产：`tools/rig_gen.py export-mesh <role|all>` 导出中模 JSON；`artpack/tools/gen_artpack_data.py` 生成 9 卡、示例包 `guofeng_base_v0_1.guofengpack.zip` 与示例 GLB `sample_lantern.glb`（880 tris）。
- 测试与基准：`tests/compile_check.gd`（15/15）、`tests/workshop_ui_capture.gd`（ui 模式 10 张 1920×1080 截图 + logic 模式全 PASS）、`tests/stage_perf.gd`（独立 1080p：339.6/336.0/328.7 FPS，10,518 tris / 42 网格 / 10 灯笼点光）、`tests/stage_capture.gd`、`tests/role3d_capture.gd`。
- 如实限制：角色中模为参数化图元手办/陶俑级，不是写实高模；舞台为程序化样板（远山/地面硬边、云形偏硬、纸片人旧立绘）；`water` 槽由 shader 接管，`model_shop` 不自动替换铺面；主工程运行时未接入 3D 舞台。

## v1.0.0（2026-12-19）

- 自研中模 3D 造像工坊：参数化中模网格（3–10 万三角面 / 人）+ 11 种材质卡 + 12 组国风色板 + 12 套服制 / 8 种冠帽 / 12 种手持物。
- 自研 numpy 软光栅内核：Z-buffer G-buffer、三阶国画设色、shadow map + PCF/PCSS、SSAO 近似、冷青轮廓光、双层墨线、辉光、3×SSAA。
- 新命令：render3d / npc all / batch --count 50 --seed 1 / preview <seed> / check3d / roles。
- 产物：192×288 四向 20 动作精灵表、768×960 半身立绘×4 表情、192×192 头像方图、manifest（含 sha256）。
- 18 张角色卡（阿禾样板 + 16 位 NPC + 煞气示例）；随机约束引擎（同种子可复现，8% 煞气变体）。
- 打包自包含 rig-gen（只需 Python 3 + numpy），不依赖主工程与 Godot 运行时。

## v0.2.0（2026-12-18）

- 模板 schema v2（v0.2 加厚版）：袍身 20px / 宽袖 7px 带袖口 / 袍摆 22px / 3px 腰带 + 垂穗 / 前襟交领。
- 走步时袍摆随步轻摆；阿禾四向精灵表按 v0.2 重烘焙。

## v0.1.0（2026-12-18）

- 模板 schema v1（64×96 · 锚点 (32,90) · ≤10 部件 · 4 向 · 20 动作）。
- 0 号角色阿禾：核心 9 + 生活 7 + 情绪 4，四向 216 帧。
- 编辑器插件面板（播放 / 单步 / 变速 / 锚点脚圈 / 校验报告）。
- 独立预览工程（`--headless -- --check` 可直接验模板）。
- rig-gen 命令行（幂等出图 + manifest）。