# CHANGELOG

## v2.9.1（2026-12-21）· v2.9.0 全量修复与收口（v3.0/v3.1 试点闭环）

修复 v2.9.0 复查发现的 P0/P1/P2 缺陷，并把 v3.0/v3.1 从“只有数据层/计划”补到可操作闭环；旧 R1/R2 存档、默认导出与旧断言不放宽，旧证据/旧日志不覆盖。

- **P0**：`character_shadow.gd` 多页影子每页各存 `tex`，`_draw` 按帧经 `active_shadow_page()` 取对应页纹理与 region；`portrait_composer.gd` 小图层默认按原尺寸+offset 合成（`fit_canvas=true` 才缩放整画布），`export_package` 复制 `fallback_image` 进包并检查 `preview.png`（manifest 增 `preview_saved`）；`paperdoll_panel.gd` 静态导出用当前风格/表情/影子且开“导影”时写 `shadow/<方向>.png`，批量状态栏条件与真实导出一致；`toon_preset.gd` shader 增加 `use_alpha/ALPHA=texel.a`，透明贴图保留 alpha 且不画反壳描边。
- **P1**：`role_library.gd` 整体重写为真实 GLB 校验（网格/蒙皮/骨骼/动画/材质/贴图/透明/三角面/包围盒高度），支持 `height_m`、Mixamo/任意前缀骨名映射、路径穿越与脚本字段拦截、`invalid` 原因；`assembly_spec.gd` 夹紧写 warning、`validate()` 跑 `fit_compatible` 并记 `fit_scale`；新增 `assembly_mount.gd` 实际挂载/染色/挂骨，缺件 block 整份清单并回退底模；`sprite_baker.gd` 接入外部高度、材质缺失统计与 `assembly_path`/自动发现 `assembly.json`；Sculta 新增【刷新角色库】与未通过原因展示、完整检查器「组装清单（可选）」输入与 `set_bake_options({"assembly_path": ...})`；`v22_feature_test.gd` 三处版本断言同步 2.9.1。
- **P2**：新增 `character_runtime_demo.gd`（导出目录加载/方向动作/影子开关）、`characters/example_lowpoly/`（自制几何低模 CC0，仅验证流程）、`portrait2d/portrait_panel.gd`（载入/表情口型眨眼/预览/导出）、`AUTHOR_GUIDE.md`（2D 部件、3D GLB 与组装、立绘分层、许可隐私、FAQ），打包脚本纳入 `AUTHOR_GUIDE.md`。
- **实测**：`compile_check` 82/0；`character_studio_v291_fix_test` 72/0；`v29` 81/0、`v30_assembly` 34/0、`v31_portrait` 33/0；R1 六套 `determinism 26/0、formula 63/0、guard 42/0、leg 26/0、part_rules 46/0、schema 43/0`；R2 `formula 61/0、motion 43/0、export 76/0、head_render 9/0`；真窗 `r2_ui` 1280/1920 均 64/0、`r1_ui` 1280/1920 均 95/0；`v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 118/0、`v26_vector3d` 93/0、`v22_feature_test` 145/0；示例低模真窗烘焙与组装自动挂载探针 `ok1=true ok2=true`。日志：`build/stage_studio/character_studio_v3/v291_logs/`。
- **如实边界**：`artpack_dir_test` 真窗交互等待、`tool_update_test` 依赖联网，未纳入本轮通过结论（沿用旧结论，边界见下）；v3.0/v3.1 仍为试点；示例低模仅验证流程；外部 3D 模型/贴图/立绘素材需自备并遵守许可。
## v2.9.0（2026-12-21）· v2.9 统一底座 + v3.0 3D 生产线起步 + v3.1 立绘分层试点

按《CharacterStudio v3.0 全面升级计划书》D1–D8 默认项推进：v2.9 底座全做；v3.0 做外部 3D 角色库、三渲二、扩展动作与组装协议；v3.1 做 2D 立绘分层试点。旧 R1/R2 存档、默认导出 34 文件与旧图集尺寸/耗时不回退，不改游戏源码与旧 NPC 素材。

- **立即可见 bug 修复**：短发/盘发侧视后脑与后颈由底层发片覆盖（`_draw_hair_side_back`，限制在 x≤-0.62R 的脸后安全带，不侵入脸颊/眼周）；腰带正面腰结+长垂带、背面镜像到另一侧+短垂带+后腰压线/中缝（不再正背同一条腰带）；`Image.save_png` 在资源扫描瞬间偶发失败时改走 `save_png_to_buffer()+FileAccess` 兜底。
- **CharacterSpec v2**：`schema_version=2/spec_version=2`，新增 `character_id/meta/render/export/shadow/portrait/license` 扩展段与类型校验；`state_hash` 仍只算旧核心字段（旧指纹不变），新增 `spec_hash` 覆盖扩展段且排除时间戳/本机路径；schema=1 旧档读入保留标记并自动补默认扩展段。
- **影子模块**：新增 `paperdoll/shadow/shadow_spec.gd` 与 `shadow_renderer.gd`：默认矢量椭圆、四向锚点 (96,270)、192×288 透明底，按动作覆写半径/透明度（负重加宽、拄拐收窄、受伤略窄、行走随帧呼吸）；合成时先影后人；可独立导出 `shadow/<dir>.png`（多页带 `_pNN`）；运行时 `CharacterShadow` 优先读独立影子页，缺页按 ShadowSpec 实时缓存回退。**注意：随机人物工坊 UI 默认只开“影子预览”，独立影子层导出默认关闭（保留旧 UI 测试 238 文件精确断言）；需要独立影子层时在界面点开【导影】，或用 API `shadow=true`**。
- **帧率/图集/导出**：5 档帧率预设 `classic_8(8fps)/smooth_12(12)/cinematic_24(24)/film_30(30)/ultra_60(60)`；`pose_at` 对非 6 帧关键姿态做线性插值（修掉 12 帧只是重复 6 帧的旧行为）；导出支持 `preset/fps/frames/scale(1–6)/supersample(1–3)/style_preset/expression/shadow/max_atlas_edge`；预检拒坏角色；单页超 `max_atlas_edge` 自动按帧段拆页 `sheets/<dir>_pNN.png` 与 `all_directions_pNN.png`，meta 增加 `atlas_pages`，SpriteFrames 跨页 ExtResource 仍可播放；`classic_8` 默认仍 34 文件、旧 meta 字段与文件名兼容。
- **2D 风格/表情**：`style_preset.gd` 提供 `xuanzhi`（默认逐像素不变）/`ink_light`/`clean_cartoon`/`plain_low`；`expression_library.gd` 7 表情（neutral/smile/sad/angry/surprised/pain/shy）映射眼眉嘴与 `fx_none/blush/sweat/anger` 槽；表情作为人工审过的离散预设可用到硬区间以拉开差异，仍不写回角色参数、不越过硬区间；`parts.json` 新增 `fx_sweat/fx_anger`（登记部件 171→173、主件 92→94）。
- **3D 外部角色库 + 三渲二 + 扩展动作**：`bake3d/role_library.gd` 定义契约 v1（`<root>/<id>/character.json + GLB`，校验必填、GLB 头、80MB 上限、scale 0.2–5、Y-up、禁用 script/exec、许可缺失警告、严格模式拦截）；`toon_preset.gd` 提供 pbr 默认不改材质、国风平涂/柔和纸感/清晰描边（分阶光照 + 反壳描边）；`sprite_baker.gd` 接入外部角色优先加载、`actions.clip` 映射、三渲二与 manifest/credits；烘焙面板新增「三渲二」下拉并自动扫描角色库；`ACTIONS` 增加受伤跛行/捂伤/负重/拄拐/抬手 5 个同名动作（UI 默认只勾 idle/walk/run，旧默认图集/耗时不变）。真窗实测外部 GLB + `guofeng_flat` 烘焙成功（`v29_ext_bake`、`v29_ext_bake_pbr/toon`）。
- **3D 组装协议（v3.0 起步）**：新增 `bake3d/assembly_spec.gd`：底模 + 发/衣/鞋/配饰清单、参数区间适配、冲突/依赖拦截、参数级穿模预警（负余量拦截、偏紧/过厚/长摆紧腿 warning，明示不替代逐顶点几何检测）、确定性随机组装、`clone_with_palette` 换色不重烘、按 z_layer 输出挂载计划；**不含 3D 美术部件模型包与逐顶点碰撞实测**。
- **运行时组件**：新增 `character_runtime/character_sprite.gd`（加载导出目录/多动作目录、播放/方向/速度/影子开关、缺动作 idle→stand→首个可用回退与 `last_error`）与 `character_shadow.gd`（独立影子页优先 + 实时回退）。
- **2D 立绘分层试点（v3.1 起步）**：新增 `portrait2d/portrait_spec.gd` 与 `portrait_composer.gd`：`portrait.json + layers/*.png` 协议、分组/画布/锚点/表情/口型/眨眼状态解析、PNG 叠层合成、缺层跳过与全缺回退 `fallback_image`、严格模式、眨眼/口型序列、分层包导出（portrait.json/layers/preview.png/credits.txt/manifest.json）；**是分层 PNG 合成试点，不是自动 Live2D/3D 三渲二立绘生成器，也不含自动绑骨**。
- **实测（2026-12-21）**：`plugin.cfg` 升 **2.9.0**；`compile_check` 79/0；`character_studio_v29_test` 81/0；`character_studio_v30_assembly_test` 34/0；`character_studio_v31_portrait_test` 33/0；R1 六套 `schema 43/0、guard 42/0、formula 63/0、leg 26/0、part_rules 46/0、determinism 26/0`；R2 `formula 61/0、motion 43/0、export 76/0、head_render 9/0`；真窗 `r2_ui` 1280×720 与 1920×1080 均 64/0；`r1_ui` 1280/1920 均 95/0；旧回归 `v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 118/0、`v26_vector3d` 93/0、`v22_feature_test` 145/0（本次性能断言通过，阈值未改）。日志：`build/stage_studio/character_studio_v3/logs/`；证据：`build/stage_studio/character_studio_v3/v29_test/`、`v29_ext_bake*/`、`v31_portrait_test/`。`artpack_dir_test`、`tool_update_test` 本轮未复跑（前者交互等待、后者依赖联网），旧结论沿用 v2.8.2。
- **如实边界**：3D 主力生产线仍是“外部 GLB + 现有自动绑定 + 三渲二烘焙 + 组装协议”，**没有内置 3D 发型/服装/鞋配饰模型资产库**；3D 逐顶点几何穿模/自动绑骨与 Blender/VRoid 资产接入未做；2D 立绘自动生成、PSD 解析、Inochi2D/iki/LivePortrait 实测未做；独立影子层在随机人物 UI 默认关闭导出（见上）；旧性能断言未放宽。

## v2.8.2（2026-12-20）· 随机人物工坊 R2.8.2：头部四向渲染全面修复（发型/帽子/发饰/胡须）

在 v2.8.1 基础上修用户反馈的“辫子/发条跑到头前面、左右侧面头饰和头发不显示”，对头、头发、帽子、发饰、胡须的所有方向做一次全面核对；不改游戏源码与旧 NPC 素材、不删旧能力、不改公式/存档/导出格式。

- **根因：style 字段名不匹配**（`paperdoll/render/character_renderer.gd`）：`parts.json` 的 `style` 是短名（`low_bun/high_bun/long/short_tied/scholar_bun/bald`、`none/douli/headwrap/scholar_scarf/straw`、`none/pin/ribbon`），渲染器却拿完整部件 id（`hair_low_bun`、`hat_douli`、`hair_ornament_pin`、`hat_none`）比较。结果 6 种发型全部退化成同一个普通发盖、4 种帽子全部不画、所有发饰不画（`_slot_style("hat")` 返回 `"none"`，与 `"hat_none"` 不等，发饰 early return）。现已统一改为短 style 名并修 `_slot_style` fallback。
- **前挂发条与书生巾飘带**：删除 `_draw_hair_front_side` 中 `hair_long` 在脸后/耳前/胸前额外画的 `long_hair` 发条（披发长发保留在身后 `_draw_hair_long_side`）；书生巾正面不再从脸两侧垂下两条长飘带（看起来像前辫），改为仅背面/侧面在脑后显示飘带，并删除 `_draw_hair_back_up` 中重复绘制。
- **发饰挂点与空引用**：修 `_draw_hair_ornament` 木簪分支对不存在的 `col["wood"]` 的空引用（改 `ctx["wood"]`）；`short_tied` 成人的 side/up/down 发饰对齐顶髻圆心，披发背面发饰落在发顶内侧，高低髻/低发髻保持贴合。
- **斗笠侧视轮廓**：原侧视多边形缺右半帽檐点呈斜三角/纸船状，改为对称锥形轮廓（尖顶 + 左右帽檐 + 帽檐线/帽骨线对齐）。
- **胡茬可见性**：软件光栅器 `VectorCanvas._span` 对不透明底上的半透明填充直接跳过（`da >= 255: continue`），导致半透明胡茬点全被吞；`_draw_beard_down/_draw_beard_side` 的 stubble 改用调淡后的实色点，正面与左右侧视均可见，背面不穿到后脑。
- **新增专项回归** `tests/paperdoll_r2_head_render_test.gd`（**9 PASS / 0 FAIL**，宣纸底证据在 `build/stage_studio/paperdoll_test/r2/head_audit/`）：6 发型 × 4 向两两可区分（最小像素差 57）；披发左右侧视耳前/颈前发色占比 0.013/0.000（<0.08）、脑后长发 0.982/0.971（>0.50）；4 帽子 × 合法发型 × 4 向 76 次检查最小差 235；木簪/布带 × 非光头 × 4 向 40 次检查最小差 20；书生巾正面头区差 410/肩下区差 0，背/左/右差 785/633/633；5 种胡须 × 4 向最小差 11；7 动作 × 6 帧 × 4 向 × 4 种头部配置 672 次渲染全非空；8 母版与 child 四向联系表同目录产出。
- **版本与实测（2026-12-20）**：`plugin.cfg` 升 **2.8.2**，`workshop_root.gd`（子标题/技术详情）、`core/paths.gd`、`tests/v22_feature_test.gd` 三处版本断言同步；`compile_check` **68/0**；`paperdoll_r2_head_render_test` **9/0**；`paperdoll_r2_formula_test` **61/0**、`paperdoll_r2_motion_test` **43/0**、`paperdoll_r2_export_test` **76/0**、`paperdoll_r2_ui_test` 1280×720 与 1920×1080 均 **64/0**（各 11 张真窗截图，截图中版本号已为 v2.8.2）；R1 六套 `schema 43/0、guard 42/0、formula 63/0、leg 26/0、part_rules 46/0、determinism 26/0`；R1 UI 兼容副本 1280/1920 均 **95/0**（输出 `r2_headfix/compat_r1/`）；旧回归 `v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 117/0、`v26_vector3d` 93/0；`v22_feature_test` **144 PASS / 1 FAIL**（既有队列主线程帧间隔 <1500ms 性能断言 1682ms，阈值未改、失败日志保留）。新日志在 `build/stage_studio/paperdoll_test/r2_headfix_logs/`；R2 输出刷新在 `r2/`，v2.8.1 旧证据归档 `r2_archive_v281/`，`r2_logs/` 与 `r1/` 正式证据未覆盖。
- **如实边界**：仍为二维矢量平涂分件式渲染，不是 3D 模型演算；不含影子图；半透明叠加在 `VectorCanvas._span` 不透明底上仍会被跳过（本轮胡茬改用实色点规避，未改光栅器行为以免影响既有画面与基线）；不改游戏源码与旧 NPC 素材。

## v2.8.1（2026-12-20）· 随机人物工坊 R2.8.1：动作骨架叠加对齐 + 拄拐接管手持物 + 导出界面/健壮性补齐 + 预览同步

在 v2.8.0 R2 基础上做复查修复，不新增功能壳、不改游戏源码与旧 NPC 素材、不删旧能力；R1/R2 旧存档、旧断言与导出格式继续兼容。

- **动作模式骨架叠加对齐**（`ui/paperdoll_preview.gd`）：新增公开方法 `get_posed_skeleton_joints()`，按与渲染器同序变换计算叠加骨架（root 位移/落地 → 头绕颈旋转 → 上身绕髋旋转并加颠簸；腿脚点补 root 偏移匹配 `_push_root`）；修掉背面左右镜像（仅 `left` 做 x 镜像）与躯干/头/重心不随姿势的问题；`_draw_skeleton` 改用该 helper。静态角标改写为“静态四向（未选动作；R2 不含影子）”；动作模式开启锚点或包围盒时角标追加“· 锚点/包围盒为静态基准”。
- **拄拐/扶墙不再叠画原手持物**（`render/character_renderer.gd`）：`_draw_props` 顶部判断，`pose.prop == "staff"` 且 `hand_prop` 样式不是 `"cane"` 时直接返回，由自动手杖接管右手；原本拿拐杖的角色仍正常由 `_draw_props` 绘制。农人拿锄头选「拄拐/扶墙」不再出现两根长杆重叠。
- **导出界面补齐**（`ui/paperdoll_panel.gd`）：预览上方新增第三行“动作导出”：比例下拉（1×/2×/3×/4×，默认 1×）、导出根目录输入框（默认 `CsPaths.PAPERDOLL_EXPORTS_DIR`，按 `pd_<archetype>_<hash8>/animation/<action>/` 归档）、【导出全部 7 个动作】按钮；`export_current_action(options={})` / `export_all_actions(options={})` 透传选项；新增 `get_export_scale()` / `get_export_base_dir()`；`_validated_export_options()` 拒绝非 `res://` 开头或含 `..` 的目录并红字报错；单动作状态栏提示比例/单格尺寸，全部动作汇总成功失败数与文件数。删除无效的 `Guard.validate(_spec).is_empty()` 死判断。
- **动作模式拖参数滑杆即时同步**（`ui/paperdoll_panel.gd`）：`_on_param_slider_changed` 在动作模式下立即按当前方向当前帧重算并写回 `_anim_tex`，同步 `set_animation_frames` 与 `set_character(_spec, pose)` 后再走 0.18 秒全量刷新，不再短暂跳回静态或延迟一帧。
- **导出器健壮性**（`motion/animation_exporter.gd`）：记录 `dir_preexisted`；建目录后各失败路径统一走 `_export_fail()`：本次新建目录整目录清理，覆盖已有目录时保留原文件只报错；`character_spec.json` 打不开时返回失败不再静默跳过；`export_all_actions` 返回实际使用的 `base_dir`（尊重 `options.base_dir`）。
- **文案与版本同步**（`workshop_root.gd` / `plugin.cfg` / `core/paths.gd` / `tests/v22_feature_test.gd`）：五工坊说明、提示、帮助文本、技术详情与初始状态栏同步新导出能力、骨架联动、1–4× 与自定义目录；技术详情首行去掉写死的 `v2.8.0：` 改读运行时版本；`plugin.cfg` 升 **2.8.1**；`v22_feature_test` 版本断言同步 2.8.1（manifest generator 断言仍匹配 `CharacterStudio 2.8`）。
- **版本与测试（2026-12-20）**：`compile_check` **68/0**；`paperdoll_r2_formula_test` **61/0**；`paperdoll_r2_motion_test` **43/0**（新增拄拐接管手持物 + 行走对照 2 项）；`paperdoll_r2_export_test` **76/0**（新增 `export_all_actions` 返回实际 `base_dir` 1 项）；`paperdoll_r2_ui_test` 1280×720 与 1920×1080 均 **64/0**（新增导出比例/目录默认值、背面抬手与左侧捂伤骨架叠加坐标、动作模式滑杆即时重算且保留姿态、2× 自定义目录 384×576 导出、非法目录拒导、UI 导出全部 7 动作等 11 项；各 11 张真窗截图含 `10_skeleton_up_raise.png`、`11_skeleton_left_injured_hold.png`）；R1 六套复跑 `schema 43/0、guard 42/0、formula 63/0、leg 26/0、part_rules 46/0、determinism 26/0`；R1 UI 兼容副本 1280/1920 均 **95/0**；旧回归 `v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 117/0、`v26_vector3d` 93/0；`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败仍为既有队列主线程帧间隔 <1500ms 性能断言 1521ms，阈值未改、失败日志保留）。新日志在 `build/stage_studio/paperdoll_test/r2_fix_logs/`，R2 输出刷新在 `r2/`，`r2_logs/` 旧日志与 `r1/` 正式证据未覆盖。
- **如实边界**：仍不含影子图（留后续）、批量抽屉、完整角色包、自定义动作曲线编辑器；动作模式下锚点/包围盒叠加仍是静态基准（角标已明示）；依然不改游戏源码与旧 NPC 素材。

## v2.8.0（2026-12-20）· 随机人物工坊 R2：遮挡修复 + 形状化人体公式 + 骨架动作 + 四向行走/动作帧预览与导出

在 v2.7.0 R1 基础上完成 R2；独立第五入口、R1 存档、静态四向预览与静态导出继续兼容，不删旧能力、不改游戏源码与旧 NPC 素材；影子模块留 R3。

- **遮挡与正面杂线修复**：`render/character_renderer.gd` 重写变换栈与绘制层次（发际线平顺拱形、侧视修复、面部阴影）；衣服/裤子/主/次/强调衣料不再穿透到脸部正面，头饰/披发/络腮胡叠加也不盖住脸部中央；发际线 7 个控制点中心最高、向两侧单调下降；无胡须人物下半脸/脸颊/眼周无头发色块；胡须在圆脸妇人/清瘦少年/孩童上只允许 `beard_none`（`library/parts.json` 同步限制）。
- **形状化人体公式（不只做比例放大）**：
  - 新增 `formula/face_shapes.gd`：6 套脸型母版（圆/鹅蛋/方/长/心形/菱形），每套 9 个从头顶到下巴的半宽曲线控制点；按 8 个人物母版与额/颧/颌/颏/脸长/头宽参数算 6 套权重并加权混合，再乘参数微调窗，输出主导脸型名。
  - `formula/face_formula.gd`：正面 15 点 → Catmull-Rom 加密闭合轮廓、侧面轮廓、四套眼型（宽高/外眼角下垂）、眉/鼻/嘴型与嘴角 lift、点鼻线鼻切换、保护矩形。
  - `formula/body_formula.gd`：姿态链、平滑躯干 `torso_half_at/belly_bump`、扩充骨架（`core` 20 核心点、`all` 60 关节、`secondary` 27 副点，四向视图）；`formula/leg_formula.gd`：曲线大腿/小腿/侧视鞋底，换 `thigh_L`/`shin_L` 部件真实改变轮廓；`character_renderer.gd`：7 种手型（渲染出 ≥5 种不同）与裤管随腿槽缩放、按姿态摆臂/迈步/抬脚。
- **骨架与动作库**：新增 `motion/pose_library.gd`：7 套动作 × 6 帧 × 4 向（自然站立 `stand`、普通行走 `walk`、受伤跛行 `injured_walk`、捂伤站立 `injured_hold`、背负重物 `carry`、拄拐/扶墙 `cane`、抬手/持物 `raise`）；每帧含根位移、上下颠簸、躯干/头旋转、双臂肩/肘/耸肩、双腿髋/膝/抬脚/外展/踝、手型（松握/握/抬/捂/持）与道具（拐杖）；`cane` 持杖、侧视行走有髋摆与屈膝、正面行走轮流提脚且双臂反相、负重双臂屈肘、捂伤手按腹/胸。姿态全部由确定性函数计算，可复现。
- **四向动画预览（`ui/paperdoll_preview.gd` + `ui/paperdoll_panel.gd`）**：中栏 row1 在方向按钮后新增【动作】下拉（静态四向 + 7 套动作）、【▶ 播放/⏸ 暂停】、【‹】【›】逐帧与帧号标签（`n/6 · 8fps`，静态显示「静态」）；选动作后中央预览按 4 向 × 6 帧 @8fps 播放，暂停时可逐帧（按钮或点中央大图切下一帧）；切换方向按需补齐该方向 6 帧并保持播放状态；静态模式点播放自动切到普通行走；动作模式下换母版/改参数/换件会按新人物重算动作帧；首次切动作约 0.4–0.6s 渲染缓存，之后逐帧/播放走缓存。
- **动作帧导出**：新增 `motion/animation_exporter.gd`；顶部栏新增【导出动作帧】按钮（静态下未选动作默认导 `walk`，选动作时导当前动作）。输出到 `build/stage_studio/exports/paperdoll/pd_<archetype>_<hash8>/animation/<action>/`：24 张单帧 PNG（4 向 × 6 帧，192×288 透明底，`scale` 可 1–4 如 384×576）、四向横条精灵表（`sheets/down|up|left|right.png`）、四向总表（`sheets/all_directions.png`）、宣纸底预览（`preview.png`）、Godot `SpriteFrames` 资源（`<action>.tres`，4 个动画各 6 帧 speed=8 loop=true，AtlasTexture 指向对应横条）、可直接实例化的预览场景（`<action>_preview.tscn`，根 `PaperdollActionPreview` + `AnimatedSprite2D` 自动播放 `<action>_down`）、`character_spec.json`、`frames_meta.json`（v2 格式：动作/标签/方向/帧率/帧时长/单格/锚点/scale/超采样/状态指纹/各向 region 清单）；同时提供 `export_all_actions` 一键导出全部 7 动作。
- **R1 旧档只读兼容与一键迁移**：`spec/character_spec.gd` 新增 `FORMULA_GEN := 2`；`formula_gen` 写入导出 JSON/新存档但不进规范哈希（`state_hash` 与 `RULESET_VERSION="pd-r1-1.0.0"` 保持不变，R1 指纹与旧断言不破）；载入无 `formula_gen` 的 R1 旧档时保留 67 参数/77 槽位只读兼容、按 R2 新公式重绘并提示，左栏出现【迁移当前 R1 旧档为 R2】按钮，迁移只补 `formula_gen=2`，点【保存当前】后落盘（同指纹覆盖旧条目并提示）。
- **版本与测试（2026-12-20）**：`plugin.cfg` 升 `2.8.0`（`core/paths.gd` 头注释、`workshop_root.gd` 第五页子标题/说明/技术详情同步，`tests/v22_feature_test.gd` 版本断言同步 2.8.0）；`tests/compile_check.gd` 纳入 3 个 R2 新脚本 → **68/0**；新增 R2 测试：`paperdoll_r2_formula_test` **61/0**、`paperdoll_r2_motion_test` **41/0**、`paperdoll_r2_export_test` **75/0**、`paperdoll_r2_ui_test` 1280×720 与 1920×1080 均 **53/0**（EXIT=0，各 9 张真窗截图 + `ui_export_1280|1920/` 的 walk/cane 导出样本）；R1 六套 headless 复跑 `schema 43/0、guard 42/0、formula 63/0、leg 26/0、part_rules 46/0、determinism 26/0`；R1 UI 兼容副本 1280/1920 均 **95/0**（输出到 `r2/compat_r1/`，不覆盖 R1 证据）；旧回归 `v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 117/0、`v26_vector3d` 93/0（均 EXIT=0）；`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败仍为既有“队列运行期间主线程最大帧间隔 <1500ms”性能断言，阈值未改、失败日志保留）。R2 报告与日志在 `build/stage_studio/paperdoll_test/r2/` 与 `r2_logs/`，R1 正式证据 `r1/` 未触碰。
- **如实边界**：R2 仍为二维矢量平涂分件式动画（7 套动作 × 4 向 × 6 帧 @8fps，共 168 个姿态帧组合），不是 3D 模型演算；影子模块、批量抽屉、完整角色包、按帧手工编辑/新增自定义动作曲线留待 R3/后续；不做矢量稿也能用；不改游戏源码与旧 NPC 素材。

## v2.7.0（2026-12-20）· 随机人物工坊 R1：参数化 2D 人物底模 + 部件库 + 默认区间 + 静态四向导出

新增左侧独立第五入口「随机人物工坊」（`addons/character_studio/paperdoll/`），不并入前四个工坊，不删旧能力、不改游戏源码与旧 NPC 素材。

- **入口与兼容**：`workshop_root.gd` 新增独立第五导航按钮 `_pd_nav_btn` 与第五页 `paperdoll_panel`，`TAB_NAMES/TAB_SUBTITLES/TAB_DESCRIPTIONS` 扩为 5 项，`show_tab(0..4)` 与 `_select_tab` 支持五页；旧 `_pages/_tab_buttons/_nav_buttons` 仍保持 4 项兼容；指南更新为“五个工坊……”，保留旧“矢量设定（可选）”“不做也能直接用”原文；第五页完整检查器自动滚动定位参数与角色 JSON。
- **路径**：`core/paths.gd` 新增 `PAPERDOLL_ROOT`（`res://build/stage_studio/paperdoll`）、`PAPERDOLL_EXPORTS_DIR`（`res://build/stage_studio/exports/paperdoll`）、`PAPERDOLL_TEST_DIR`（`res://build/stage_studio/paperdoll_test`）与 `paperdoll_export_dir(role_name)`。
- **参数底模** `paperdoll/spec/param_schema.gd`：67 参数（default/soft_min/soft_max/hard_min/hard_max/step/unit/desc），12 个核心滑杆（`CORE_SLIDERS`），规则集版本 `pd-r1-1.0.0`；`character_spec.gd` 规范 JSON（参数 `snappedf(v, 0.000001)` 量化）、坏档结构化拒收（非 JSON / `params` 非字典 / 缺 `archetype` / `slots` 非字典均返回 `{}`）、`try_set_param_safe` 越默认区间保持原值；`character_factory.gd` 种子转整数采用 `sha256` 确定性哈希，50 种子哈希全不同。
- **默认区间防怪胎（默认开启，可解除，不锁死）**：`formula/guard.gd` 实现每参默认/硬区间检查与 C1–C12 交叉规则（下颌宽/颧骨宽、下颌宽/下巴宽、头部安全框、躯干/腿长比例等），返回 `ok/hard_errors/soft_errors/strict_ok/warnings/metrics`；`guard_default=false` 放开到硬区间，硬区间不可越过；解除单参后出默认区仍 `strict_ok=true` 并记 `warnings/out_of_default`；`restore_all_defaults` 清解锁并夹回默认区间；随机只在默认区间抽样。端点审计：8 母版 × 67 参默认端点 1072 例全严格通过、硬端点 1072 例全硬通过；极端组合（jaw=1.22/cheek=0.80/chin=1.25）仍被硬校验拦住。
- **公式（F1–F15）** `paperdoll/formula/`：`body_formula.gd`、`leg_formula.gd`、`face_formula.gd`、`garment_formula.gd`、`palette_formula.gd`；`trouser_radius_at(..., width_scale)` 支持左右腿槽粗细，大腿/小腿/踝换件后裤腿同步变宽变细。
- **部件库与槽位** `paperdoll/library/`、`paperdoll/parts/`：8 母版（clean_youth/round_aunt/strong_man/elder/rich_shopkeeper/child/tall_scholar/sturdy_farmer）、8 组平涂色板（描边统一 `#110F0D`）、`parts.json` 92 件主件；`part_library.gd` 补齐发片 6×3=18、衣片 5×8=40、自动占位 21，共登记 171 件；`LEG_SLOTS` 10 槽（thigh/knee/shin/ankle/foot × L/R）、`REQUIRED_SLOTS` 77、34 个可编辑槽；`compat_rules.gd` 校验帽子挡高发髻、短披风×背挂、儿童禁胡须、光头×发饰、手持道具身份限制、槽族匹配与方向视图，冲突候选置灰并说明原因，强行选中被拒。
- **渲染与导出** `paperdoll/render/`：`vector_canvas.gd` + `character_renderer.gd` 纯矢量平涂四向静态渲染，1× 单格 192×288、锚点 (96,270)、局部安全框、透明底；`paperdoll/ui/paperdoll_preview.gd` 大图 + 四向缩略图 + 安全框/骨架点/脚底锚点/包围盒/深底/宣纸底叠加；`paperdoll_panel.gd` 导出四向 384×576 透明 PNG、2×2 宣纸底 `preview.png`（768×1152，用 `blend_rect` 保留宣纸底）、`character_spec.json`、`preview_notes.txt`；保存/载入/坏档拒收，存档在 `build/stage_studio/paperdoll/saved/index.json`。
- **版本与测试（2026-12-20）**：`plugin.cfg` 升 `2.7.0`，`core/paths.gd` 头注释与 `workshop_root.gd` 技术详情同步，`tests/v22_feature_test.gd` 版本断言同步 2.7.0；`compile_check.gd` 纳入 paperdoll 预览/面板后 **65/0**；新增 7 个测试：`paperdoll_schema_test` **43/0**、`paperdoll_guard_test` **42/0**（新增 8 母版 × 67 参软/硬端点全过与极端组合拦截断言）、`paperdoll_formula_test` **63/0**、`paperdoll_leg_test` **26/0**、`paperdoll_part_rules_test` **46/0**、`paperdoll_determinism_test` **26/0**、`paperdoll_r1_ui_test` 1280×720 与 1920×1080 均 **95/0**（EXIT=0）；旧回归 `v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 117/0、`v26_vector3d` 93/0（均 EXIT=0）；`v22_feature_test` 144 PASS / 1 FAIL（既有队列主线程帧间隔 <1500ms 性能断言，本轮 2412ms，阈值未改、失败日志保留）。证据与日志归档 `build/stage_studio/paperdoll_test/r1/`：`screens_1280|1920/` 各 7 张、`export_sample/` 7 文件、`evidence_8_presets_4dir.png`、`evidence_50_seeds_contact.png`、`evidence_12_extremes.png`、`evidence_*_index.txt`、`determinism_50_seeds.json`、`leg_slots_comparison.png`、`r1_validation_summary.json`、`logs/`（30 份正式日志：15 组 .log/.err.log）。
- **如实边界**：R1 仅做静态四向与参数底模，不含行走/待机动画帧、2D 纸娃娃绑定出帧、影子图、批量抽屉和完整角色包导出；导出 PNG 是静态单张预览，不是 SpriteFrames；不改游戏源码与旧 NPC 素材。

## v2.6.1（2026-12-20）· 四维审查修复：矢量设定改为可选 + 模块化/数据安全/闭环增强

按“用户体验、后端模块管理、使用流程环节、模块化与通用化”四个维度复查 v2.6.0 后修复；矢量设定不再是强制前置步骤，不做矢量稿也能直接使用 3D 建模与烘焙。

- **用户体验：矢量设定降为可选第三步**：`sculta_panel.gd` 子页视觉顺序改为 **① 3D 建模（page 0）→ ② 3D→2D 烘焙（page 1）→ ③ 矢量设定（可选，page 2）**，默认落在 3D 建模；旧索引 `show_subtab(0)=建模 / (1)=烘焙 / (2)=矢量` 保持兼容。矢量页标题、提示、空状态、摘要、工具提示、主壳副标题/描述/使用指南/技术详情统一写明“可选，不做也能用 ①②”。
- **资产管理：改名与二次确认删除**：`vector_store.rename_asset()` 只改 manifest 名称（非空、≤40 字），目录 id 与路径不变；`vector_panel.gd` 资产卡新增名称输入框 +【改名】+【删除】，删除先弹确认框、确认后才删文件，删除当前资产自动切到其它资产。
- **数据安全：坏稿导入不覆盖旧资产**：`vector_store.import_svg()` 先检查、只有通过才写 `source/sheet.svg` 并清空旧导出/清单；坏稿返回 `preserved` / `preserved_valid` / `preserved_exports`，旧画稿、导出图、模型原样保留。`vector_panel.gd` 在界面用红字显示“本次导入未通过…原画稿/导出图保持原样，未被覆盖”，切换资产/新模板/成功导出时清除，坏稿不会把旧稿误标为未通过。
- **模型校验：GLB 真正解析**：`vector_store.register_model()` 除扩展名、20 字节最小长度与 `glTF` 魔数外，新增 `GLTFDocument.new().append_from_file()` 真正解析；假文件头/损坏 GLB 返回“GLB 无法被解析（Godot 错误码 %d）”，不覆盖旧模型。
- **流程闭环：AI 窗口结果自动回填矢量资产**：`vector_panel.gd` ③ 3D 模型卡片新增【在 AI 窗口生成 3D…（可选）】真实入口（需已有导出图），经 `sculta_panel.request_open_ai` → `workshop_root` 打开 AI 窗口并带入 `vector3d` 上下文；`ai_panel.gd` 新增 `set_model_backfill_handler()` 回填钩子，任务完成后自动把 GLB 复制到对应资产 `model/model.glb`、追加来源链、刷新 3D 预览，并在状态栏/结果区提示“已自动登记到矢量资产《…》”；失败时给原因与手动导入指引。`vector_panel.programmatic_run_ai_3d` 空参数固定使用本地模拟器 `mock` / `mock-3d-v1`，不受 AI 窗口已保存服务商影响；新增运行中防重复点击与按钮禁用文案。
- **模块化与通用化**：`ai_bridge.gd` 的 `ALLOWED_TYPES` 与 `TASK_TYPE_LABELS` 作为任务类型单一来源，`ai_panel.gd` 据此生成菜单，去掉重复 `TASK_LABELS`；AI 面板 3D 任务在选择本地模拟器且模型名为空/`mock-painter*` 时自动填 `mock-3d-v1`；`programmatic_get_summary()` 增加 `last_vector_backfill`。`bake3d/sprite_baker.gd` 删除手工版本常量，改为 `CsPaths.plugin_version()` 运行时读取 `plugin.cfg`，版本单一来源。`workshop_root.gd` 清理“T4 会改成/将改成”等过期文案。
- **版本与纳管**：`plugin.cfg` 升 `2.6.1`（描述同步 ① 3D 建模 / ② 3D→2D 烘焙 / ③ 矢量设定（可选）与新修复）；`core/paths.gd` 头注释补 `vector3d` 路径；`tests/v22_feature_test.gd` 版本断言同步 2.6.1。
- **测试与证据**：`tests/v26_vector3d_test.gd` 扩至 **93 项验收**（输出目录 `build/stage_studio/v261_test_1280|1920`、报告 `v261_vector3d_report.txt`、日志前缀 `[v261]`），新增覆盖默认落点/子页顺序/可选文案、使用指南可选声明、空状态、改名与空名拒收、目录路径不变、界面同步、默认固定 mock、坏 SVG 不覆盖已通过资产、新坏资产保留空白模板、假 GLB 头解析拒收、删除确认框先弹不直接删、确认后删除并切换、矢量页 AI 窗口入口与上下文、AI 自动填 `mock-3d-v1`、AI 任务完成后自动回填 manifest/来源链/预览。最终代码实测：**1280×720 93 PASS / 0 FAIL（EXIT=0，14 张截图）**、**1920×1080 93 PASS / 0 FAIL（EXIT=0，14 张截图）**；`compile_check` 49/0；`v25_t1_t3_test` 1280/1920 均 50/0；`v25_t4_test` 1280/1920 均 39/0；`v25_t5_test` 1280/1920 均 81/0；`character_summary_test` 1280/1920 均 117/0；`artpack_dir_test` 66/0；`tool_update_test` 96 PASS / 2 FAIL（失败两项是“Hullyeah/BoneDry 上游最新版检查”，本机当前无外网，非代码回归；v2.6.0 同机曾 98/0）；`v22_feature_test` 144 PASS / 1 FAIL（既有队列主线程帧间隔 <1500ms 性能断言，实测 1886ms；v2.6.0 同机为 2038ms 同项失败，阈值未改、失败日志保留）。
- **如实边界**：矢量设定为可选辅助步骤；真实图生 3D 厂商适配器仍未接入（AI 窗口图生 3D 使用本地模拟占位方块，界面与来源链明确标注模拟），OpenAI 兼容图片适配器仍只支持文生图/润色；外部 GLB 仍不自动注入“阿禾/顾婶”自动烘焙角色列表；插件内预览不渲染 SVG `<text>`。

## v2.6.0（2026-12-20）· 矢量设定：三视图 SVG → 3D 输入图 → GLB 模型

- **新增「① 矢量设定」子页**：`sculta_panel.gd` 的「建模·烘焙」由两子页扩展为三子页（视觉顺序 ① 矢量设定 → ② 3D 建模 → ③ 3D→2D 烘焙），保留旧 `show_subtab(0)=建模 / (1)=烘焙` 索引兼容，新页索引为 2；`workshop_root.gd` 副标题/描述/使用指南/技术详情同步。
- **标准四格 SVG 模板** `vector3d/vector_template.gd`：1600×800 画布，四格各 400×800（左→右 正面/侧面/背面/顶面）、地面线 y=720、`guide` 辅助层导出时剥离；人物必画正/侧/背（顶面可选），物件必画正/侧/顶（背面可选）。
- **SVG 检查** `vector3d/vector_check.gd`：校验 viewBox 1600×800、必画 `view_*` 分组存在且非空、禁止 `<image>`/data:image 位图与未转曲文字；渐变/滤镜与可选视角为空只提醒；错误给“为什么 + 下一步”。
- **3D 输入图导出** `vector3d/view_exporter.gd`：剥离 guide 后按视角裁切 PNG（默认 2× → 800×1600/视角、白底，可选透明），只导出有内容的视角，另存 1× `clean_sheet.png`；返回文件清单与尺寸。
- **资产存储** `vector3d/vector_store.gd`：`build/stage_studio/vector3d/<asset_id>/{source,views,model}/` + `manifest.json`（schema 1）——资产类型/目标/来源/模板版本/SVG 检查结果/导出/模型/来源链；已有 `sheet.svg` 时重生成模板只存 `blank_template.svg` 不覆盖画稿；导入新 SVG 后清空旧导出；GLB 只收 `.glb` 且校验 `glTF` 魔数；`remove_asset` 清理。
- **3D 模型预览** `vector3d/vector_model_view.gd`：独立 SubViewport + 环境光/双方向光/相机，`GLTFDocument` 运行时读取 GLB 不依赖导入缓存，自动合并 AABB 居中缩放到约 2 单位；`programmatic_get_state` 返回加载路径、AABB、网格数、三角面数。
- **AI 图生 3D（调用层 + 本地模拟器）**：`ai_bridge.gd` 新增 `image_to_3d`（至少一张参考图、prompt 可空、默认输出 `exports/vector3d/ai_results/ai_XXXX.glb`）；`ai_provider_mock.gd` 新增 `image_to_3d` 与 `mock-3d-v1`（24 顶点/12 三角面占位方块 GLB，结果 `simulated=true`、`vertices=24`、`faces=12`，注明不联网）；`ai_panel.gd` 支持“图生 3D”任务类型、参考图列表、矢量上下文、3D 结果展示与下一步指引；OpenAI 兼容图片适配器仍只支持文生图/润色。
- **子页面板** `vector3d/vector_panel.gd`：左侧四步卡片（资产下拉 + ＋人物/＋物件 → ① SVG 模板/导入 → ② 导出 3D 输入图 → ③ 导入 GLB / AI 图生 3D → ④ 带回烘焙/打开目录/来源链），右侧预览页签（设定稿/正面/侧面/背面/顶面/3D 模型）与空状态；错误红字给原因与下一步；`programmatic_*` 验收接口。
- **版本与纳管**：`plugin.cfg` 升 `2.6.0`；`bake3d/sprite_baker.gd` `SPRINT_VERSION` 同步；`tests/v22_feature_test.gd` 版本与 generator 断言同步 2.6.0；`compile_check.gd` 纳入 6 个矢量脚本，共 49 项。
- **测试与证据**：新增 `tests/v26_vector3d_test.gd`，1280×720 与 1920×1080 均 **68 PASS / 0 FAIL**（EXIT=0，各 13 张实窗截图 + 报告 `build/stage_studio/v260_test_1280|1920/`）；覆盖模板生成、SVG 检查反例（缺视角/位图/未转曲文字/错画布/渐变提醒）、导出器尺寸与白底/去 guide、物件视角、模拟 GLB 结构与 `image_to_3d` 校验、人物/物件 UI 全流程、坏 GLB 拒收、3D 模型预览（1 网格/12 三角面）、AI 窗口带入参考图与提交、带回烘焙页；旧回归 `v25_t1_t3_test` 1280/1920 50/0、`v25_t4_test` 39/0、`v25_t5_test` 81/0、`character_summary_test` 117/0、`artpack_dir_test` 66/0、`tool_update_test` 98/0、`v22_feature_test` 144 PASS / 1 FAIL（既有队列主线程帧间隔 <1500ms 断言，本轮 2038ms，阈值未改、失败日志保留）。
- **如实边界**：不做插件内自由矢量画板与 AI 厚涂图自动转矢量；真实图生 3D 厂商适配器未接，只能手动导入外部 GLB 或用本地模拟器跑通登记/预览/来源链；外部 GLB 不自动注入现有自动烘焙角色列表（带回烘焙页仅展示路径与边界说明）；Godot SVG 渲染不读 `<text>`，插件内预览不显示模板文字（四格顺序在预览标题标明，用矢量软件打开模板文件可见说明文字）。

## v2.5.0（2026-12-20）· 新手友好重构 + 提示词四视图工作台 + 可选 AI 通用接口 + 行走图步态修复

- **T1–T3 统一壳层与分级重做**：新增 `ui/cs_ui_kit.gd` 公共组件；`workshop_root.gd` 改左侧竖导航（四工坊 + 一句副标题）+ 顶部栏（当前页标题/完整检查器/使用指南/工具自检/AI 生成）+ 底部任务条（人话状态/任务状态/技术详情）+ 30 秒使用指南遮罩；舞台工坊默认三张氛围卡（晨雾/黄昏/雨夜）+ 大预览 + 一键导出，旧灯光/镜头/开关/模块库收进完整检查器；建模·烘焙改 4 张 Sculta 模板卡 + 默认成品预览 + 3D→2D 角色卡/清晰度/画风/偏好/一键生成 + 预览台播放，旧绑定/高级参数/队列/历史/脚本/四视图/碰撞壳收进宽 572 的完整检查器；全部旧控件与旧接口保留。
- **行走图“蛇形扭动”根因修复**：`rig3d/role_rig_bridge.gd` 新增 `SOURCE_ALIGN_DEG=90`、`RIG_AXIS_FIX="y90_v1"`，导出绑定源 GLB 前把顶点/法线绕 Y +90°，绑定脚本在 `bind_skin` 后追加 `refine_skin(gate=true)`，manifest 写 `source_align/source_align_deg/source_align_note`，并新增 `is_current_rig()/ensure_current_rig()`；`bake3d/sprite_baker.gd` 挂载 BoneDry 绑定产物时第一层子节点绕 Y -90°，`_load_role_model` 先确保当前绑定，`_save_png` 加空守卫。重新绑定并重烘阿禾/顾婶后，侧视步态呈现双脚前后迈开、手臂摆动、面部稳定，不再原地前后劈开扭动。
- **路径规范化与清理**：`core/paths.gd` 统一导出根 `res://build/stage_studio/exports/{stage,sculta,artpack,prompts}` 与导入源 `res://build/stage_studio/import/rig_source`；`stage_panel`/`sculta_bridge`/`pack_store`/`artpack_panel`/`role_rig_bridge`/`workshop_root`/`workshop_ui_capture`/`modules_default.json` 同步；工具归位到 `tools/ecosystem/{bonedry,hullyeah}/current/`，`tool_locator`/`role_rig_bridge`/`sculta_bridge` 与 `tool_update_test` 断言同步；删除旧 target/旧版本目录/根 zip、`build/stage_studio` 下过期测试目录与临时日志（旧 `v250_*` 日志归档 `v250/logs/`）；旧发布包归整到 `dist/archive/`、v2.4.0 到 `dist/releases/`、资源包到 `dist/packs/`。
- **T4 提示词工作台**：新增 `artpack/prompt_workbench.gd`（`prompt_workbench.json`：变量记忆 / 最近使用 / 全文筛选 / 拼装方案 / 结果记录与来源链）；`artpack_panel.gd` 提示词页拆成「使用 / 编辑 / 拼装 / 结果回填」四视图：使用视图填变量并预览、一键复制完整中英文正负提示词、最近筛选；编辑视图中/英/正/负分页 + 变量表单两列；拼装台支持多块增删/排序/语言/实时预览/保存方案；结果回填支持登记结果图、参考图对照、变量快照、目标槽位状态、一键写入资源槽并保留来源链（AI 来源也保留）；内置卡补齐三视图/行走图规范/江南水乡场景/灯笼摊 4 张，共 13 张；新增 `programmatic_*` 验收接口。
- **T5 AI 通用接口（可选）**：新增 `ai/ai_settings.gd`（`user://character_studio_ai.json`，API Key 只存本机、UI/摘要打码）、`ai/ai_bridge.gd`（B1 调用层：统一任务类型 文生图/图生图/提示词润色、统一请求、校验、队列、进度、取消、自动重试、错误归一、历史）、`ai/ai_provider_mock.gd`（本地模拟器，不联网，约 1 秒产出带“模拟条纹”的示意图并标注 simulated）、`ai/ai_provider_openai_image.gd`（OpenAI 兼容：`/images/generations` + `/chat/completions`，请求体/响应/HTTP 错误纯函数可离线验收）、`ai/ai_backfill.gd`（B2 回填层：结果记录带任务/服务商/模型/模拟标记/变量快照/来源链）、`ai/ai_panel.gd`（左“服务商与密钥”右“生成内容 / 结果回填 / 最近任务”）；顶栏新增【AI 生成】，提示词卡使用视图与资源槽页新增【用 AI 生成…】入口；支持“自动登记到当前卡结果图册”与可选的“自动写入目标资源槽”；不接 AI 时全部基础工坊照常使用。
- **版本**：`plugin.cfg` 升 `2.5.0`；`bake3d/sprite_baker.gd` `SPRINT_VERSION` 同步；`tests/v22_feature_test.gd` 版本与 generator 断言同步 2.5.0；`compile_check.gd` 纳入 AI 6 脚本与 `prompt_workbench.gd`，共 43 项。
- **测试与实窗证据**：新增 `tests/v25_t4_test.gd`（1280/1920 均 39 PASS / 0 FAIL，5 张实窗截图/版）与 `tests/v25_t5_test.gd`（1280/1920 均 81 PASS / 0 FAIL，5 张实窗截图/版；不真实联网）；`tests/v25_t1_t3_test.gd` 在 1280/1920 均 50 PASS / 0 FAIL；`character_summary_test` 1280/1920 均 117/0；`artpack_dir_test` 66/0；`tool_update_test` 98/0；`v22_feature_test` 144 PASS / 1 FAIL（唯一失败为既有“队列运行期间主线程最大帧间隔 <1500ms”性能断言，本轮实测 1770/2597ms，阈值未放宽，失败日志保留）；`compile_check` 43/43。
- **打包**：`tools/package_character_studio.py` 产物改为 `dist/releases/character-studio-v2.5.0.zip`，临时组装目录改到 `build/stage_studio/dist_stage/` 并在打包后清理；打包过滤 `tests/`、`__pycache__`、`*.pyc`、`*.import`、`*.log`、`*.tmp`、`.godot/`；同版本旧包移入 `dist/archive/` 留档。
- **如实边界**：AI 第一版只内置“本地模拟器 + OpenAI 兼容（文生图 / 提示词润色）”；图生图当前仅本地模拟器支持；OpenAI 真实联网需要用户自备 Base URL / Key（本轮未消耗真实额度，协议用纯函数与配置缺失错误验证）；尚无图生 3D 适配器与第三方模型自动回填；模拟结果带底边斜纹并明确标注“AI 模拟”，不冒充真实作品；3D 行走图仍为 4 向 6 帧，脚部为刚性分段迈步，不是写实级蒙皮。

## v2.4.0（2026-12-20）· 角色成品汇总 + 角色工坊动态画布 + 建模·烘焙折叠与新尺寸

- **保留与取舍**：按用户确认“保留角色工坊 UI 设计、保留建模·烘焙全部功能”，不删旧 64×96 模板/动作树/脚圈/模板校验/rig-gen 命令，不删烘焙页任何控件/队列/历史/回退；只把角色工坊升级为“成品汇总前台 + 旧模板兼容区”，把建模·烘焙不常用项折叠，并新增更大/自定义单格。
- **角色成品汇总索引 `core/character_summary.gd`**：新增只读扫描器（schema 1），输出 `assets/art/character_studio_bake/index.json`；扫描 `build/stage_studio/sprite_bake/<role>/` 与 `assets/art/character_studio_bake/<role>/` 的 manifest/frames_meta/各方向图集/SpriteFrames/预览场景以及 `roles/`+`templates/` 旧模板；字段含来源路线、风格、单格/锚点/方向、动作（含解析出的图集行号 row）、各向帧数、产物齐全度、rig_ready、validation{ok,issues,warnings} 与 legacy_roles；`rebuild` / `load_index` / `load_or_build` / `write_index` / `find_role` / `summary_text`；坏索引或缺失时自动重扫重写；仅 manifest 缺 frames_meta 时按 `atlas_layout` 或规范行序（idle/walk/run）兜底，避免 JSON 字母序导致 walk/run 行错位。
- **角色工坊 UI `studio_panel.gd`**：左栏改为目录树（`▣ 成品汇总（N）` + `▣ 旧版 2D 模板（N）`，节点文本带名称/来源/单格尺寸，异常标 `· 异常`，tooltip 给出路径/路线）+ 动作树；中栏动态画布按当前单格实际尺寸自适应（`适应窗口` 上限 4×，旧 64×96 仍 256×384 4×；`100%`/`−`/`＋` 手动缩放 10%–800%；大画布网格抽稀），保留播放/单步/变速/锚点脚圈，按汇总 `row` 切 `AtlasTexture.region`；右栏成品模式显示角色/画布/动作统计/来源/烘焙时间/manifest+frames_meta+SpriteFrames+预览场景齐全度/当前精灵表/校验结果与 warnings，旧模板模式保持原模板与四向校验报告；新增【去建模·烘焙继续制作 →】（发 `request_bake_workshop(role_id)`）与【刷新汇总并重新校验】；旧 rig-gen 命令按钮在旧模板模式可用、成品模式置灰。
- **主壳 `workshop_root.gd`**：页 0 连接 `request_bake_workshop` → 切到建模·烘焙页并调用 `sculta_panel.open_for_role(role_id)`；切入页 0 或 `assets_changed` 时刷新汇总；页 0 状态栏文案更新；顶栏就绪文案更新为 v2.4 特性。
- **烘焙页 `sculta_panel.gd`**：常用区保留角色/真骨骼绑定/单格/方向/风格/图集预估/真骨骼开关/Auto-fit/主操作按钮/结果栏；新增 `▸ 高级参数（边距 / 超采样 / 相机与灯光 / 逐动作帧数 / 规格说明）` 与 `▸ 批量队列 / 运行说明 / 烘焙历史` 两个默认折叠区，原控件、队列按钮、历史回退、说明全部保留在折叠区内；新增 `open_for_role(role_id)`（切烘焙子页 + 选角色）与 `refresh_character_summary()`；烘焙成功/真骨骼绑定/烘焙回退/队列成功结束由 `sculta_panel.gd` 自动刷新汇总索引；主壳 `assets_changed` 与切回角色工坊页时重读索引刷新目录树；单格下拉新增 `超大 384×576`、`特大 512×768`、`自定义…`（宽 64–512、高 64–768，`Vector2i`）；新增实时图集尺寸预估（每向宽=单格宽×最多帧数，高=单格高×动作数，显示方向张数与 8192px 上限），超限红字提示，`run_bake()` 超限提前拒绝（不进入渲染、不产生快照/产物）；为动作勾选/帧数/方向变化接入预估更新。
- **烘焙器 `bake3d/sprite_baker.gd`**：`CELL_PRESETS` 新增 `xl=384×576`、`xxl=512×768`；`resolve_config` 对自定义 `Vector2i` 正确标记 `cell_preset="custom"`（命中预设仍取预设名），继续 clamp 到 64–512 × 64–768。
- **版本与测试清单**：`plugin.cfg` 版本与描述升 `2.4.0`；`SPRINT_VERSION` 同步；`tests/v22_feature_test.gd` 版本与 generator 断言同步 2.4.0；`compile_check.gd` 加入 `core/character_summary.gd`（35 项）。
- **测试与证据**：新增 `tests/character_summary_test.gd/.tscn`：1280×720 与 1920×1080 均 **117 PASS / 0 FAIL**（EXIT=0，各 5 张实窗截图 `ui_role_summary_baked/legacy.png`、`ui_bake_common_collapsed/advanced_expanded/more_expanded.png`）；首轮 112 PASS / 5 FAIL（TreeItem 误用 `.text` 属性导致目录树 4 项失败 + 测试写错旧按钮名 1 项），修为 `set_text/get_text` 与 `_btn_open_dir` 后复跑全过，失败日志保留。`compile_check` **35/35**。
- **回归**：`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败为既有队列主线程最大帧间隔断言 1579ms 对 <1500ms，未改阈值）；`tool_update_test` 1280×720 **98 PASS / 0 FAIL**；`artpack_dir_test` **66 PASS / 0 FAIL**；主工程 `build-and-test.cmd` 首轮 573/574（`project.godot` 缺 `window/stretch/aspect="keep"`、`window/handheld/orientation=0`，补回后复跑 **574 通过 / 0 失败 / 0 跳过**，两条日志保留）。
- **打包**：`python tools/package_character_studio.py` → `dist/character-studio-v2.4.0.zip`（320 文件，禁词扫描通过；字节数/SHA-256 与 F/E 备份留档见执行记录 docs/12 与备份 README）。
- **如实边界**：新大尺寸/自定义单格本轮验证的是 Baker 配置解析/夹取、面板选项/预估/超限拒绝，未以真实角色跑一整轮 384×576/512×768 烘焙；汇总索引不搬文件、不修复缺失产物；动态画布 4× 上限仅针对适应窗口，手动缩放可到 800%。

## v2.3.0（2026-12-20）· 外部工具自动更新（P0/P1）+ 统一适配器起步（P2）

- **清单 schema 2**：`tools_manifest.json` 升级为 schema 2（保留旧基线/许可/来源字段）：`node` 为 `notify_only`；`sculta` 接 npm `sculta-3d` latest（tgz + shasum）；`hullyeah`、`bonedry` 接 GitHub Release 最新稳定版（zip + `digest` sha256，按资产正则选 Windows 包）；每个工具配置 `install_dir` / `legacy_dirs` / `binary_rel` / 许可 / 冒烟命令；全局 `update` 配置默认模式 `notify`、stable 通道、staging/backup 根目录与 `user://character_studio_tool_updates.json` 状态文件。
- **P0 `core/tool_manifest.gd`**：`CsToolManifest` 校验 schema 2；版本比较/更新判断；解析 npm latest 与 GitHub Release（拒绝 draft、prerelease、带 `-` 的预发布；按 `asset_pattern` 选资产；解析 `digest`/`size`；npm 解析 `dist.shasum`/`integrity`）。
- **P1 `core/tool_update_manager.gd`**：检查更新 → 摘要校验 → zip/tgz 解包 → staging 冒烟 → 备份旧版 → 原子替换 → 替换后校验；失败不改当前工具；替换后版本不符自动回滚；`rollback_last` 先冒烟再恢复并清标记；更新模式 `locked`/`notify`/`auto`；只允许 https 白名单域名；缺摘要拒绝自动安装；拒绝路径穿越；体积/文件数上限；状态/历史最多 50 条持久化。
- **P1 网络与 UI**：`core/tool_update_net.gd`（HTTPRequest 获取 JSON 与下载）；`core/tool_update_dialog.gd`（模式下拉、检查更新、升级所选、回滚上一版、复制诊断、工具表与详情区）；主壳 `workshop_root.gd`【工具自检】改开更新弹窗；旧 `get_tool_diag_text()` / `CsToolLocator.diagnosis_text()` 兼容；弹窗关闭 `wrap_controls` 并去掉 Label 自动换行，避免 Window 最小尺寸反馈把窗口撑高。
- **路径适配**：`CsToolLocator`、`ScultaBridge.hullyeah_path()/bonedry_path()`、`RoleRigBridge.bonedry_exe_abs()` 优先 `current/` 再回退 legacy；`CsToolLocator` 接受高于旧基线的已升级版本（sha 不再对旧基线判定）；旧目录不删。
- **P2 统一适配器起步**：`core/tool_runtime.gd`（`CsToolRuntime`）提供 4 工具契约描述与 5 个任务配方入口（`sculta_eval`/`hullyeah_process`/`bonedry_rig`/`smoke_all`/`diagnostics`），委托现有桥；未重写旧桥、未拆大面板。
- **版本**：`plugin.cfg` 升 `2.3.0`（唯一版本源），`bake3d/sprite_baker.gd` `SPRINT_VERSION` 同步；`tests/v22_feature_test.gd` 版本与 generator 断言同步到 2.3.0。
- **测试**：新增 `tests/tool_update_test.gd/.tscn`：1280×720 与 1920×1080 均 **98 PASS / 0 FAIL**（EXIT=0），每轮 2 张实窗截图；覆盖真实清单/解析、真实 4 工具自检、真实三工具冒烟、真实联网检查三源最新、fixture 的锁定/摘要不符/缺摘要/白名单/zip-slip/冒烟失败/替换后版本不符自动回滚/zip+tgz 成功升级/备份/回滚/持久化与适配器配方。`compile_check` 34/34；`artpack_dir_test` 66/0（1280×720 复跑）；`v22_feature_test` 144 PASS / 1 FAIL（既有队列帧间隔 <1500ms 性能断言，实测 1561–1646ms，未改阈值；首轮两条旧 generator 版本断言同步后复跑）。
- **范围声明**：保持现有功能不精简；未做面板 UI 拆分与后台定时自动检查；备份只保留每工具最近一版；外部工具二进制不进发布包。
- **回归与打包**：主工程 `tools/build-and-test.cmd` **574 通过 / 0 失败 / 0 跳过**（首轮因 `project.godot` 缺 `window/stretch/aspect="keep"`、`window/handheld/orientation=0` 失败 1 条，补回后重跑通过；失败日志保留）；`dist/character-studio-v2.3.0.zip` 311 文件，禁词扫描通过。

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